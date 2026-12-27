import SwiftUI
import UIKit

enum TapLog {
    static func write(_ text: String) {
        let line = String(format: "%.3f ", ProcessInfo.processInfo.systemUptime) + text + "\n"
        let path = "/tmp/taplog.txt"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let handle = FileHandle(forWritingAtPath: path) else { return }
        handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
    }

    static func watch() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        for window in windows where !(window.gestureRecognizers ?? []).contains(where: { $0 is Watcher }) {
            window.addGestureRecognizer(Watcher())
        }
    }

    final class Watcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
            delegate = self
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
        private func note(_ name: String, _ touches: Set<UITouch>) {
            for t in touches {
                let hit = view?.hitTest(t.location(in: view), with: nil).map { String(describing: type(of: $0)) } ?? "nil"
                TapLog.write("\(name) \(t.location(in: view)) at \(String(format: "%.3f", t.timestamp)) hit \(hit) recognizers \((t.gestureRecognizers ?? []).map { "\(type(of: $0)):\($0.state.rawValue)" })")
            }
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { note("began", touches) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { note("moved", touches) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { note("ended", touches); state = .failed }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { note("cancelled", touches); state = .failed }
    }
}
