import AppKit

/// Starts the app and never returns.
@MainActor
public func runApp() -> Never {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    // NSApplication holds its delegate weakly, so this frame keeps it alive for the life of the process.
    app.delegate = delegate
    // No Dock icon and no app menu: the menu bar item is the whole visible surface.
    // Info.plist sets LSUIElement too, so the Dock icon never flashes during launch.
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
    exit(0)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarItem: MenuBarItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if runProbeIfRequested() { return }
        #endif
        menuBarItem = MenuBarItem()
    }

    #if DEBUG
    /// A dev build started with `--probe` runs that one check and quits, with no menu bar item.
    private func runProbeIfRequested() -> Bool {
        do {
            guard let command = try ProbeCommand.parse(CommandLine.arguments) else { return false }
            Task {
                await ProbeRunner.run(command)
                NSApp.terminate(nil)
            }
        } catch {
            FileHandle.standardError.write(Data("probe: \(error.message)\n".utf8))
            exit(2)
        }
        return true
    }
    #endif
}
