import XCTest

@testable import RecoCore

final class EditRecoveryTests: XCTestCase {
    func testEditedSpanBetweenAnchors() {
        let region = "Notes: I opened Reco today. Next item"
        XCTAssertEqual(
            EditRecovery.editedSpan(
                in: region, beforeAnchor: "Notes:", afterAnchor: " Next",
                regionStartsField: false, regionEndsField: false, maxLength: 200),
            " I opened Reco today.")
        XCTAssertNil(
            EditRecovery.editedSpan(
                in: region, beforeAnchor: "", afterAnchor: " Next",
                regionStartsField: false, regionEndsField: false, maxLength: 200))
        XCTAssertEqual(
            EditRecovery.editedSpan(
                in: "Hello there", beforeAnchor: "", afterAnchor: "",
                regionStartsField: true, regionEndsField: true, maxLength: 200),
            "Hello there")
        XCTAssertNil(
            EditRecovery.editedSpan(
                in: region, beforeAnchor: "missing", afterAnchor: "",
                regionStartsField: false, regionEndsField: true, maxLength: 200))
        XCTAssertNil(
            EditRecovery.editedSpan(
                in: region, beforeAnchor: "Notes:", afterAnchor: " Next",
                regionStartsField: false, regionEndsField: false, maxLength: 5))
    }
}
