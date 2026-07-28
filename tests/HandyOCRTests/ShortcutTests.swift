import XCTest
@testable import HandyOCR

final class ShortcutTests: XCTestCase {
    func testDefaultShortcut() throws {
        let shortcut = try Shortcut.parse("cmd+shift+2")
        XCTAssertEqual(shortcut.storageValue, "cmd+shift+2")
        XCTAssertEqual(shortcut.displayValue, "⇧⌘2")
    }

    func testSymbolicShortcut() throws {
        XCTAssertEqual(try Shortcut.parse("⌘⇧2"), try Shortcut.parse("cmd+shift+2"))
    }

    func testShortcutRequiresModifier() {
        XCTAssertThrowsError(try Shortcut.parse("2"))
    }
}
