import Foundation
import Settings
import Testing

@Suite struct SettingsStoreTests {
    private let flag = SettingKey(.general, "flag", default: true)
    private let count = SettingKey(.general, "count", default: 3)
    private let label = SettingKey(.general, "label", default: "none")
    private let shortcut = SettingKey<Shortcut?>(.shortcuts, "test", default: Shortcut(keyCode: 5, modifiers: [.control]))

    @Test func keyNameStartsWithItsOwner() {
        #expect(flag.name == "general.flag")
        #expect(shortcut.name == "shortcuts.test")
    }

    @Test func missingValueReadsAsTheDefault() throws {
        try withTemporaryDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            #expect(store.value(flag) == true)
            #expect(store.value(count) == 3)
            #expect(store.value(shortcut) == Shortcut(keyCode: 5, modifiers: [.control]))
        }
    }

    @Test func savedValuesAreReadBackByANewStore() throws {
        try withTemporaryDefaults { defaults in
            let saved = Shortcut(keyCode: 9, modifiers: [.command, .option])
            let store = SettingsStore(defaults: defaults)
            store.set(false, for: flag)
            store.set(7, for: count)
            store.set("seven", for: label)
            store.set(saved, for: shortcut)
            let reopened = SettingsStore(defaults: defaults)
            #expect(reopened.value(flag) == false)
            #expect(reopened.value(count) == 7)
            #expect(reopened.value(label) == "seven")
            #expect(reopened.value(shortcut) == saved)
        }
    }

    @Test func aClearedShortcutIsNotTheDefault() throws {
        try withTemporaryDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            store.set(nil, for: shortcut)
            #expect(store.value(shortcut) == nil)
        }
    }

    @Test func plainValuesAreStoredAsThemselves() throws {
        try withTemporaryDefaults { defaults in
            SettingsStore(defaults: defaults).set(false, for: flag)
            #expect(defaults.object(forKey: flag.name) as? Bool == false)
            defaults.set(11, forKey: count.name)
            #expect(SettingsStore(defaults: defaults).value(count) == 11)
        }
    }

    @Test func aStoredValueOfTheWrongTypeReadsAsTheDefault() throws {
        try withTemporaryDefaults { defaults in
            defaults.set("not a number", forKey: count.name)
            defaults.set("not a shortcut", forKey: shortcut.name)
            defaults.set(Data("not json".utf8), forKey: flag.name)
            let store = SettingsStore(defaults: defaults)
            #expect(store.value(count) == 3)
            #expect(store.value(shortcut) == Shortcut(keyCode: 5, modifiers: [.control]))
            #expect(store.value(flag) == true)
        }
    }

    @Test func resetRemovesTheStoredValue() throws {
        try withTemporaryDefaults { defaults in
            let store = SettingsStore(defaults: defaults)
            store.set(false, for: flag)
            store.set(nil, for: shortcut)
            store.reset(flag)
            store.reset(shortcut)
            #expect(store.value(flag) == true)
            #expect(defaults.object(forKey: flag.name) == nil)
            #expect(defaults.object(forKey: shortcut.name) == nil)
        }
    }

    /// A preferences domain that belongs to one test, emptied before and after it.
    private func withTemporaryDefaults(_ name: String = #function, _ body: (UserDefaults) -> Void) throws {
        let suite = "GlazierTests.SettingsStore.\(name)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            // Emptying a domain leaves an empty file in the user's Preferences folder, so the file is removed too.
            // Synchronize first, so no write is still pending when it is removed.
            CFPreferencesAppSynchronize(suite as CFString)
            let file = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Preferences/\(suite).plist")
            try? FileManager.default.removeItem(at: file)
        }
        body(defaults)
    }
}
