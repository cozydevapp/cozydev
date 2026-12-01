import Foundation

/// The developer switch: `COZYDEV_DEV=1` in the app's environment. With it on, the app listens for
/// `cozydev-theme remote` on a Unix-domain socket in its state folder, reloads the doc `COZYDEV_THEME` names
/// whenever it changes, and has View > Developer View. With it off, none of that exists: no socket, no watcher, no
/// menu item and no HUD. Nothing ships with it on.
public enum DeveloperSwitch {
    public static let variable = "COZYDEV_DEV"

    /// On only for exactly `1`.
    public static func isOn(environment: [String: String]) -> Bool {
        environment[variable] == "1"
    }

    /// The socket's name in the state folder (`SessionPolicy.directory`).
    public static let socketName = "remote.sock"

    /// The socket the app with the switch on listens on, and `cozydev-theme remote` talks to: `remote.sock` in the
    /// state folder, which `COZYDEV_STATE_DIR` moves, as it moves the session.
    public static func socketURL(environment: [String: String], home: URL) -> URL {
        SessionPolicy.directory(environment: environment, home: home).appendingPathComponent(socketName)
    }

    /// The remote's socket as the app opens it at launch: listening at `socketURL` when the switch is on, and nil,
    /// with no file made, when it is off. Throws when the switch is on but the socket cannot be opened.
    public static func openRemote(
        environment: [String: String], home: URL, queue: DispatchQueue, handler: @escaping (String) -> String
    ) throws -> RemoteServer? {
        guard isOn(environment: environment) else { return nil }
        return try RemoteServer(path: socketURL(environment: environment, home: home).path, queue: queue, handler: handler)
    }
}
