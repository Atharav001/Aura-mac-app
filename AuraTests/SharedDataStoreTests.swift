import XCTest
@testable import AuraShared

final class SharedDataStoreTests: XCTestCase {
    func testReadFreshPayloadFindsTasksFromAppGroup() {
        let payload = SharedDataStore.readFreshPayload()
        XCTAssertFalse(payload.lists.isEmpty, "Expected at least one todo list")
        let itemCount = payload.lists.reduce(0) { $0 + $1.items.count }
        XCTAssertGreaterThan(itemCount, 0, "Expected shared todo items in app group storage")
    }
}
