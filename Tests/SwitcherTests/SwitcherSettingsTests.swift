import Settings
@testable import Switcher
import Testing
import TestSupport

@Suite struct SwitcherSettingsTests {
    @Test func aNewUserHasTheBuiltInExceptions() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty())
        #expect(SwitcherSettings(from: store).exceptions == AppException.builtIn)
    }

    @Test func everySettingIsReadBackAsWritten() throws {
        let defaults = try TemporaryDefaults.empty()
        var both = [
            SwitcherSettings(
                isEnabled: true, staysOpenOnRelease: false, size: .large, showOn: .screenWithPointer,
                exceptions: [AppException(bundleIdentifier: "com.foo", getsCommandTab: true)]),
            SwitcherSettings(isEnabled: false, staysOpenOnRelease: true, size: .small, showOn: .screenWithMenuBar)
        ]
        // The second sample keeps the defaults, so each of the two is written both ways.
        (both[0].showsDockPreviews, both[0].dockPreviewsCurrentSpaceOnly) = (false, true)
        both[0].dockPreviewSize = .small
        for written in both {
            written.write(to: SettingsStore(defaults: defaults))
            #expect(SwitcherSettings(from: SettingsStore(defaults: defaults)) == written)
        }
    }

    @Test func aNewUsersSwitcherIsOnAndStaysOpenWhenCommandComesUp() throws {
        let store = SettingsStore(defaults: try TemporaryDefaults.empty())
        #expect(SwitcherSettings(from: store).isEnabled)
        #expect(SwitcherSettings(from: store).staysOpenOnRelease)
    }

    @Test func aSizeOrScreenNameThisVersionDoesNotKnowReadsAsTheDefault() throws {
        let defaults = try TemporaryDefaults.empty()
        defaults.set("enormous", forKey: SwitcherSettings.sizeKey.name)
        defaults.set("enormous", forKey: SwitcherSettings.dockPreviewSizeKey.name)
        defaults.set("everyScreen", forKey: SwitcherSettings.showOnKey.name)
        let settings = SwitcherSettings(from: SettingsStore(defaults: defaults))
        #expect(settings.size == .medium)
        #expect(settings.dockPreviewSize == .medium)
        #expect(settings.showOn == .activeScreen)
    }

    @Test func theBuiltInListIsNotStoredSoALaterVersionsListApplies() throws {
        let defaults = try TemporaryDefaults.empty()
        let store = SettingsStore(defaults: defaults)
        SwitcherSettings(isEnabled: true, exceptions: [AppException(bundleIdentifier: "com.foo")]).write(to: store)
        #expect(defaults.object(forKey: SwitcherSettings.exceptionsKey.name) != nil)
        SwitcherSettings(isEnabled: true).write(to: store)
        #expect(defaults.object(forKey: SwitcherSettings.exceptionsKey.name) == nil)
        #expect(SwitcherSettings(from: store).exceptions == AppException.builtIn)
    }

    @Test func aListTheUserEmptiedStaysEmpty() throws {
        let defaults = try TemporaryDefaults.empty()
        SwitcherSettings(isEnabled: true, exceptions: []).write(to: SettingsStore(defaults: defaults))
        #expect(SwitcherSettings(from: SettingsStore(defaults: defaults)).exceptions.isEmpty)
    }

    @Test func anEntryThatCannotBeReadIsLeftOutAndTheOthersAreKept() {
        let text = """
            [{"bundleIdentifier":"com.a","isHiddenFromSwitcher":true,"ignoresCommandTab":false,"isLeftOutOfDockPreviews":false},
             {"bundleIdentifier":"com.b","isHiddenFromSwitcher":false,"ignoresCommandTab":"onTuesdays","isLeftOutOfDockPreviews":false},
             3,
             {"bundleIdentifier":"com.c","isHiddenFromSwitcher":false,"ignoresCommandTab":true,"isLeftOutOfDockPreviews":true}]
            """
        #expect(SwitcherSettings.exceptions(fromJSON: text) == [
            AppException(bundleIdentifier: "com.a", isHiddenFromSwitcher: true),
            AppException(bundleIdentifier: "com.c", getsCommandTab: true, isLeftOutOfDockPreviews: true)
        ])
    }

    @Test func textThatIsNotAListGivesTheBuiltInExceptions() {
        #expect(SwitcherSettings.exceptions(fromJSON: #"{"bundleIdentifier":"com.a"}"#) == AppException.builtIn)
        #expect(SwitcherSettings.exceptions(fromJSON: "not json") == AppException.builtIn)
    }
}
