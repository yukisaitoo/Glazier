import ApplicationServices
import PrivateAPI
import Testing
@testable import WindowTracking

struct AXUIElementTests {
    /// Holds the private memory layout `id()` reads. A moved layout may also crash the test run here, which says the
    /// same. No message is sent: an element made from a token is not asked anything.
    @Test func theIdReadFromAnElementIsTheOneItWasMadeWith() throws {
        let id: AXUIElementID = 0x1234_5678_9ABC
        var token = Data()
        withUnsafeBytes(of: getpid()) { token.append(contentsOf: $0) }
        token.append(contentsOf: [0, 0, 0, 0])
        withUnsafeBytes(of: Int32(0x636f636f)) { token.append(contentsOf: $0) }
        withUnsafeBytes(of: id) { token.append(contentsOf: $0) }
        let element = try #require(_AXUIElementCreateWithRemoteToken(token as CFData))
        #expect(element.id() == id)
    }

    @Test func onlyAnElementWithoutTheAttributeRefusesAWriteWithoutSayingSo() {
        #expect(AXUIElement.isSettable(.success, true))
        #expect(!AXUIElement.isSettable(.success, false))
        #expect(!AXUIElement.isSettable(.attributeUnsupported, false))
        #expect(AXUIElement.isSettable(.cannotComplete, false))
    }
}
