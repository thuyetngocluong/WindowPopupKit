import UIKit

extension WPPopupConfiguration {

    public enum UserInteraction: Sendable {
        case dismiss
        case forward
        case absorbTouches
    }
}

extension WPPopupConfiguration {

    public struct Scroll: Sendable {
        public var isEnabled: Bool
        public var canDismiss: Bool
        public var dismissThreshold: CGFloat

        public init(isEnabled: Bool = false, canDismiss: Bool = true, dismissThreshold: CGFloat = 0.5) {
            self.isEnabled = isEnabled
            self.canDismiss = canDismiss
            self.dismissThreshold = dismissThreshold
        }

        public static let disabled = Scroll(isEnabled: false)
        public static let enabled = Scroll(isEnabled: true, dismissThreshold: 0.5)
        public static let scrollOnly = Scroll(isEnabled: true, canDismiss: false)

        public static let oneThird = Scroll(isEnabled: true, dismissThreshold: 1.0 / 3.0)
        public static let oneFourth = Scroll(isEnabled: true, dismissThreshold: 1.0 / 4.0)
        public static let oneFifth = Scroll(isEnabled: true, dismissThreshold: 1.0 / 5.0)

        public static func edgeCrossing(threshold: CGFloat = 0.5) -> Scroll {
            Scroll(isEnabled: true, dismissThreshold: threshold)
        }

        public static func dismissAt(_ ratio: CGFloat) -> Scroll {
            Scroll(isEnabled: true, dismissThreshold: ratio)
        }
    }
}

extension WPPopupConfiguration {

    public enum HapticFeedback: Sendable {
        case none
        case success
        case warning
        case error
        case light
        case medium
        case heavy
    }
}

extension WPPopupConfiguration {

    public struct LifecycleEvents: @unchecked Sendable {
        public var willAppear: (() -> Void)?
        public var didAppear: (() -> Void)?
        public var willDisappear: (() -> Void)?
        public var didDisappear: (() -> Void)?

        public init(
            willAppear: (() -> Void)? = nil,
            didAppear: (() -> Void)? = nil,
            willDisappear: (() -> Void)? = nil,
            didDisappear: (() -> Void)? = nil
        ) {
            self.willAppear = willAppear
            self.didAppear = didAppear
            self.willDisappear = willDisappear
            self.didDisappear = didDisappear
        }
    }
}
