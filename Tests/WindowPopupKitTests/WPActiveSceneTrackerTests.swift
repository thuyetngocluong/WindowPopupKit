import XCTest
@testable import WindowPopupKit

@MainActor
final class WPActiveSceneTrackerTests: XCTestCase {

    private func makeWindow() -> UIWindow {
        UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
    }

    private func watch(_ window: UIWindow, with tracker: WPActiveSceneTracker) -> [UIGestureRecognizer] {
        let before = window.gestureRecognizers ?? []
        tracker.watch(window)
        return (window.gestureRecognizers ?? []).filter { added in !before.contains { $0 === added } }
    }

    func testWatchingAWindowAgainAddsNothing() {
        let window = makeWindow()
        let tracker = WPActiveSceneTracker()

        XCTAssertEqual(watch(window, with: tracker).count, 1)
        XCTAssertEqual(watch(window, with: tracker).count, 0)
    }

    func testTheTouchObserverLeavesTouchesAlone() throws {
        let window = makeWindow()

        let observer = try XCTUnwrap(watch(window, with: WPActiveSceneTracker()).first)

        XCTAssertFalse(observer.cancelsTouchesInView)
        XCTAssertFalse(observer.delaysTouchesBegan)
        XCTAssertFalse(observer.delaysTouchesEnded)

        let tap = UITapGestureRecognizer()
        XCTAssertFalse(observer.canPrevent(tap))
        XCTAssertFalse(observer.canBePrevented(by: tap))
        XCTAssertEqual(observer.delegate?.gestureRecognizer?(observer, shouldRecognizeSimultaneouslyWith: tap), true)
    }
}
