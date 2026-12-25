import UIKit

public struct WPPopupConfiguration: @unchecked Sendable {

    public var position: Position = .center
    public var positionConstraints: PositionConstraints = .init()
    public var displayDuration: DisplayDuration = .seconds(2)
    
    public var screenInteraction: UserInteraction = .dismiss
    public var contentInteraction: UserInteraction = .absorbTouches
    public var scroll: Scroll = .disabled

    public var screenBackground: BackgroundStyle = .clear
    public var contentBackground: BackgroundStyle = .clear
    public var shadow: Shadow? = nil
    public var roundCorners: RoundCorners = .none
    public var border: Border? = nil
    public var windowInterfaceStyle: UIUserInterfaceStyle = .unspecified
    public var overrideWindowLevel: UIWindow.Level? = nil

    public var entranceAnimation: Animation = .translation
    public var exitAnimation: Animation = .translation

    /// Needed for text input. Requires full-screen `positionConstraints` (see `defaultFullScreen`):
    /// anything else asserts in debug builds.
    public var becomeKeyWindow: Bool = false

    /// Held weakly and ignored once disconnected: the popup then goes to the window last used.
    /// Check the scene first if it must not appear anywhere else.
    public weak var windowScene: UIWindowScene?

    public var hapticFeedback: HapticFeedback = .none
    public var lifecycleEvents: LifecycleEvents = .init()

    public init() {}
}

extension WPPopupConfiguration {

    nonisolated(unsafe) public static var defaultToast: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .top
        c.positionConstraints.safeArea.overridesTop = true
        c.positionConstraints.verticalOffset = 8
        c.displayDuration = .seconds(2)
        c.screenInteraction = .forward
        c.contentInteraction = .dismiss
        c.scroll = .init(isEnabled: true, dismissThreshold: 0.5)
        c.screenBackground = .clear
        c.entranceAnimation = .translation
        c.exitAnimation = .init(duration: 0.5, translate: .init())
        return c
    }()

    nonisolated(unsafe) public static var defaultPopup: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .center
        c.displayDuration = .infinity
        c.screenInteraction = .dismiss
        c.contentInteraction = .absorbTouches
        c.scroll = .disabled
        c.screenBackground = .color(.black.withAlphaComponent(0.5))
        c.entranceAnimation = .scaleAndFade
        c.exitAnimation = .init(duration: 0.25, scale: .init(from: 1.0, to: 0.8), fade: .init(from: 1.0, to: 0))
        return c
    }()

    nonisolated(unsafe) public static var defaultLoading: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .center
        c.displayDuration = .infinity
        c.screenInteraction = .absorbTouches
        c.contentInteraction = .absorbTouches
        c.screenBackground = .color(.black.withAlphaComponent(0.3))
        c.entranceAnimation = .scaleAndFade
        c.exitAnimation = .init(duration: 0.2, scale: .init(from: 1.0, to: 0.8), fade: .init(from: 1.0, to: 0))
        return c
    }()

    public static func defaultPopup(at point: CGPoint) -> WPPopupConfiguration {
        var c = defaultPopup
        c.position = .custom(point)
        c.positionConstraints = .init(width: .intrinsic)
        return c
    }

    nonisolated(unsafe) public static var defaultSheet: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .bottom
        c.positionConstraints.safeArea.overridesBottom = true
        c.displayDuration = .infinity
        c.screenInteraction = .absorbTouches
        c.contentInteraction = .absorbTouches
        c.scroll = .enabled
        c.screenBackground = .color(.black.withAlphaComponent(0.3))
        c.roundCorners = .top(16)
        c.entranceAnimation = .init(duration: 0.5, spring: .init(damping: 0.85), translate: .init())
        c.exitAnimation = .init(duration: 0.25, translate: .init())
        return c
    }()

    private static let modalTopMargin: CGFloat = 59

    nonisolated(unsafe) public static var defaultModal: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .bottom
        c.positionConstraints = .init(
            width: .fill(padding: 0),
            safeArea: .init(overridesBottom: true),
            topInsetFromSafeArea: modalTopMargin
        )
        c.displayDuration = .infinity
        c.screenInteraction = .absorbTouches
        c.contentInteraction = .absorbTouches
        c.scroll = .enabled
        c.contentBackground = .color(.systemBackground)
        c.screenBackground = .color(.black.withAlphaComponent(0.3))
        c.roundCorners = .top(16)
        c.entranceAnimation = .init(duration: 0.5, spring: .init(damping: 0.85), translate: .init())
        c.exitAnimation = .init(duration: 0.25, translate: .init())
        return c
    }()

    nonisolated(unsafe) public static var defaultFullScreen: WPPopupConfiguration = {
        var c = WPPopupConfiguration()
        c.position = .bottom
        c.positionConstraints = .init(width: .fill(padding: 0), height: .ratio(1.0))
        c.displayDuration = .infinity
        c.screenInteraction = .absorbTouches
        c.contentInteraction = .absorbTouches
        c.scroll = .disabled
        c.screenBackground = .clear
        c.entranceAnimation = .init(duration: 0.4, spring: .init(), translate: .init())
        c.exitAnimation = .init(duration: 0.3, translate: .init())
        return c
    }()
}

