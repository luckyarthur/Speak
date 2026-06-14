import Foundation

enum AppConfig {
    /// Base URL of the backend token server.
    ///
    /// - iOS Simulator can reach the Mac via `http://localhost:8080`.
    /// - A physical device must use your Mac's LAN IP instead,
    ///   e.g. `http://192.168.1.50:8080` (run `ipconfig getifaddr en0`).
    static let baseURL = URL(string: "http://localhost:8080")!
}
