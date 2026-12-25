#if DEBUG
import Carbon.HIToolbox
import Settings
import SettingsUI
import Switcher

/// One state of the app's windows worth looking at, on made-up data. The preview's picker lists these, and the
/// gallery draws each one.
struct PreviewScenario: Identifiable, Equatable {
    /// The window or menu a scenario is about.
    enum Surface: Equatable {
        case onboarding
        case menu
        case settings(SettingsPage)
        /// The Space number box as it is after a switch to the second Space, or, with `isBlank`, as it is when the
        /// next switch has started and not yet landed.
        case spaceNumber(isBlank: Bool)
        /// The window switcher's panel, listing this many made-up windows.
        case switcher(windows: Int, pictures: SwitcherSample.Pictures = .none)
        /// A Dock preview of this many made-up windows of one app.
        case dockPreview(windows: Int, withSheet: Bool = false)
    }

    /// Also the name of the scenario's pictures in the gallery.
    let id: String
    let group: String
    let title: String
    /// What to try, or what the picture cannot show.
    var hint: String?
    let surface: Surface
    var state = PreviewState()
    /// The ID of the shortcut row whose button starts out listening for keys.
    var recordsShortcutOf: String?

    static let all: [PreviewScenario] = onboarding + menu + general + snapping + spaces + spaceNumber + switcherPage + switcher
        + permissions + about

    private static func scenario(
        _ id: String, _ group: String, _ title: String, _ surface: Surface, hint: String? = nil,
        _ change: (inout PreviewState) -> Void = { _ in }
    ) -> PreviewScenario {
        var scenario = PreviewScenario(id: id, group: group, title: title, hint: hint, surface: surface)
        change(&scenario.state)
        return scenario
    }

    private static let grantHint = "In the preview, Open System Settings opens nothing and allows the permission at once."

    private static let onboarding = [
        scenario("onboarding-accessibility-missing", "Onboarding", "Nothing allowed yet", .onboarding, hint: grantHint) {
            ($0.accessibility, $0.screenRecording, $0.hasStarted) = (.notGranted, .notGranted, false)
        },
        scenario("onboarding-screen-recording-missing", "Onboarding", "Screen recording still to allow", .onboarding, hint: grantHint) {
            ($0.screenRecording, $0.hasStarted) = (.notGranted, false)
        },
        scenario("onboarding-menu-bar-hidden", "Onboarding", "Hidden from the menu bar", .onboarding, hint: grantHint) {
            ($0.accessibility, $0.showsMenuBarItem, $0.hasStarted) = (.notGranted, false, false)
        }
    ]

    private static let menu = [
        scenario("menu-normal", "Menu", "Setup finished", .menu),
        scenario("menu-finish-setup", "Menu", "A permission is missing", .menu) {
            ($0.accessibility, $0.screenRecording, $0.hasStarted) = (.notGranted, .notGranted, false)
        },
        scenario("menu-screen-recording-lost", "Menu", "Screen recording lost while running", .menu) { $0.screenRecording = .notGranted }
    ]

    private static let general = [
        scenario("general-login-off", "General", "Open at Login off", .settings(.general)),
        scenario("general-login-on", "General", "Open at Login on", .settings(.general)) { $0.loginItem = .enabled },
        scenario("general-login-waiting", "General", "Open at Login waiting for approval", .settings(.general)) {
            $0.loginItem = .needsApproval
        },
        scenario("general-menu-bar-hidden", "General", "Show in menu bar off", .settings(.general)) { $0.showsMenuBarItem = false }
    ]

    private static let recordHint = "Click a shortcut and type Shift A to see one turned down. A shortcut the running Glazier holds "
        + "fires there and cannot be recorded here."

    private static let snapping = [
        scenario("snapping-off", "Window Snapping", "Off", .settings(.windowSnapping)) { $0.snapping.isEnabled = false },
        scenario("snapping-on", "Window Snapping", "On", .settings(.windowSnapping)),
        scenario("snapping-no-cycling", "Window Snapping", "On, a repeated shortcut does nothing", .settings(.windowSnapping)) {
            $0.snapping.cyclesSizes = false
        },
        scenario("snapping-macos-tiles-too", "Window Snapping", "On, macOS tiles windows too", .settings(.windowSnapping)) {
            $0.macOSTilesOnDrag = true
        },
        scenario("snapping-drag-failed", "Window Snapping", "On, drag to snap could not start", .settings(.windowSnapping)) {
            $0.startFailures[.snapping] = .dragRefusedByMacOS
        },
        scenario("snapping-failed", "Window Snapping", "On, could not start", .settings(.windowSnapping)) {
            $0.startFailures[.snapping] = .missingInMacOS
        },
        scenario("snapping-not-set-up", "Window Snapping", "On, setup not finished", .settings(.windowSnapping)) {
            ($0.screenRecording, $0.hasStarted) = (.notGranted, false)
        },
        scenario("snapping-shortcut-none", "Window Snapping", "An action with no shortcut", .settings(.windowSnapping), hint: recordHint) {
            $0.setShortcut("fillScreen", nil)
        }
    ]

    private static let controlLeft = Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control])
    private static let controlOptionLeft = Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control, .option])
    private static let controlCommandLeft = Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: [.control, .command])
    private static let controlCommandRight = Shortcut(keyCode: UInt32(kVK_RightArrow), modifiers: [.control, .command])

    private static let spaces = [
        scenario("spaces-off", "Spaces", "Off", .settings(.spaces)) { $0.spaces.isEnabled = false },
        scenario("spaces-on", "Spaces", "On", .settings(.spaces)),
        scenario("spaces-failed", "Spaces", "On, could not start", .settings(.spaces)) {
            $0.startFailures[.spaces] = .refusedByMacOS
        },
        scenario("spaces-not-set-up", "Spaces", "On, setup not finished", .settings(.spaces)) {
            ($0.screenRecording, $0.hasStarted) = (.notGranted, false)
        },
        scenario("spaces-swipes", "Spaces", "On, trackpad swipes too", .settings(.spaces)) { $0.spaces.overridesSwipe = true },
        scenario("spaces-number", "Spaces", "On, Space number shown", .settings(.spaces)) { $0.spaces.showsNumber = true },
        scenario("spaces-shortcut-shared", "Spaces", "Two actions on one shortcut", .settings(.spaces), hint: recordHint) {
            $0.setShortcut("nextSpace", controlCommandLeft)
        },
        scenario(
            "spaces-shortcut-shared-snapping", "Spaces", "A shortcut that snapping uses too", .settings(.spaces), hint: recordHint
        ) {
            $0.setShortcut("nextSpace", controlOptionLeft)
        },
        scenario("spaces-shortcut-system", "Spaces", "A shortcut macOS also uses", .settings(.spaces), hint: recordHint) {
            $0.setShortcut("previousSpace", controlLeft)
            $0.systemShortcuts = [controlLeft]
        },
        scenario("spaces-shortcut-claimed", "Spaces", "A shortcut another app has claimed", .settings(.spaces), hint: recordHint) {
            $0.failures = [controlCommandRight: .claimedByAnotherApp]
        },
        scenario("spaces-shortcut-refused", "Spaces", "A shortcut macOS turns down", .settings(.spaces), hint: recordHint) {
            // -50 is paramErr, a stand-in: the page never shows the number.
            $0.failures = [controlCommandRight: .refused(-50)]
        },
        {
            var recording = scenario(
                "spaces-shortcut-recording", "Spaces", "A shortcut being recorded", .settings(.spaces), hint: recordHint)
            recording.recordsShortcutOf = "previousSpace"
            return recording
        }()
    ]

    private static let spaceNumberHint = "In the preview the box goes after a moment, as it does in use: click Show Again to see "
        + "it again. The picture shows its shape and type, not its material."

    private static let spaceNumber = [
        scenario("space-number", "Space number", "After a switch", .spaceNumber(isBlank: false), hint: spaceNumberHint) {
            $0.spaces.showsNumber = true
        },
        scenario("space-number-blank", "Space number", "Between two fast switches", .spaceNumber(isBlank: true), hint: spaceNumberHint) {
            $0.spaces.showsNumber = true
        }
    ]

    private static let switcherHint = "In the preview the windows are made up, with the icons of apps that are running, and picking "
        + "one brings nothing forward. Tab and the arrow keys move, Return and Escape close. Clicks do nothing here: they need the "
        + "app's event tap, which the preview does not start. The picture shows the glass as a flat fill."

    private static let dockPreviewHint = "In the preview it shows in the middle of the screen, on made-up windows, and stays until "
        + "another scenario is picked. The real one shows beside the Dock icon the pointer rests on."

    private static let switcherPage = [
        scenario("switcher-page-off", "Window Switcher", "Off, Dock previews on", .settings(.windowSwitcher)) {
            $0.switcher.isEnabled = false
        },
        scenario("switcher-page-all-off", "Window Switcher", "Off, Dock previews off", .settings(.windowSwitcher)) {
            ($0.switcher.isEnabled, $0.switcher.showsDockPreviews) = (false, false)
        },
        scenario("switcher-page-on", "Window Switcher", "On", .settings(.windowSwitcher)),
        scenario("switcher-page-exceptions-removed", "Window Switcher", "On, built-in exceptions removed", .settings(.windowSwitcher)) {
            $0.switcher.exceptions.removeLast(8)
        },
        scenario("switcher-page-exceptions-long", "Window Switcher", "On, exceptions with several rules", .settings(.windowSwitcher)) {
            $0.switcher.exceptions = [
                AppException(
                    bundleIdentifier: "com.apple.ScreenSharing", isHiddenFromSwitcher: true, getsCommandTab: true,
                    isLeftOutOfDockPreviews: true),
                AppException(
                    bundleIdentifier: "com.example.an-app-that-is-gone", isHiddenFromSwitcher: true, getsCommandTab: true),
                AppException(bundleIdentifier: "com.apple.TextEdit")
            ]
        },
        scenario("switcher-page-failed", "Window Switcher", "On, could not start", .settings(.windowSwitcher)) {
            $0.startFailures[.switcher] = .commandTabTaken
        },
        scenario("switcher-page-not-set-up", "Window Switcher", "On, setup not finished", .settings(.windowSwitcher)) {
            ($0.screenRecording, $0.hasStarted) = (.notGranted, false)
        },
        scenario("switcher-page-previews-failed", "Window Switcher", "On, Dock previews could not start", .settings(.windowSwitcher)) {
            $0.startFailures[.dockPreviews] = .otherCopyRunning
        },
        scenario("switcher-page-picks-on-release", "Window Switcher", "On, releasing Command chooses", .settings(.windowSwitcher)) {
            $0.switcher.staysOpenOnRelease = false
        }
    ]

    private static let switcher = [
        scenario("switcher-few", "Window switcher panel", "A few windows, no screen recording", .switcher(windows: 5), hint: switcherHint),
        scenario(
            "switcher-pictures", "Window switcher panel", "Pictures of the windows", .switcher(windows: 12, pictures: .captured),
            hint: switcherHint),
        scenario(
            "switcher-pictures-awaited", "Window switcher panel", "Before the first pictures land",
            .switcher(windows: 12, pictures: .awaited), hint: switcherHint),
        scenario("switcher-rows", "Window switcher panel", "More than one row", .switcher(windows: 12), hint: switcherHint),
        scenario("switcher-many", "Window switcher panel", "More windows than fit", .switcher(windows: 40), hint: switcherHint),
        scenario("switcher-small", "Window switcher panel", "Small", .switcher(windows: 12), hint: switcherHint) {
            $0.switcher.size = .small
        },
        scenario("switcher-large", "Window switcher panel", "Large", .switcher(windows: 12), hint: switcherHint) {
            $0.switcher.size = .large
        },
        scenario(
            "switcher-large-pictures", "Window switcher panel", "Large, pictures of the windows",
            .switcher(windows: 12, pictures: .captured), hint: switcherHint
        ) {
            $0.switcher.size = .large
        },
        scenario("switcher-empty", "Window switcher panel", "No windows", .switcher(windows: 0), hint: switcherHint),
        scenario("dock-preview", "Dock preview", "An app with three windows", .dockPreview(windows: 3), hint: dockPreviewHint),
        scenario(
            "dock-preview-sheet", "Dock preview", "A sheet hangs past the first window", .dockPreview(windows: 3, withSheet: true),
            hint: dockPreviewHint),
        scenario("dock-preview-many", "Dock preview", "More windows than fit", .dockPreview(windows: 24), hint: dockPreviewHint),
        scenario("dock-preview-small", "Dock preview", "Small", .dockPreview(windows: 3), hint: dockPreviewHint) {
            $0.switcher.dockPreviewSize = .small
        },
        scenario("dock-preview-large", "Dock preview", "Large", .dockPreview(windows: 3), hint: dockPreviewHint) {
            $0.switcher.dockPreviewSize = .large
        },
        scenario(
            "dock-preview-large-many", "Dock preview", "Large, more windows than fit", .dockPreview(windows: 24), hint: dockPreviewHint
        ) {
            $0.switcher.dockPreviewSize = .large
        }
    ]

    private static let permissions = [
        scenario("permissions-all-allowed", "Permissions", "Both allowed", .settings(.permissions)),
        scenario(
            "permissions-screen-recording-lost", "Permissions", "Screen recording lost while running", .settings(.permissions),
            hint: grantHint
        ) {
            $0.screenRecording = .notGranted
        },
        scenario("permissions-accessibility-missing", "Permissions", "Nothing allowed yet", .settings(.permissions), hint: grantHint) {
            ($0.accessibility, $0.screenRecording, $0.hasStarted) = (.notGranted, .notGranted, false)
        }
    ]

    private static let about = [scenario("about", "About", "About", .settings(.about))]
}
#endif
