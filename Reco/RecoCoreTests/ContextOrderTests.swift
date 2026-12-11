import XCTest

@testable import RecoCore

final class ContextOrderTests: XCTestCase {
    func testNearestSiblingsComeFirstWithEarlierOnesWinningTies() {
        XCTAssertEqual(ContextOrder.nearestFirst(count: 5, from: 2), [1, 3, 0, 4])
    }

    func testAFieldAtTheEndReadsBackward() {
        // A chat input below its messages: the newest message comes first.
        XCTAssertEqual(ContextOrder.nearestFirst(count: 4, from: 3), [2, 1, 0])
    }

    func testAFieldAtTheStartReadsForward() {
        XCTAssertEqual(ContextOrder.nearestFirst(count: 3, from: 0), [1, 2])
    }

    func testAnOnlyChildHasNoSiblings() {
        XCTAssertEqual(ContextOrder.nearestFirst(count: 1, from: 0), [])
    }

    func testAMissingChildReadsEveryChildInOrder() {
        XCTAssertEqual(ContextOrder.nearestFirst(count: 3, from: nil), [0, 1, 2])
        XCTAssertEqual(ContextOrder.nearestFirst(count: 3, from: 7), [0, 1, 2])
        XCTAssertEqual(ContextOrder.nearestFirst(count: 0, from: nil), [])
    }
}
