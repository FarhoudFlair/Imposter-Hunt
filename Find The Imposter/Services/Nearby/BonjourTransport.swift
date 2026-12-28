//
//  BonjourTransport.swift
//  Find The Imposter
//

import CryptoKit
import dnssd
import Foundation
import Network

/// Connects phones directly over the local Wi-Fi network, or over peer-to-peer Wi-Fi
/// when there is no shared network. Nothing goes through the internet.
enum NearbyNetwork {
    /// Also listed under NSBonjourServices in Imposter-Hunt-Info.plist, or iOS blocks it
    static let serviceType = "_imposterhunt._tcp"

    fileprivate static let gameIDKey = "id"
    fileprivate static let hostNameKey = "name"
    /// A TXT record entry holds at most 255 bytes including its key
    fileprivate static let maxHostNameBytes = 200
    fileprivate static let retryDelay: TimeInterval = 1

    /// TLS with a key made from the game's public ID, so names and words do not cross the
    /// network as plain text. It does not keep anyone out: the host checks the game code in
    /// `hello`. With the code as the key, a wrong code never failed, it only kept "preparing".
    static func parameters(gameID: String) -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let identity = Data("ImposterHunt".utf8)
        let key = HMAC<SHA256>.authenticationCode(for: identity, using: SymmetricKey(data: Data(gameID.utf8)))
        sec_protocol_options_add_pre_shared_key(
            tls.securityProtocolOptions,
            dispatchData(Data(key)),
            dispatchData(identity)
        )
        // Network framework supports pre-shared keys only up to TLS 1.2
        sec_protocol_options_set_max_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        if let suite = tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256)) {
            sec_protocol_options_append_tls_ciphersuite(tls.securityProtocolOptions, suite)
        }

        // Notice within seconds when a phone locks or walks out of range
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 3
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.includePeerToPeer = true
        return parameters
    }

    fileprivate static func txtRecord(for game: NearbyGameListing) -> NWTXTRecord {
        var hostName = game.hostName
        while hostName.utf8.count > maxHostNameBytes {
            hostName.removeLast()
        }
        return NWTXTRecord([gameIDKey: game.id, hostNameKey: hostName])
    }

    fileprivate static func isPermissionDenied(_ error: NWError) -> Bool {
        guard case .dns(let code) = error else { return false }
        return Int(code) == Int(kDNSServiceErr_PolicyDenied)
    }

    private static func dispatchData(_ data: Data) -> __DispatchData {
        data.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData
    }
}

// MARK: - Link

final class BonjourLink: NearbyLink {
    var onStateChange: ((NearbyLinkState) -> Void)?
    var onMessage: ((Data) -> Void)?

    private let connection: NWConnection
    private var frames = NearbyFrameBuffer()
    private var isReady = false
    private var isFinished = false

    init(connection: NWConnection) {
        self.connection = connection
    }

    deinit {
        if !isFinished {
            connection.cancel()
        }
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            self?.connectionStateChanged(state)
        }
        connection.start(queue: .main)
    }

    func send(_ message: Data) {
        guard isReady, !isFinished else { return }
        connection.send(content: NearbyFrameBuffer.frame(message), completion: .contentProcessed { _ in })
    }

    func close() {
        guard !isFinished else { return }
        isFinished = true
        guard isReady else {
            connection.cancel()
            return
        }
        connection.send(
            content: nil,
            contentContext: .finalMessage,
            isComplete: true,
            completion: .contentProcessed { [connection] _ in connection.cancel() }
        )
    }

    private func connectionStateChanged(_ state: NWConnection.State) {
        guard !isFinished else { return }
        switch state {
        case .ready:
            isReady = true
            onStateChange?(.ready)
            receive()
        case .failed, .cancelled:
            finish(.closed)
        case .setup, .preparing, .waiting:
            // While waiting, the connection keeps trying; the session decides when to give up
            break
        @unknown default:
            break
        }
    }

    private func receive() {
        guard !isFinished else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, !self.isFinished else { return }
            if let data, !data.isEmpty {
                guard let messages = self.frames.append(data) else {
                    self.finish(.closed)
                    return
                }
                for message in messages where !self.isFinished {
                    self.onMessage?(message)
                }
            }
            if isComplete || error != nil {
                self.finish(.closed)
            } else {
                self.receive()
            }
        }
    }

    private func finish(_ state: NearbyLinkState) {
        guard !isFinished else { return }
        isFinished = true
        connection.cancel()
        onStateChange?(state)
    }
}

// MARK: - Advertiser

final class BonjourAdvertiser: NearbyAdvertiser {
    var onStateChange: ((NearbyServiceState) -> Void)?
    var onLink: ((NearbyLink) -> Void)?

    private static let maxHandshakes = 24
    private static let handshakeTimeout: TimeInterval = 10

    private var listener: NWListener?
    /// Connections that have not finished their encrypted handshake yet
    private var handshakes: [ObjectIdentifier: BonjourLink] = [:]

    deinit {
        listener?.cancel()
    }

    func start(game: NearbyGameListing) {
        stop()
        onStateChange?(.starting)

        guard let listener = try? NWListener(using: NearbyNetwork.parameters(gameID: game.id)) else {
            onStateChange?(.failed)
            return
        }
        self.listener = listener
        listener.service = NWListener.Service(
            name: game.id,
            type: NearbyNetwork.serviceType,
            txtRecord: NearbyNetwork.txtRecord(for: game)
        )
        listener.stateUpdateHandler = { [weak self, weak listener] state in
            guard let self, let listener, self.listener === listener else { return }
            switch state {
            case .ready:
                self.onStateChange?(.ready)
            case .waiting(let error):
                self.onStateChange?(NearbyNetwork.isPermissionDenied(error) ? .permissionDenied : .starting)
            case .failed(let error):
                let isDenied = NearbyNetwork.isPermissionDenied(error)
                self.onStateChange?(isDenied ? .permissionDenied : .failed)
                DispatchQueue.main.asyncAfter(deadline: .now() + NearbyNetwork.retryDelay) { [weak self] in
                    guard let self, self.listener === listener else { return }
                    self.start(game: game)
                }
            case .setup, .cancelled:
                break
            @unknown default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.beginHandshake(with: connection)
        }
        listener.start(queue: .main)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        handshakes.values.forEach { $0.close() }
        handshakes = [:]
    }

    private func beginHandshake(with connection: NWConnection) {
        guard handshakes.count < Self.maxHandshakes else {
            connection.cancel()
            return
        }
        let link = BonjourLink(connection: connection)
        let id = ObjectIdentifier(link)
        handshakes[id] = link
        link.onStateChange = { [weak self, weak link] state in
            guard let self, let link else { return }
            self.handshakes[id] = nil
            if state == .ready {
                self.onLink?(link)
            }
        }
        link.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.handshakeTimeout) { [weak self, weak link] in
            guard let self, let link, self.handshakes[id] === link else { return }
            self.handshakes[id] = nil
            link.close()
        }
    }
}

// MARK: - Browser

final class BonjourBrowser: NearbyBrowser {
    var onStateChange: ((NearbyServiceState) -> Void)?
    var onGamesChange: (([NearbyGameListing]) -> Void)?

    private var browser: NWBrowser?
    private var endpoints: [String: NWEndpoint] = [:]

    deinit {
        browser?.cancel()
    }

    func start() {
        stop()
        onStateChange?(.starting)

        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(
            for: .bonjourWithTXTRecord(type: NearbyNetwork.serviceType, domain: nil),
            using: parameters
        )
        self.browser = browser
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self, let browser, self.browser === browser else { return }
            switch state {
            case .ready:
                self.onStateChange?(.ready)
            case .waiting(let error):
                self.onStateChange?(NearbyNetwork.isPermissionDenied(error) ? .permissionDenied : .starting)
            case .failed(let error):
                let isDenied = NearbyNetwork.isPermissionDenied(error)
                self.onStateChange?(isDenied ? .permissionDenied : .failed)
                // The next browser says nothing when it finds no games
                self.resultsChanged([])
                DispatchQueue.main.asyncAfter(deadline: .now() + NearbyNetwork.retryDelay) { [weak self] in
                    guard let self, self.browser === browser else { return }
                    self.start()
                }
            case .setup, .cancelled:
                break
            @unknown default:
                break
            }
        }
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            guard let self, let browser, self.browser === browser else { return }
            self.resultsChanged(results)
        }
        browser.start(queue: .main)
    }

    func stop() {
        browser?.cancel()
        browser = nil
        endpoints = [:]
    }

    func makeLink(to gameID: String) -> NearbyLink? {
        guard let endpoint = endpoints[gameID] else { return nil }
        return BonjourLink(connection: NWConnection(to: endpoint, using: NearbyNetwork.parameters(gameID: gameID)))
    }

    private func resultsChanged(_ results: Set<NWBrowser.Result>) {
        endpoints = [:]
        var games: [NearbyGameListing] = []
        for result in results {
            guard case .bonjour(let record) = result.metadata,
                  let id = record[NearbyNetwork.gameIDKey],
                  let hostName = record[NearbyNetwork.hostNameKey],
                  endpoints[id] == nil else { continue }
            endpoints[id] = result.endpoint
            games.append(NearbyGameListing(id: id, hostName: hostName))
        }
        onGamesChange?(games.sorted {
            ($0.hostName.localizedLowercase, $0.id) < ($1.hostName.localizedLowercase, $1.id)
        })
    }
}
