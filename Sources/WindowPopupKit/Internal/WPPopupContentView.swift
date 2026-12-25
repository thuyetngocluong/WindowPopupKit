import UIKit

private class GradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    var gradientLayer: CAGradientLayer { layer as! CAGradientLayer }
}

class WPPopupContentView: UIView {
    
    deinit {
        WPLog.popup.debug("deinit WPPopupContentView")
    }

    let content: WPPopupContent
    let configuration: WPPopupConfiguration

    weak var backgroundView: WPPopupBackgroundView?
    let dismissGate = WPAsyncGuarantee<Void>()

    private var isDismissed: Bool = false
    private var autoDismissTask: Task<Void, any Error>?
    private weak var trackedScrollView: UIScrollView?
    private var isDraggingSheet: Bool = false
    private var panStartedInsideScroll: Bool = false
    private lazy var panGesture: UIPanGestureRecognizer = {
        let gesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        gesture.delegate = self
        return gesture
    }()

    init(content: WPPopupContent, configuration: WPPopupConfiguration) {
        self.content = content
        self.configuration = configuration
        super.init(frame: .zero)
        self.alpha = 0
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if configuration.contentInteraction == .forward {
            return nil
        }
        return super.hitTest(point, with: event)
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if let parentController = self.superview?.next as? WPPopupRootViewController {
            setup(parentController: parentController)
        }
    }
    
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil && !isDismissed {
            dismiss()
        }
    }

    // MARK: - Public

    func dismissImmediately() {
        dismiss()
    }

    // MARK: - Setup

    private func setup(parentController: WPPopupRootViewController) {
        backgroundView = parentController.backgroundView
        backgroundView?.interaction = configuration.screenInteraction

        addSubview(content.view)
        content.view.wpPinEdges(to: self)
        if let contentController = content.controller {
            parentController.addChild(contentController)
            contentController.didMove(toParent: parentController)
        }

        if configuration.contentInteraction == .dismiss {
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleContentTap))
            addGestureRecognizer(tap)
        }

        setupConstraints()
        applyContentAppearance()
        configureBackgroundView()
        layoutIfNeeded()

        if configuration.scroll.isEnabled {
            addGestureRecognizer(panGesture)
            trackedScrollView = findScrollView(in: content.view)
        }

        triggerHaptic()
        configuration.lifecycleEvents.willAppear?()

        Task {
            await animateIn()
            configuration.lifecycleEvents.didAppear?()
            startAutoDismissIfNeeded()
        }
    }

    // MARK: - Layout

    /// Below the default compression resistance (750), above the centering.
    private static let horizontalEdgeGuardPriority = UILayoutPriority(745)
    private static let horizontalCenterPriority = UILayoutPriority(740)
    private static let topPinPriority = UILayoutPriority(999)
    /// A size rule that has a cap beside it (`maxWidth` / `maxHeight`): just
    /// below required, so the cap wins without a conflict, and far above
    /// everything the content asks for.
    private static let cappedSizePriority = UILayoutPriority(990)
    /// Where a capped `.fill` width goes with the room the cap leaves. Below the
    /// rule above, so it decides nothing until the cap bites.
    private static let cappedFillCenterPriority = UILayoutPriority(980)

    private func setupConstraints() {
        let constraints = configuration.positionConstraints
        
        guard let superview else { return }
        translatesAutoresizingMaskIntoConstraints = false

        let isCustomPosition: Bool = {
            if case .custom = configuration.position { return true }
            return false
        }()

        var active: [NSLayoutConstraint] = []

        // A popup sized by its content, a constant or a ratio is centered in the
        // safe area, not the window: the two differ whenever one side carries an
        // inset the other does not (e.g. a vertical system bar along one edge).
        // The size itself is still measured against the window, so a wide popup
        // centered on an off-center safe area could hang past a window edge; the
        // edge guards outrank the centering to keep it inside. Both stay below
        // the content's compression resistance, so a popup wider than the window
        // overflows evenly, as it always has.
        let centerInSafeArea: () -> [NSLayoutConstraint] = { [unowned self] in
            let center = centerXAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.centerXAnchor)
            center.priority = Self.horizontalCenterPriority
            let leadingGuard = leadingAnchor.constraint(greaterThanOrEqualTo: superview.leadingAnchor)
            let trailingGuard = trailingAnchor.constraint(lessThanOrEqualTo: superview.trailingAnchor)
            leadingGuard.priority = Self.horizontalEdgeGuardPriority
            trailingGuard.priority = Self.horizontalEdgeGuardPriority
            return [center, leadingGuard, trailingGuard]
        }

        // A cap always wins over the size it sits beside: "fill the window, but
        // no wider than 640" means 640 in a wide window. Both would otherwise be
        // required constraints, and Auto Layout would break one of them at
        // random. The rule steps down only when there is a cap, so an uncapped
        // popup is laid out exactly as before.
        let widthIsCapped: Bool = {
            if case .intrinsic = constraints.maxWidth { return false }
            return true
        }()
        let heightIsCapped: Bool = {
            if case .intrinsic = constraints.maxHeight { return false }
            return true
        }()
        let yielding: (NSLayoutConstraint, Bool) -> NSLayoutConstraint = { constraint, isCapped in
            if isCapped { constraint.priority = Self.cappedSizePriority }
            return constraint
        }

        // Width
        switch constraints.width {
        case .intrinsic:
            if !isCustomPosition { active.append(contentsOf: centerInSafeArea()) }
        case .constant(let value):
            active.append(yielding(widthAnchor.constraint(equalToConstant: value), widthIsCapped))
            if !isCustomPosition { active.append(contentsOf: centerInSafeArea()) }
        case .ratio(let ratio):
            active.append(yielding(widthAnchor.constraint(equalTo: superview.widthAnchor, multiplier: ratio), widthIsCapped))
            if !isCustomPosition { active.append(contentsOf: centerInSafeArea()) }
        case .fill(let padding):
            if !isCustomPosition {
                active.append(yielding(leadingAnchor.constraint(equalTo: superview.leadingAnchor, constant: padding), widthIsCapped))
                active.append(yielding(trailingAnchor.constraint(equalTo: superview.trailingAnchor, constant: -padding), widthIsCapped))
                if widthIsCapped {
                    // Once the cap bites, the two pins can no longer both hold.
                    // They are equally strong, so every spot between them costs
                    // the same and this weaker constraint picks one: the middle
                    // of the safe area, like any other popup narrower than its
                    // window. The padding stays a hard limit on both sides.
                    let center = centerXAnchor.constraint(equalTo: superview.safeAreaLayoutGuide.centerXAnchor)
                    center.priority = Self.cappedFillCenterPriority
                    active.append(center)
                    active.append(leadingAnchor.constraint(greaterThanOrEqualTo: superview.leadingAnchor, constant: padding))
                    active.append(trailingAnchor.constraint(lessThanOrEqualTo: superview.trailingAnchor, constant: -padding))
                }
            } else {
                active.append(yielding(widthAnchor.constraint(equalTo: superview.widthAnchor, constant: -2 * padding), widthIsCapped))
            }
        }

        // Max width
        switch constraints.maxWidth {
        case .intrinsic:
            break
        case .constant(let value):
            active.append(widthAnchor.constraint(lessThanOrEqualToConstant: value))
        case .ratio(let ratio):
            active.append(widthAnchor.constraint(lessThanOrEqualTo: superview.widthAnchor, multiplier: ratio))
        case .fill(let padding):
            active.append(widthAnchor.constraint(lessThanOrEqualTo: superview.widthAnchor, constant: -2 * padding))
        }

        // Height
        switch constraints.height {
        case .intrinsic:
            break
        case .constant(let value):
            active.append(yielding(heightAnchor.constraint(equalToConstant: value), heightIsCapped))
        case .ratio(let ratio):
            active.append(yielding(heightAnchor.constraint(equalTo: superview.heightAnchor, multiplier: ratio), heightIsCapped))
        case .fill(let padding):
            if !isCustomPosition {
                let top = topAnchor.constraint(equalTo: superview.topAnchor, constant: padding)
                let bottom = bottomAnchor.constraint(equalTo: superview.bottomAnchor, constant: -padding)
                if heightIsCapped {
                    // The edge the popup is anchored to keeps its pin and the
                    // other one gives way; a centered popup lets go of both and
                    // is held by its centering constraint below.
                    switch configuration.position {
                    case .top:
                        bottom.priority = Self.cappedSizePriority
                    case .bottom:
                        top.priority = Self.cappedSizePriority
                    case .center, .custom:
                        top.priority = Self.cappedSizePriority
                        bottom.priority = Self.cappedSizePriority
                    }
                }
                active.append(top)
                active.append(bottom)
            } else {
                active.append(yielding(heightAnchor.constraint(equalTo: superview.heightAnchor, constant: -2 * padding), heightIsCapped))
            }
        }

        // Max height
        switch constraints.maxHeight {
        case .intrinsic:
            break
        case .constant(let value):
            active.append(heightAnchor.constraint(lessThanOrEqualToConstant: value))
        case .ratio(let ratio):
            active.append(heightAnchor.constraint(lessThanOrEqualTo: superview.heightAnchor, multiplier: ratio))
        case .fill(let padding):
            active.append(heightAnchor.constraint(lessThanOrEqualTo: superview.heightAnchor, constant: -2 * padding))
        }

        // Position
        let offset = constraints.verticalOffset
        // A `.fill` height has already pinned both edges to the window, so a
        // second pin on one of them could only repeat it or contradict it.
        let heightFillsWindow: Bool = {
            if case .fill = constraints.height { return true }
            return false
        }()
        // The anchor is a layout guide, not an inset read once: it follows the
        // safe area through every resize, rotation and fold. A full-screen popup
        // covers the window by definition, whatever the flags say.
        let safeAreaGuide = superview.safeAreaLayoutGuide
        let anchorsTopToWindow = constraints.safeArea.overridesTop || constraints.isFullScreen
        let anchorsBottomToWindow = constraints.safeArea.overridesBottom || constraints.isFullScreen
        switch configuration.position {
        case .top:
            if !heightFillsWindow {
                let top = anchorsTopToWindow ? superview.topAnchor : safeAreaGuide.topAnchor
                active.append(topAnchor.constraint(equalTo: top, constant: offset))
            }
        case .center:
            active.append(centerYAnchor.constraint(equalTo: superview.centerYAnchor, constant: offset))
        case .bottom:
            if !heightFillsWindow {
                let bottom = anchorsBottomToWindow ? superview.bottomAnchor : safeAreaGuide.bottomAnchor
                active.append(bottomAnchor.constraint(equalTo: bottom, constant: -offset))
            }
            if let topInset = constraints.topInsetFromSafeArea, case .intrinsic = constraints.height {
                // Just below required, so a `maxHeight` cap wins without a conflict.
                let topPin = topAnchor.constraint(equalTo: safeAreaGuide.topAnchor, constant: topInset)
                topPin.priority = Self.topPinPriority
                active.append(topPin)
            }
        case .custom(let point):
            active.append(centerXAnchor.constraint(equalTo: superview.leadingAnchor, constant: point.x))
            active.append(centerYAnchor.constraint(equalTo: superview.topAnchor, constant: point.y))
        }

        NSLayoutConstraint.activate(active)
    }

    // MARK: - Appearance

    private func applyContentAppearance() {
        // Background
        switch configuration.contentBackground {
        case .clear:
            backgroundColor = .clear
        case .color(let color):
            backgroundColor = color
        case .visualEffect(let style):
            let blurView = UIVisualEffectView(effect: UIBlurEffect(style: style))
            insertSubview(blurView, at: 0)
            blurView.wpPinEdges(to: self)
        case .gradient(let colors, let start, let end):
            let gradientView = GradientView()
            gradientView.gradientLayer.colors = colors.map(\.cgColor)
            gradientView.gradientLayer.startPoint = start
            gradientView.gradientLayer.endPoint = end
            insertSubview(gradientView, at: 0)
            gradientView.wpPinEdges(to: self)
        case .image(let image):
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            insertSubview(imageView, at: 0)
            imageView.wpPinEdges(to: self)
        }

        // Round Corners
        let rc = configuration.roundCorners
        if rc.radius > 0 {
            layer.cornerRadius = rc.radius
            clipsToBounds = true
            if rc.corners != .allCorners {
                var maskedCorners: CACornerMask = []
                if rc.corners.contains(.topLeft) { maskedCorners.insert(.layerMinXMinYCorner) }
                if rc.corners.contains(.topRight) { maskedCorners.insert(.layerMaxXMinYCorner) }
                if rc.corners.contains(.bottomLeft) { maskedCorners.insert(.layerMinXMaxYCorner) }
                if rc.corners.contains(.bottomRight) { maskedCorners.insert(.layerMaxXMaxYCorner) }
                layer.maskedCorners = maskedCorners
            }
        }

        // Shadow
        if let shadow = configuration.shadow {
            layer.shadowColor = shadow.color.cgColor
            layer.shadowOpacity = shadow.opacity
            layer.shadowRadius = shadow.radius
            layer.shadowOffset = shadow.offset
            clipsToBounds = false
        }

        // Border
        if let border = configuration.border {
            layer.borderColor = border.color.cgColor
            layer.borderWidth = border.width
        }
    }

    private func configureBackgroundView() {
        backgroundView?.interaction = configuration.screenInteraction
        backgroundView?.onTap = { [weak self] in
            self?.dismiss()
        }

        guard let backgroundView else { return }

        switch configuration.screenBackground {
        case .clear:
            backgroundView.backgroundColor = .clear
        case .color(let color):
            backgroundView.backgroundColor = color
        case .visualEffect(let style):
            let blurView = UIVisualEffectView(effect: UIBlurEffect(style: style))
            backgroundView.addSubview(blurView)
            blurView.wpPinEdges(to: backgroundView)
        case .gradient(let colors, let start, let end):
            let gradientView = GradientView()
            gradientView.gradientLayer.colors = colors.map(\.cgColor)
            gradientView.gradientLayer.startPoint = start
            gradientView.gradientLayer.endPoint = end
            backgroundView.addSubview(gradientView)
            gradientView.wpPinEdges(to: backgroundView)
        case .image(let image):
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            backgroundView.addSubview(imageView)
            imageView.wpPinEdges(to: backgroundView)
        }
    }

    private func startAutoDismissIfNeeded() {
        guard let ns = configuration.displayDuration.nanoseconds else { return }
        autoDismissTask = Task {
            try await Task.sleep(nanoseconds: ns)
            self.dismiss()
        }
    }

    // MARK: - Haptic

    private func triggerHaptic() {
        switch configuration.hapticFeedback {
        case .none: break
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error:
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }

    // MARK: - Gesture

    @objc private func handleContentTap() {
        dismiss()
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !isDismissed else { return }
        let translation = gesture.translation(in: superview)

        switch gesture.state {
        case .began:
            if trackedScrollView == nil {
                trackedScrollView = findScrollView(in: content.view)
            }
            if let scroll = trackedScrollView {
                // A pan is recognized only after the finger has travelled a
                // little, so where it is now is not where it went down. Next to
                // the scroll view's edge those few points decide which side the
                // drag started on: a finger that lands on a grab handle and
                // moves down is already over the list by the time this runs.
                let now = gesture.location(in: scroll)
                let travelled = gesture.translation(in: scroll)
                let touchDown = CGPoint(x: now.x - travelled.x, y: now.y - travelled.y)
                panStartedInsideScroll = scroll.bounds.contains(touchDown)
            } else {
                panStartedInsideScroll = false
            }
            isDraggingSheet = false
        case .changed:
            handlePanChanged(gesture: gesture, translation: translation)
        case .ended, .cancelled:
            handlePanEnded(translation: translation)
        default:
            break
        }
    }

    // MARK: - Pan Phases

    /// Phase 1: Non-dismiss direction (e.g. drag up on bottom sheet) — sheet rubber-bands, unless the drag belongs to the inner scroll
    /// Phase 2: Dismiss direction (e.g. scroll down on bottom sheet) → evaluate sheet drag vs inner scroll
    private func handlePanChanged(gesture: UIPanGestureRecognizer, translation: CGPoint) {
        var translation = translation
        let isDismissDir = isDismissDirection(translation.y)

        // Phase 1: Non-dismiss direction
        if !isDismissDir {
            // Back at rest with the finger moving up: a drag that started on the
            // scroll view goes back to it. Any other drag stays with the sheet,
            // and its translation already counts from the resting place.
            if isDraggingSheet && panStartedInsideScroll && transform.ty == 0 && translation.y <= 0 {
                isDraggingSheet = false
                gesture.setTranslation(.zero, in: superview)
                translation = gesture.translation(in: superview)
            }
            // Sheet rubber-bands when:
            //   • the pan started outside the scroll view (e.g. on a header/handle), OR
            //   • inner scroll is at its top edge and the finger pulls down.
            // Otherwise the inner scroll absorbs the gesture normally: a finger
            // moving up on a list scrolls it, also when the list is at its top.
            let scrollAtTop = (trackedScrollView?.contentOffset.y ?? 0) <= 0
            let allowSheetOverdrag = !panStartedInsideScroll || (scrollAtTop && translation.y > 0)
            if !allowSheetOverdrag {
                if !isDraggingSheet { return }
            } else {
                if panStartedInsideScroll && !isDraggingSheet {
                    // Start from rest, not from what scrolled the list so far.
                    gesture.setTranslation(.zero, in: superview)
                    translation = gesture.translation(in: superview)
                }
                isDraggingSheet = true
                if scrollAtTop { trackedScrollView?.contentOffset.y = 0 }
                updateBackgroundAlpha(for: translation.y)
                transform = overdragTransform(for: translation.y)
                return
            }
        }

        // Phase 2: Dismiss direction → decide sheet drag vs inner scroll
        if !isDraggingSheet {
            guard shouldBeginSheetDrag(gesture: gesture) else { return }
            // The sheet starts from rest: what the finger travelled before this
            // moved the list, or was needed to recognize the pan.
            translation = gesture.translation(in: superview)
        }

        // Hold the list still while a drag that began on it moves the sheet.
        // One that began elsewhere never reaches the list, which stays where
        // the user left it.
        if panStartedInsideScroll { trackedScrollView?.contentOffset.y = 0 }

        let y = isDismissDir ? translation.y : 0
        transform = CGAffineTransform(translationX: 0, y: y)
        updateBackgroundAlpha(for: y)
    }

    /// Where the popup goes when it is dragged away from its dismiss direction.
    ///
    /// A popup that rests on the bottom of the window stretches, so its bottom
    /// edge stays there: moved as a whole, it would let the screen behind it
    /// show underneath. One that floats has no edge to keep and moves.
    private func overdragTransform(for translation: CGFloat) -> CGAffineTransform {
        let height = max(bounds.height, 1)
        let offset = rubberBandOffset(translation, dimension: height)
        guard offset < 0, restsOnWindowBottom else {
            return CGAffineTransform(translationX: 0, y: offset)
        }
        return Self.verticalStretch(by: -offset, height: height)
    }

    /// `center` and `bounds` do not change with the transform, so this holds in
    /// the middle of a drag too.
    private var restsOnWindowBottom: Bool {
        guard case .bottom = configuration.position, let superview else { return false }
        return center.y + bounds.height / 2 >= superview.bounds.maxY - 0.5
    }

    /// Makes a view `amount` points taller, upward, with its bottom edge fixed.
    private static func verticalStretch(by amount: CGFloat, height: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: 0, y: -amount / 2)
            .scaledBy(x: 1, y: (height + amount) / height)
    }

    private func rubberBandOffset(_ offset: CGFloat, dimension: CGFloat, coeff: CGFloat = 0.55) -> CGFloat {
        guard dimension > 0 else { return 0 }
        let resistance = (1 - 1 / (abs(offset) * coeff / dimension + 1)) * dimension
        return offset < 0 ? -resistance : resistance
    }

    private func shouldBeginSheetDrag(gesture: UIPanGestureRecognizer) -> Bool {
        // A drag that starts on the scroll view scrolls it first, and the sheet
        // takes over once the content is back at its top. A drag that starts
        // anywhere else — a header, a grab handle — always moves the sheet.
        if panStartedInsideScroll, let scrollView = trackedScrollView {
            guard scrollView.contentOffset.y <= 0 else { return false }
            scrollView.contentOffset.y = 0
        }
        isDraggingSheet = true
        gesture.setTranslation(.zero, in: superview)
        return true
    }

    private func handlePanEnded(translation: CGPoint) {
        defer { isDraggingSheet = false }
        guard isDraggingSheet else { return }

        if configuration.scroll.canDismiss && isDismissDistance(translation.y) {
            dismiss()
        } else {
            UIView.animate(
                withDuration: 0.4,
                delay: 0,
                usingSpringWithDamping: 0.8,
                initialSpringVelocity: 0.5,
                options: [],
                animations: {
                    self.transform = .identity
                    self.backgroundView?.alpha = 1
                }
            )
        }
    }

    // MARK: - Dismiss Direction Helpers

    private func isDismissDirection(_ y: CGFloat) -> Bool {
        switch configuration.position {
        case .bottom:
            return y > 0
        case .top:
            return y < 0
        case .center, .custom:
            return y < 0
        }
    }

    private func isDismissDistance(_ y: CGFloat) -> Bool {
        let threshold = bounds.height * configuration.scroll.dismissThreshold
        switch configuration.position {
        case .bottom:
            return y > threshold
        case .top:
            return y < -threshold
        case .center, .custom:
            return abs(y) > threshold
        }
    }

    private func updateBackgroundAlpha(for y: CGFloat) {
        let dismissY = isDismissDirection(y) ? abs(y) : 0
        let progress = min(dismissY / 200, 1.0)
        backgroundView?.alpha = 1 - progress * 0.5
    }

    // MARK: - ScrollView

    private func findScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }
        for subview in view.subviews {
            if let found = findScrollView(in: subview) {
                return found
            }
        }
        return nil
    }

    // MARK: - Animation

    private func animateIn() async {
        guard let superview else { return }

        let anim = configuration.entranceAnimation
        // The popup was set up before its window was shown. Settle the layout
        // now that it is, so the off-screen start below is measured from where
        // the popup will actually rest — final frame and safe area included.
        superview.layoutIfNeeded()
        applyEntranceState(in: superview, animation: anim)
        backgroundView?.alpha = 0

        let targetAlpha = anim.fade?.to ?? 1
        let targetScale = anim.scale?.to ?? 1
        let targetTransform = targetScale == 1
            ? CGAffineTransform.identity
            : Self.scaling(by: targetScale, about: anim.anchorPoint, in: bounds.size)
        await withCheckedContinuation { continuation in
            Self.performAnimation(anim) {
                self.transform = targetTransform
                self.alpha = targetAlpha
                self.backgroundView?.alpha = 1
            } completion: {
                continuation.resume()
            }
        }
    }

    private func applyEntranceState(in superview: UIView, animation: WPPopupConfiguration.Animation) {
        var tx: CGFloat = 0
        var ty: CGFloat = 0

        if let translate = animation.translate {
            let frameBounds = convert(bounds, to: superview)
            switch resolveAnchor(translate.anchor) {
            case .top:
                ty = -frameBounds.maxY - superview.safeAreaInsets.top
            case .bottom:
                ty = superview.bounds.height - frameBounds.minY
            case .left:
                tx = -frameBounds.maxX
            case .right:
                tx = superview.bounds.width - frameBounds.minX
            default:
                break
            }
        }

        let offscreen = CGAffineTransform(translationX: tx, y: ty)
        if let scale = animation.scale {
            transform = Self.scaling(by: scale.from, about: animation.anchorPoint, in: bounds.size)
                .concatenating(offscreen)
        } else {
            transform = offscreen
        }

        alpha = animation.fade != nil ? animation.fade!.from : 1
    }

    private func dismiss() {
        guard !isDismissed else { return }
        isDismissed = true
        autoDismissTask?.cancel()
        configuration.lifecycleEvents.willDisappear?()

        guard let superview else {
            removeContent()
            return
        }

        let anim = configuration.exitAnimation
        var targetTransform = exitTranslation(in: superview)
        if let scale = anim.scale {
            targetTransform = Self.scaling(by: scale.to, about: anim.anchorPoint, in: bounds.size)
                .concatenating(targetTransform)
        }
        let targetAlpha: CGFloat = anim.fade?.to ?? 1

        Self.performAnimation(anim) {
            self.transform = targetTransform
            self.alpha = targetAlpha
            self.backgroundView?.alpha = 0
        } completion: { [weak self] in
            self?.removeContent()
        }
    }

    private func exitTranslation(in superview: UIView) -> CGAffineTransform {
        guard let translate = configuration.exitAnimation.translate else { return .identity }
        let saved = transform
        transform = .identity
        let frameBounds = convert(bounds, to: superview)
        transform = saved
        switch resolveAnchor(translate.anchor) {
        case .top:
            return .init(translationX: 0, y: -frameBounds.maxY)
        case .bottom:
            return .init(translationX: 0, y: superview.bounds.height - frameBounds.minY)
        case .left:
            return .init(translationX: -frameBounds.maxX, y: 0)
        case .right:
            return .init(translationX: superview.bounds.width - frameBounds.minX, y: 0)
        default:
            return .identity
        }
    }

    private static func performAnimation(
        _ animation: WPPopupConfiguration.Animation,
        animations: @escaping () -> Void,
        completion: @escaping () -> Void
    ) {
        if let spring = animation.spring {
            UIView.animate(
                withDuration: animation.duration,
                delay: 0,
                usingSpringWithDamping: spring.damping,
                initialSpringVelocity: spring.initialVelocity,
                options: [],
                animations: animations,
                completion: { _ in completion() }
            )
        } else {
            UIView.animate(
                withDuration: animation.duration,
                delay: 0,
                options: .curveEaseInOut,
                animations: animations,
                completion: { _ in completion() }
            )
        }
    }

    private func resolveAnchor(_ anchor: WPPopupConfiguration.Animation.Translate.Anchor) -> WPPopupConfiguration.Animation.Translate.Anchor {
        guard case .automatic = anchor else { return anchor }
        switch configuration.position {
        case .top: return .top
        case .bottom: return .bottom
        case .center, .custom: return .top
        }
    }

    /// A scale about `anchor` — a point in the popup's unit coordinate space,
    /// `(0, 0)` its top-left corner — instead of about its center.
    ///
    /// The anchor is folded into the transform rather than set on the layer.
    /// Auto Layout positions a view by its center on the assumption that the
    /// layer's anchor point is the default, so a layout pass that lands while a
    /// different one is in place (a window resize or a fold in the middle of the
    /// animation) leaves the popup displaced by part of its own size.
    static func scaling(by scale: CGFloat, about anchor: CGPoint?, in size: CGSize) -> CGAffineTransform {
        let scaling = CGAffineTransform(scaleX: scale, y: scale)
        guard let anchor else { return scaling }
        let dx = (anchor.x - 0.5) * size.width
        let dy = (anchor.y - 0.5) * size.height
        return CGAffineTransform(translationX: -dx, y: -dy)
            .concatenating(scaling)
            .concatenating(CGAffineTransform(translationX: dx, y: dy))
    }

    private func removeContent() {
        if let controller = content.controller {
            controller.view.removeFromSuperview()
            controller.removeFromParent()
        } else {
            content.view.removeFromSuperview()
        }
        removeFromSuperview()
        configuration.lifecycleEvents.didDisappear?()
        dismissGate.resolve(with: ())
    }
}

// MARK: - UIGestureRecognizerDelegate

extension WPPopupContentView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return otherGestureRecognizer.view is UIScrollView
    }
}
