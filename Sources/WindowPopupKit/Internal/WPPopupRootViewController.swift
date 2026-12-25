import UIKit

class WPPopupRootViewController: UIViewController {

    deinit {
        WPLog.popup.debug("deinit WPPopupRootViewController")
    }

    let backgroundView: WPPopupBackgroundView = {
        let view = WPPopupBackgroundView()
        view.alpha = 0
        return view
    }()

    override func viewDidLoad() {
        super.viewDidLoad()

        view.addSubview(backgroundView)
        backgroundView.wpPinEdges(to: view)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        adoptCornerAdaptedSafeArea()
    }

    private var appliedCornerInsets: (top: CGFloat, bottom: CGFloat) = (0, 0)

    /// The plain safe area leaves out iPad window controls and rounded corners. Read them on every
    /// layout pass, never cache: they come and go as the window resizes or folds.
    private func adoptCornerAdaptedSafeArea() {
        var wanted: (top: CGFloat, bottom: CGFloat) = (0, 0)
        // The corner-adapted API needs the iOS 26 SDK; `#available` alone fails on older toolchains.
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let window = view.window {
            let adapted = window.edgeInsets(for: .safeArea(cornerAdaptation: .vertical))
            let plain = window.safeAreaInsets
            wanted = (max(0, adapted.top - plain.top), max(0, adapted.bottom - plain.bottom))
        }
        #endif
        guard abs(wanted.top - appliedCornerInsets.top) > 0.5
            || abs(wanted.bottom - appliedCornerInsets.bottom) > 0.5 else { return }
        additionalSafeAreaInsets.top += wanted.top - appliedCornerInsets.top
        additionalSafeAreaInsets.bottom += wanted.bottom - appliedCornerInsets.bottom
        appliedCornerInsets = wanted
    }
}
