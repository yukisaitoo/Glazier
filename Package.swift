// swift-tools-version: 6.2
import PackageDescription

// Every target takes one of these, so a warning fails `swift build` and `swift test` alike.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]
let strictC: [CSetting] = [.treatAllWarnings(as: .error)]

// The window tracking engine carried over from AltTab keeps Swift 5 mode: its threading is hand-tuned and measured.
let carriedOver: [SwiftSetting] = strict + [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Glazier",
    platforms: [.macOS("27.0")],
    targets: [
        .executableTarget(name: "Glazier", dependencies: ["AppShell"], swiftSettings: strict),
        .target(
            name: "AppShell",
            dependencies: [
                "SettingsUI", "Snapping", "SpaceSwitching", "Switcher", "DesktopModel", "Actions", "Input", "Permissions",
                "Settings", "SpaceSwitchCore", "PrivateAPI"
            ],
            swiftSettings: strict
        ),
        .target(
            name: "SettingsUI", dependencies: ["Snapping", "SpaceSwitching", "Switcher", "Input", "Permissions", "Settings"],
            swiftSettings: strict),
        .target(name: "Actions", dependencies: ["Settings"], swiftSettings: strict),
        .target(name: "Input", dependencies: ["Settings"], swiftSettings: strict),
        .target(name: "Permissions", dependencies: ["PrivateAPI"], swiftSettings: strict),
        .target(name: "Settings", swiftSettings: strict),
        .target(
            name: "SpaceSwitching",
            dependencies: ["DesktopModel", "Input", "Settings", "SpaceSwitchCore", "PrivateAPI"],
            swiftSettings: strict
        ),
        .target(name: "Snapping", dependencies: ["DesktopModel", "Input", "Settings"], swiftSettings: strict),
        .target(name: "Switcher", dependencies: ["DesktopModel", "Input", "Settings", "PrivateAPI"], swiftSettings: strict),
        .target(name: "DesktopModel", dependencies: ["WindowTracking", "PrivateAPI"], swiftSettings: strict),
        .target(name: "WindowTracking", dependencies: ["ExceptionCatcher", "PrivateAPI"], swiftSettings: carriedOver),
        .target(name: "ExceptionCatcher", cSettings: strictC),
        .target(name: "SpaceSwitchCore", dependencies: ["PrivateAPI"], cSettings: strictC),
        .target(
            name: "PrivateAPI",
            cSettings: strictC,
            // SkyLight is a private framework: the SDK lists it outside the folder the linker searches by itself.
            linkerSettings: [.unsafeFlags(["-F/System/Library/PrivateFrameworks"]), .linkedFramework("SkyLight")]
        ),
        .target(name: "VirtualDisplayAPI", cSettings: strictC),
        .target(name: "TestSupport", dependencies: ["DesktopModel"], swiftSettings: strict),
        .executableTarget(name: "GlazierFixture", dependencies: ["VirtualDisplayAPI"], swiftSettings: strict),
        .testTarget(name: "ActionsTests", dependencies: ["Actions", "Input", "Settings"], swiftSettings: strict),
        .testTarget(
            name: "AppShellTests",
            dependencies: [
                "AppShell", "Actions", "SettingsUI", "Snapping", "SpaceSwitching", "Switcher", "Input", "Permissions", "Settings",
                "TestSupport"
            ],
            swiftSettings: strict
        ),
        // Tests of the probes, the preview and the offscreen renders, none of which is in the shipped app.
        .testTarget(
            name: "ToolingTests",
            dependencies: [
                "AppShell", "DesktopModel", "SettingsUI", "Snapping", "SpaceSwitching", "Switcher", "Permissions", "Settings",
                "TestSupport"
            ],
            swiftSettings: strict
        ),
        .testTarget(name: "DesktopModelTests", dependencies: ["DesktopModel", "WindowTracking", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "SnappingTests", dependencies: ["Snapping", "DesktopModel", "Settings", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "SwitcherTests", dependencies: ["Switcher", "DesktopModel", "Settings", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "InputTests", dependencies: ["Input", "Settings"], swiftSettings: strict),
        .testTarget(name: "PermissionsTests", dependencies: ["Permissions", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "SettingsTests", dependencies: ["Settings", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "SettingsUITests", dependencies: ["SettingsUI", "Switcher", "Input", "TestSupport"], swiftSettings: strict),
        .testTarget(name: "SpaceSwitchCoreTests", dependencies: ["SpaceSwitchCore", "PrivateAPI"], swiftSettings: strict),
        .testTarget(
            name: "SpaceSwitchingTests",
            dependencies: ["SpaceSwitching", "DesktopModel", "Settings", "TestSupport"],
            swiftSettings: strict
        ),
        .testTarget(name: "ExceptionCatcherTests", dependencies: ["ExceptionCatcher"], swiftSettings: strict),
        .testTarget(name: "WindowTrackingTests", dependencies: ["WindowTracking", "PrivateAPI"], swiftSettings: carriedOver)
    ],
    swiftLanguageModes: [.v6]
)
