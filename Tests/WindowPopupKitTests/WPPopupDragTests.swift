import XCTest
@testable import WindowPopupKit

/// Drag-to-dismiss on a sheet whose content has a fixed header above a scroll
/// view, driven through the popup's own pan handler with a scripted recognizer.
@MainActor
final class WPPopupDragTests: XCTestCase {

    private var windows: [UIWindow] = []

    override func tearDown() async throws {
        await MainActor.run { windows.removeAll() }
        try await super.tearDown()
    }

    /// A pan recognizer that reports what the test tells it to, the way the
    /// real one would: its location is where the finger is now, and its
    /// translation counts from the touch-down or from the last reset.
    private final class ScriptedPan: UIPanGestureRecognizer {
        var scriptedState: UIGestureRecognizer.State = .possible
        /// Where the finger went down, in the popup's coordinate space.
        private(set) var touchDown: CGPoint = .zero
        /// How far down the finger has moved since.
        var travelled: CGFloat = 0
        private var translationOrigin: CGFloat = 0
        weak var popup: UIView?

        func putFingerDown(at point: CGPoint) {
            touchDown = point
            travelled = 0
            translationOrigin = 0
        }

        override var state: UIGestureRecognizer.State {
            get { scriptedState }
            set { scriptedState = newValue }
        }

        override func translation(in view: UIView?) -> CGPoint {
            CGPoint(x: 0, y: travelled - translationOrigin)
        }

        override func setTranslation(_ translation: CGPoint, in view: UIView?) {
            translationOrigin = travelled - translation.y
        }

        override func location(in view: UIView?) -> CGPoint {
            let now = CGPoint(x: touchDown.x, y: touchDown.y + travelled)
            guard let popup, let view else { return now }
            return popup.convert(now, to: view)
        }
    }

    /// How far a finger moves before UIKit recognizes a pan.
    private static let recognitionDistance: CGFloat = 10

    private struct Sheet {
        var popup: WPPopupContentView
        var list: UIScrollView
        var pan: ScriptedPan

        static let headerHeight: CGFloat = 60
        /// A point on the fixed header, and one on the list below it.
        static let onHeader = CGPoint(x: 100, y: 20)
        static let onList = CGPoint(x: 100, y: 200)
    }

    /// A 400 pt bottom sheet: a 60 pt header above a scroll view with far more
    /// content than fits.
    private func presentSheet(
        scrolledTo offset: CGFloat,
        scroll: WPPopupConfiguration.Scroll = .enabled,
        floating: Bool = false,
        position: WPPopupConfiguration.Position = .bottom,
        onDismiss: @escaping () -> Void = {}
    ) -> Sheet {
        var configuration = WPPopupConfiguration.defaultSheet
        configuration.positionConstraints.height = .constant(400)
        configuration.scroll = scroll
        configuration.position = position
        if floating { configuration.positionConstraints.verticalOffset = 20 }
        configuration.lifecycleEvents.willDisappear = onDismiss

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = WPPopupRootViewController()
        window.rootViewController = root
        window.isHidden = false
        windows.append(window)

        let content = UIView()
        let header = UIView()
        let list = UIScrollView()
        for view in [header, list] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: Sheet.headerHeight),
            list.topAnchor.constraint(equalTo: header.bottomAnchor),
            list.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])

        let popup = WPPopupContentView(content: WPPopupContent(view: content), configuration: configuration)
        root.view.addSubview(popup)
        window.layoutIfNeeded()

        list.contentSize = CGSize(width: 400, height: 3000)
        list.contentOffset.y = offset

        let pan = ScriptedPan()
        pan.popup = popup
        return Sheet(popup: popup, list: list, pan: pan)
    }

    /// Delivers one recognizer callback with the finger `travelled` points
    /// below where it went down.
    private func send(_ sheet: Sheet, _ state: UIGestureRecognizer.State, travelled: CGFloat) {
        sheet.pan.scriptedState = state
        sheet.pan.travelled = travelled
        sheet.popup.perform(NSSelectorFromString("handlePan:"), with: sheet.pan)
    }

    /// Puts a finger down at `start`; the pan is recognized a few points later.
    private func beginDrag(_ sheet: Sheet, at start: CGPoint) {
        sheet.pan.putFingerDown(at: start)
        send(sheet, .began, travelled: Self.recognitionDistance)
    }

    /// Puts a finger down at `start` and, once the pan is recognized, moves it
    /// `distance` points further down, or up when negative.
    private func drag(_ sheet: Sheet, from start: CGPoint, by distance: CGFloat) {
        let recognized = distance < 0 ? -Self.recognitionDistance : Self.recognitionDistance
        sheet.pan.putFingerDown(at: start)
        send(sheet, .began, travelled: recognized)
        send(sheet, .changed, travelled: recognized)
        send(sheet, .changed, travelled: recognized + distance)
    }

    /// The popup's edges in the window, with its transform applied.
    private func edges(_ sheet: Sheet) -> (top: CGFloat, bottom: CGFloat) {
        (sheet.popup.frame.minY, sheet.popup.frame.maxY)
    }

    // MARK: - Where the drag starts

    func testHeaderDragMovesTheSheetWhileTheListIsScrolled() {
        let sheet = presentSheet(scrolledTo: 150)
        XCTAssertGreaterThan(sheet.list.bounds.height, 300, "the sheet was not laid out")

        drag(sheet, from: Sheet.onHeader, by: 120)

        XCTAssertEqual(sheet.popup.transform.ty, 120, accuracy: 0.5, "a drag on the header must move the sheet wherever the list is")
        XCTAssertEqual(sheet.list.contentOffset.y, 150, accuracy: 0.5, "the list must stay where the user left it")
    }

    func testListDragScrollsTheListBeforeItMovesTheSheet() {
        let sheet = presentSheet(scrolledTo: 150)

        drag(sheet, from: Sheet.onList, by: 120)

        XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5, "the list has not reached its top yet")
    }

    func testListDragMovesTheSheetOnceTheListIsAtItsTop() {
        let sheet = presentSheet(scrolledTo: 0)

        beginDrag(sheet, at: Sheet.onList)
        // The list's own pan follows the same finger and pulls its content past
        // the top; the sheet takes the drag over and puts the list back.
        sheet.list.contentOffset.y = -30
        send(sheet, .changed, travelled: 120)

        XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5, "the sheet starts from rest, whatever the finger travelled before")
        XCTAssertEqual(sheet.list.contentOffset.y, 0, accuracy: 0.5, "the list must not move while the sheet is being dragged")

        sheet.list.contentOffset.y = -18
        send(sheet, .changed, travelled: 160)

        XCTAssertEqual(sheet.popup.transform.ty, 40, accuracy: 0.5)
        XCTAssertEqual(sheet.list.contentOffset.y, 0, accuracy: 0.5, "the list must stay put for the rest of the drag")
    }

    func testDragThatStartsOnTheHeaderAndIsRecognizedOverTheListIsAHeaderDrag() {
        // The finger lands on the last few points of the header; by the time the
        // pan is recognized it has crossed onto the list.
        let sheet = presentSheet(scrolledTo: 150)
        let bottomOfHeader = CGPoint(x: 100, y: Sheet.headerHeight - 4)
        XCTAssertGreaterThan(bottomOfHeader.y + Self.recognitionDistance, Sheet.headerHeight)

        drag(sheet, from: bottomOfHeader, by: 120)

        XCTAssertEqual(sheet.popup.transform.ty, 120, accuracy: 0.5)
        XCTAssertEqual(sheet.list.contentOffset.y, 150, accuracy: 0.5)
    }

    func testDragThatStartsOnTheListAndIsRecognizedOverTheHeaderIsAListDrag() {
        // The mirror image: down on the first points of the list, moving up.
        let sheet = presentSheet(scrolledTo: 150)
        sheet.pan.putFingerDown(at: CGPoint(x: 100, y: Sheet.headerHeight + 4))
        send(sheet, .began, travelled: -Self.recognitionDistance)
        send(sheet, .changed, travelled: 120)

        XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5, "the list has not reached its top yet")
    }

    func testSheetDoesNotJumpWhenItTakesTheDragOverFromAScrolledList() {
        let sheet = presentSheet(scrolledTo: 300)

        beginDrag(sheet, at: Sheet.onList)
        for travelled in stride(from: 50, through: 300, by: 50) as StrideThrough<CGFloat> {
            sheet.list.contentOffset.y = 300 - travelled + 1
            send(sheet, .changed, travelled: travelled)
            XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5, "the list has not reached its top yet")
        }

        sheet.list.contentOffset.y = -4
        send(sheet, .changed, travelled: 305)
        XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5, "the 300 points that scrolled the list must not move the sheet")

        send(sheet, .changed, travelled: 315)
        XCTAssertEqual(sheet.popup.transform.ty, 10, accuracy: 0.5)
    }

    // MARK: - Away from the dismiss direction

    func testUpwardDragOnTheHeaderKeepsTheBottomEdgeOnTheWindow() {
        let sheet = presentSheet(scrolledTo: 0)
        let atRest = edges(sheet)
        XCTAssertEqual(atRest.bottom, 800, accuracy: 0.5)

        drag(sheet, from: Sheet.onHeader, by: -150)

        XCTAssertEqual(edges(sheet).bottom, 800, accuracy: 0.5, "nothing behind the sheet may show under it")
        XCTAssertLessThan(edges(sheet).top, atRest.top - 20, "the sheet still gives way to the drag")
        XCTAssertGreaterThan(edges(sheet).top, atRest.top - 150, "but less than the finger moves")
    }

    func testUpwardDragOnAFloatingPopupMovesItWithoutStretching() {
        let sheet = presentSheet(scrolledTo: 0, floating: true)
        let atRest = edges(sheet)
        XCTAssertLessThan(atRest.bottom, 799)

        drag(sheet, from: Sheet.onHeader, by: -150)

        XCTAssertEqual(sheet.popup.frame.height, 400, accuracy: 0.5)
        XCTAssertLessThan(edges(sheet).bottom, atRest.bottom - 20)
    }

    func testUpwardDragOnAListAtItsTopScrollsTheListOnly() {
        let sheet = presentSheet(scrolledTo: 0)

        beginDrag(sheet, at: Sheet.onList)
        for travelled in [-10, -40, -80] as [CGFloat] {
            send(sheet, .changed, travelled: travelled)
            XCTAssertEqual(sheet.popup.transform, .identity)
        }

        sheet.list.contentOffset.y = 70
        send(sheet, .changed, travelled: -90)
        XCTAssertEqual(sheet.list.contentOffset.y, 70, accuracy: 0.5, "the sheet must leave the list alone")
        XCTAssertEqual(sheet.popup.transform, .identity)
    }

    func testHeaderDragThatTurnsAroundCrossesTheRestingPlaceSmoothly() {
        let sheet = presentSheet(scrolledTo: 0)

        drag(sheet, from: Sheet.onHeader, by: 30)
        XCTAssertEqual(sheet.popup.transform.ty, 30, accuracy: 0.5)

        send(sheet, .changed, travelled: Self.recognitionDistance - 2)
        XCTAssertEqual(edges(sheet).bottom, 800, accuracy: 0.5)
        XCTAssertEqual(edges(sheet).top, 400, accuracy: 3)
    }

    func testHeaderDragThatTurnsAroundAtTheRestingPlaceStillStretchesTheSheet() {
        // The callback on which the sheet takes a drag over leaves it at rest,
        // and a slow drag back can land exactly there.
        for before in [[], [40, 0]] as [[CGFloat]] {
            let sheet = presentSheet(scrolledTo: 0)

            drag(sheet, from: Sheet.onHeader, by: 0)
            for distance in before { send(sheet, .changed, travelled: Self.recognitionDistance + distance) }
            for distance in [-3, -40, -150] as [CGFloat] {
                send(sheet, .changed, travelled: Self.recognitionDistance + distance)
            }
            XCTAssertLessThan(edges(sheet).top, 380, "the sheet is stuck at rest")
            XCTAssertEqual(edges(sheet).bottom, 800, accuracy: 0.5)

            send(sheet, .changed, travelled: Self.recognitionDistance)
            XCTAssertEqual(edges(sheet).top, 400, accuracy: 0.5, "the finger is back where the drag began")
        }
    }

    func testListDragThatTurnsAroundGoesBackToTheList() {
        let sheet = presentSheet(scrolledTo: 0)

        beginDrag(sheet, at: Sheet.onList)
        send(sheet, .changed, travelled: 20)
        send(sheet, .changed, travelled: 60)
        XCTAssertEqual(sheet.popup.transform.ty, 40, accuracy: 0.5)

        send(sheet, .changed, travelled: 0)
        send(sheet, .changed, travelled: -10)
        sheet.list.contentOffset.y = 30
        send(sheet, .changed, travelled: -40)

        XCTAssertEqual(sheet.popup.transform, .identity)
        XCTAssertEqual(sheet.list.contentOffset.y, 30, accuracy: 0.5)
    }

    func testDimmingIsFullOnceTheDragHasTurnedAround() throws {
        let sheet = presentSheet(scrolledTo: 0)
        let root = try XCTUnwrap(windows.last?.rootViewController as? WPPopupRootViewController)

        drag(sheet, from: Sheet.onHeader, by: 100)
        XCTAssertLessThan(root.backgroundView.alpha, 0.9)

        send(sheet, .changed, travelled: 0)
        XCTAssertEqual(root.backgroundView.alpha, 1, accuracy: 0.01)
    }

    // MARK: - Other positions

    func testACenteredPopupDoesNotJumpOrCloseWhenItsListReachesTheTop() {
        var dismissed = false
        let sheet = presentSheet(scrolledTo: 300, position: .center) { dismissed = true }

        beginDrag(sheet, at: Sheet.onList)
        sheet.list.contentOffset.y = 100
        send(sheet, .changed, travelled: 200)
        sheet.list.contentOffset.y = -4
        send(sheet, .changed, travelled: 305)
        XCTAssertEqual(sheet.popup.transform.ty, 0, accuracy: 0.5)

        send(sheet, .changed, travelled: 325)
        XCTAssertGreaterThan(sheet.popup.transform.ty, 5, "the popup follows from there")
        XCTAssertLessThan(sheet.popup.transform.ty, 20)
        send(sheet, .ended, travelled: 325)

        XCTAssertFalse(dismissed)
    }

    func testATopPopupPulledDownMovesWithoutStretching() {
        let sheet = presentSheet(scrolledTo: 0, position: .top)
        let atRest = edges(sheet)

        drag(sheet, from: Sheet.onHeader, by: 100)

        XCTAssertGreaterThan(edges(sheet).top, atRest.top + 20)
        XCTAssertEqual(sheet.popup.frame.height, 400, accuracy: 0.5)
    }

    // MARK: - Letting go

    func testHeaderDragPastTheThresholdDismissesAScrolledSheet() {
        var dismissed = false
        let sheet = presentSheet(scrolledTo: 150) { dismissed = true }

        drag(sheet, from: Sheet.onHeader, by: 120)
        send(sheet, .changed, travelled: 290)   // 280 since the sheet took the drag: past half of 400
        send(sheet, .ended, travelled: 290)

        XCTAssertTrue(dismissed)
    }

    func testHeaderDragShortOfTheThresholdLeavesTheSheetUp() {
        var dismissed = false
        let sheet = presentSheet(scrolledTo: 150) { dismissed = true }

        drag(sheet, from: Sheet.onHeader, by: 120)
        send(sheet, .changed, travelled: 140)   // 130 since the sheet took the drag: short of half
        XCTAssertEqual(sheet.popup.transform.ty, 130, accuracy: 0.5)
        send(sheet, .ended, travelled: 140)

        XCTAssertFalse(dismissed)
    }

    func testScrollOnlyNeverDismissesFromTheHeader() {
        var dismissed = false
        let sheet = presentSheet(scrolledTo: 150, scroll: .scrollOnly) { dismissed = true }

        drag(sheet, from: Sheet.onHeader, by: 120)
        send(sheet, .changed, travelled: 500)
        send(sheet, .ended, travelled: 500)

        XCTAssertFalse(dismissed)
    }
}
