import Foundation

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: String { path }
    let name: String
    let bundleIdentifier: String
    let path: String

    var url: URL {
        URL(fileURLWithPath: path)
    }
}
