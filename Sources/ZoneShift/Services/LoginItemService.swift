import Foundation
import ServiceManagement

@MainActor
final class LoginItemService: ObservableObject {
    @Published var isEnabled: Bool = false
    @Published var statusMessage: String?

    init() {
        refreshStatus()
    }

    func refreshStatus() {
        let status = SMAppService.mainApp.status
        isEnabled = (status == .enabled)
    }

    func setEnabled(_ enabled: Bool) {
        statusMessage = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshStatus()
        } catch {
            refreshStatus()
            statusMessage = "Move ZoneShift.app to /Applications to enable Launch at Login (\(error.localizedDescription))."
        }
    }
}
