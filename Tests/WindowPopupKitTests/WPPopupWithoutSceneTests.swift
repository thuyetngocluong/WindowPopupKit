import SwiftUI
import UIKit
import XCTest
@testable import WindowPopupKit

@MainActor
final class WPPopupWithoutSceneTests: XCTestCase {

    func testTheReturnedActionSaysNothingWasShown() throws {
        try XCTSkipUnless(UIApplication.shared.connectedScenes.isEmpty, "this host has a scene")

        XCTAssertFalse(WPPopup.shared.showPopup(swiftUIView: Text("Hello")).canDismiss)
        XCTAssertFalse(WPPopup.shared.showPopup(view: UIView()).canDismiss)
    }

    func testAwaitingAPopupReturnsInsteadOfHanging() async throws {
        try XCTSkipUnless(UIApplication.shared.connectedScenes.isEmpty, "this host has a scene")

        let result = await WPPopup.shared.popup { Text("Hello") }

        XCTAssertNil(result)
    }
}
