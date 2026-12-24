import Darwin
import DesktopModel
import Foundation

/// The ways this process can die that AppKit does not announce, each made to give macOS's Command Tab back first.
/// A signal that asks the process to end also waits for window captures macOS has not answered yet. A trap does
/// not: its handler runs on the thread that trapped, in the middle of whatever that thread held.
/// A quit through the menu or `terminate` is not one of them: the app delegate hears of that.
/// Nothing can be done about a hard kill or a crash in native code. The next launch repairs those.
/// See docs/research/input.md "A process can run code on its way out for some signals and not for others".
public enum ExitSignals {
    private static let queued = [SIGTERM, SIGINT, SIGHUP]
    // Never read: it keeps the sources alive.
    nonisolated(unsafe) private static var sources: [DispatchSourceSignal] = []

    /// Call once, at launch, on the main thread.
    public static func install() {
        guard sources.isEmpty else { return }
        // Not the main queue: a quit must not wait for a main thread that is stuck.
        let queue = DispatchQueue(label: "Glazier exit signals")
        sources = queued.map { number in
            // Ignored first, or the signal's default action ends the process before the source is asked.
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: queue)
            source.setEventHandler {
                SystemCommandTab.giveBack()
                Desktop.finishCaptures()
                // Again: the main thread runs on during that wait, and an app coming forward takes Command Tab.
                SystemCommandTab.giveBack()
                // Not `exit`: that runs the exit handlers and static destructors while other threads still run.
                _exit(0)
            }
            source.resume()
            return source
        }
        // A Swift runtime trap. The thread is stopped on the trapping instruction, so the handler runs at once
        // and on that thread. It then puts the default action back and returns: the instruction traps again
        // and macOS writes its crash report as if the handler had not been there.
        signal(SIGTRAP) { number in
            SystemCommandTab.giveBack()
            signal(number, SIG_DFL)
        }
        // After the handler the Objective-C runtime aborts as it always does.
        NSSetUncaughtExceptionHandler { _ in SystemCommandTab.giveBack() }
        // A process starts with the signal mask of the thread that started it, and a blocked signal reaches
        // neither a handler nor a source.
        var handled = sigset_t()
        sigemptyset(&handled)
        (queued + [SIGTRAP]).forEach { sigaddset(&handled, $0) }
        pthread_sigmask(SIG_UNBLOCK, &handled, nil)
    }
}
