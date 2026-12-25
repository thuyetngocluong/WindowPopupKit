import SwiftUI
import UIKit
import XCTest
@testable import WindowPopupKit

/// Popups shown while the app has no window scene. The host these tests run in
/// has none, which is also what an app sees before its first scene connects.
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
