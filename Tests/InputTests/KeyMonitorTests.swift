import AppKit
import Input
import Settings
import Testing

@MainActor
@Suite struct KeyMonitorTests {
    @Test func eachModifierOfAShortcutIsRead() {
        #expect(KeyMonitor.modifiers(.command) == [.command])
        #expect(KeyMonitor.modifiers(.shift) == [.shift])
        #expect(KeyMonitor.modifiers(.option) == [.option])
        #expect(KeyMonitor.modifiers(.control) == [.control])
        #expect(KeyMonitor.modifiers([.command, .shift, .option, .control]) == [.command, .shift, .option, .control])
    }

    @Test func capsLockFnAndTheKeypadAreNotModifiersOfAShortcut() {
        #expect(KeyMonitor.modifiers([.capsLock, .function, .numericPad]).isEmpty)
        #expect(KeyMonitor.modifiers([.capsLock, .control]) == [.control])
    }
}
