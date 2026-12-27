import Foundation
import Network

/// Prints what a connection with the wrong code goes through
public func runProbe() {
    let advertiser = BonjourAdvertiser()
    advertiser.onStateChange = { print("advertiser \($0)") }
    advertiser.start(game: NearbyGameListing(id: "probe", hostName: "Probe"), code: "4821")
    let parameters = NWParameters()
    let browser = NWBrowser(for: .bonjour(type: NearbyNetwork.serviceType, domain: nil), using: parameters)
    var connection: NWConnection?
    let start = Date()
    browser.browseResultsChangedHandler = { results, _ in
        guard connection == nil, let result = results.first else { return }
        let new = NWConnection(to: result.endpoint, using: NearbyNetwork.parameters(code: "1111"))
        connection = new
        new.stateUpdateHandler = { print(String(format: "%.2f", Date().timeIntervalSince(start)), "state", $0) }
        new.start(queue: .main)
    }
    browser.start(queue: .main)
    DispatchQueue.main.asyncAfter(deadline: .now() + 20) { _ = (advertiser, connection); exit(0) }
}
