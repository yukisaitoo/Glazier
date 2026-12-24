import XCTest
@testable import WindowTracking

/// The guard on the one bug class the replay harness is structurally blind to, for the fields the bridge
/// still copies by hand. The PER-WINDOW fields are not among them: a live `Window` stores its
/// `TrackedWindow` (`Window.tracked`), so the bridge hands the whole record over and back.
///
/// `TrackedWindowStateBridge.snapshot()` builds a FRESH `TrackedWindowState()` for every dispatch; why that
/// makes an unparked field silently reset is on `TrackedWindowState.Carried`.
///
/// So every stored property of `TrackedWindowState` must be CLASSIFIED here, and the class it is put in is a
/// claim about how it survives between dispatches:
///
///   - `carried` — the one field with no live-model home. Its own properties are parked wholesale by the
///     bridge, so anything nested inside it is safe by construction. New reducer memory belongs in there.
///   - `projections` — rebuilt from the live model on every snapshot (`Windows.list`, `TabGroups.table`,
///     the `Spaces` topology…). Safe because the model, not the struct, is the source of truth.
///   - `perDispatch` — deliberately fresh each input. Only `now`, which is stamped by the shell.
///
/// Adding a field to `TrackedWindowState` without deciding which of the three it is fails this test. That is
/// the entire point: the decision is cheap, and getting it wrong by DEFAULT is silent.
final class TrackedWindowStateFieldsTests: XCTestCase {

    /// Rebuilt from the live model by `snapshot()`. If you add one here, rebuild it in `snapshot()`, and write
    /// it back in `apply()` only if the reducer mutates it and the live model owns the result (`apps` and
    /// `visibleSpaces` are snapshot-only).
    private static let projections: Set<String> = [
        "windows", "apps", "groups", "held", "visibleSpaces", "frontmostPid",
    ]

    /// Stamped fresh per dispatch, on purpose.
    private static let perDispatch: Set<String> = ["now"]

    func testEveryStateFieldIsClassifiedAsCarriedProjectedOrPerDispatch() {
        let fields = Set(Mirror(reflecting: TrackedWindowState()).children.compactMap(\.label))
        let classified = Self.projections.union(Self.perDispatch).union(["carried"])
        XCTAssertEqual(fields.subtracting(classified), [], """
            Stored on TrackedWindowState but not classified, so silently reset before every input. Either move it into \
            `TrackedWindowState.Carried`, which is right for anything one event writes and another reads, or list it in \
            `projections` here and rebuild it in `TrackedWindowStateBridge.snapshot()` (and write it back in `apply()` \
            if the reducer changes it for the live model).
            """)
        XCTAssertEqual(classified.subtracting(fields), [], "classified but no longer stored: it would excuse a new field of that name")
    }
}
