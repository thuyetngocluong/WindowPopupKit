import UIKit

class WPPassthroughWindow: UIWindow {

    deinit {
        WPLog.popup.debug("deinit WPPassthroughWindow")
    }

    var dismissAction: WPPopupDismissAction?
    var isKeyWindowEnabled: Bool = false
    weak var previousKeyWindow: UIWindow?

    var overrideLevel: UIWindow.Level?

    override var canBecomeKey: Bool { isKeyWindowEnabled }

    var wpRootController: WPPopupRootViewController? {
        rootViewController as? WPPopupRootViewController
    }
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let view = super.hitTest(point, with: event) else { return nil }
        if view === self || view === rootViewController?.view { return nil }
        return view
    }
}

extension UIView {
    @MainActor
    public var wpPopupDismiss: WPPopupDismissAction? {
        (window as? WPPassthroughWindow)?.dismissAction
    }
}

extension UIViewController {
    @MainActor
    public var wpPopupDismiss: WPPopupDismissAction? {
        (view.window as? WPPassthroughWindow)?.dismissAction
    }
}
