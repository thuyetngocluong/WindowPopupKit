import UIKit
import UIKit.UIGestureRecognizerSubclass

@MainActor
final class WPActiveSceneTracker {

    static let shared = WPActiveSceneTracker()

    private(set) weak var lastInteractedScene: UIWindowScene?

    private var observers: [NSObjectProtocol] = []
    private let watchedWindows = NSHashTable<UIWindow>.weakObjects()

    func start() {
        if observers.isEmpty {
            let center = NotificationCenter.default
            for name in [UIWindow.didBecomeVisibleNotification, UIScene.didActivateNotification] {
                observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.watchWindows() }
                })
            }
        }
        watchWindows()
    }

    private func watchWindows() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach(watch)
        }
    }

    func watch(_ window: UIWindow) {
        guard !watchedWindows.contains(window) else { return }
        watchedWindows.add(window)
        watchTouches(in: window)
        watchFocus(of: window)
    }

    private func watchTouches(in window: UIWindow) {
        let observer = WPInteractionObserver()
        observer.onInteraction = { [weak self] window in
            guard let scene = window?.windowScene else { return }
            self?.lastInteractedScene = scene
        }
        window.addGestureRecognizer(observer)
    }

    private func watchFocus(of window: UIWindow) {
        guard #available(iOS 17.0, *) else { return }
        window.registerForTraitChanges([UITraitActiveAppearance.self]) { [weak self] (window: UIWindow, _: UITraitCollection) in
            self?.noteFocus(of: window)
        }
        // A window that already has focus reports no change.
        noteFocus(of: window)
    }

    private func noteFocus(of window: UIWindow) {
        guard window.traitCollection.activeAppearance == .active,
              let scene = window.windowScene else { return }
        lastInteractedScene = scene
    }
}

private final class WPInteractionObserver: UIGestureRecognizer, UIGestureRecognizerDelegate {

    var onInteraction: ((UIWindow?) -> Void)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onInteraction?(view as? UIWindow ?? view?.window)
        state = .failed
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { false }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { false }
}
