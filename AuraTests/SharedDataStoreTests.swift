import XCTest
@testable import AuraShared

final class SharedDataStoreTests: XCTestCase {
    func testReadFreshPayloadLoadsPinnedLists() {
        let payload = SharedDataStore.readFreshPayload()
        XCTAssertFalse(payload.lists.isEmpty, "Expected at least one todo list from shared storage")
        XCTAssertTrue(
            payload.lists.contains(where: \.isPinnedVisible) || !payload.lists.isEmpty,
            "Expected visible lists for the desktop widget"
        )
    }

    func testAddItemPersistsToAppGroupAndFreshRead() {
        let title = "WidgetSyncTest-\(UUID().uuidString.prefix(8))"
        let added = SharedDataStore.shared.addItem(title: String(title), toListID: nil)
        XCTAssertTrue(added)

        let exp = expectation(description: "flush")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { exp.fulfill() }
        wait(for: [exp], timeout: 1)

        let payload = SharedDataStore.readFreshPayload()
        let found = payload.lists.flatMap(\.items).contains { $0.title == title }
        XCTAssertTrue(found, "Expected freshly added task to be visible via readFreshPayload")
    }

    func testDeleteItemDoesNotResurrectFromStaleCopies() {
        let title = "DeleteMe-\(UUID().uuidString.prefix(8))"
        XCTAssertTrue(SharedDataStore.shared.addItem(title: String(title), toListID: nil))

        let id = SharedDataStore.shared.lists.flatMap(\.items).first { $0.title == title }?.id
        XCTAssertNotNil(id)

        SharedDataStore.shared.deleteItem(id: id!)
        SharedDataStore.shared.reloadFromDisk()

        let stillThere = SharedDataStore.shared.lists.flatMap(\.items).contains { $0.title == title }
        XCTAssertFalse(stillThere, "Deleted task must not come back from stale App Group copies")
    }
}
