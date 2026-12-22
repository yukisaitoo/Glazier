@testable import DesktopModel
import Foundation
import Testing

struct DesktopSpaceRowTests {
    private func space(_ id: UInt64, type: Int = 0) -> [String: Any] {
        ["id64": NSNumber(value: id), "ManagedSpaceID": NSNumber(value: id), "type": NSNumber(value: type)]
    }

    private func display(_ identifier: String? = "A1B2", _ spaces: [Any], current: [String: Any]?) -> [String: Any] {
        var display: [String: Any] = ["Spaces": spaces]
        display["Display Identifier"] = identifier
        display["Current Space"] = current
        return display
    }

    @Test func aRowKeepsTheWindowServersOrder() {
        let row = DesktopSpaceRow(display("A1B2", [space(4), space(44), space(61)], current: space(44)))
        #expect(row == DesktopSpaceRow(displayIdentifier: "A1B2", spaces: [.init(id: 4), .init(id: 44), .init(id: 61)], current: 44))
    }

    @Test func aFullScreenSpaceIsNotADesktop() {
        let row = DesktopSpaceRow(display("A1B2", [space(4), space(70, type: 4)], current: space(4)))
        #expect(row?.spaces == [.init(id: 4, isDesktop: true), .init(id: 70, isDesktop: false)])
    }

    @Test func aSpaceWithNoTypeIsNotTakenForADesktop() {
        let row = DesktopSpaceRow(display("A1B2", [["id64": NSNumber(value: 4)]], current: space(4)))
        #expect(row?.spaces == [.init(id: 4, isDesktop: false)])
    }

    @Test func anEntryThatIsNoSpaceIsLeftOut() {
        let row = DesktopSpaceRow(display("A1B2", [space(4), "not a space", [String: Any](), space(44)], current: space(4)))
        #expect(row?.spaces.map(\.id) == [4, 44])
    }

    @Test func aDisplayWithNoIdentifierOrNoCurrentSpaceIsNoRow() {
        #expect(DesktopSpaceRow(display(nil, [space(4)], current: space(4))) == nil)
        #expect(DesktopSpaceRow(display("A1B2", [space(4)], current: nil)) == nil)
        #expect(DesktopSpaceRow(display("A1B2", [space(4)], current: [:])) == nil)
    }

    @Test func aDisplayWithNoSpaceListHasAnEmptyRow() {
        #expect(DesktopSpaceRow(["Display Identifier": "A1B2", "Current Space": space(4)])?.spaces.isEmpty == true)
    }
}
