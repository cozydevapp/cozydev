import ServiceManagement

/// cozydev as the system's login item (`SMAppService.mainApp`): the system remembers it, and the setting shows what
/// the system says and stores nothing.
enum LoginItem {
    /// Whether the system says the app is registered to start at login.
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Registers or unregisters the app; the error's words when the system refuses, else nil.
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
