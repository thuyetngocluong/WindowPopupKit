import UIKit

extension WPPopupConfiguration {

    public enum Position: Sendable {
        case top
        case center
        case bottom
        case custom(CGPoint)
    }
}

extension WPPopupConfiguration {

    public struct PositionConstraints: Sendable {
        public var width: Edge = .fill(padding: 0)
        public var maxWidth: Edge = .intrinsic
        public var height: Edge = .intrinsic
        public var maxHeight: Edge = .intrinsic
        public var verticalOffset: CGFloat = 0
        public var safeArea: SafeArea = .init()

        /// Only for `.bottom` with an `.intrinsic` height, which then follows the window.
        /// An explicit `height` wins, and `maxHeight` still caps the result.
        public var topInsetFromSafeArea: CGFloat? = nil

        public init(
            width: Edge = .fill(padding: 0),
            maxWidth: Edge = .intrinsic,
            height: Edge = .intrinsic,
            maxHeight: Edge = .intrinsic,
            verticalOffset: CGFloat = 0,
            safeArea: SafeArea = .init(),
            topInsetFromSafeArea: CGFloat? = nil
        ) {
            self.width = width
            self.maxWidth = maxWidth
            self.height = height
            self.maxHeight = maxHeight
            self.verticalOffset = verticalOffset
            self.safeArea = safeArea
            self.topInsetFromSafeArea = topInsetFromSafeArea
        }

        public var isFullScreen: Bool {
            switch (width, height) {
            case (.fill(let padding), .ratio(let ratio)):
                return padding == 0 && ratio >= 1.0
            default:
                return false
            }
        }

        public enum Edge: Sendable {
            case intrinsic
            case constant(CGFloat)
            case ratio(CGFloat)
            case fill(padding: CGFloat)
        }

        /// `true` anchors that edge to the window; UIKit content must then inset itself.
        /// Ignored for `.center`, `.custom`, a `.fill` height and full-screen popups.
        public struct SafeArea: Sendable {
            public var overridesTop: Bool = false
            public var overridesBottom: Bool = false

            public init(overridesTop: Bool = false, overridesBottom: Bool = false) {
                self.overridesTop = overridesTop
                self.overridesBottom = overridesBottom
            }
        }
    }
}

extension WPPopupConfiguration {

    public enum DisplayDuration: Sendable {
        case infinity
        /// Zero, a negative value or NaN dismisses the popup as soon as it has appeared.
        case seconds(TimeInterval)

        private static let longest: TimeInterval = 365 * 86_400

        var nanoseconds: UInt64? {
            switch self {
            case .infinity, .seconds(.infinity):
                return nil
            case .seconds(let value):
                // Converting a negative, NaN or oversized Double traps.
                guard value > 0 else { return 0 }
                return UInt64(min(value, Self.longest) * 1_000_000_000)
            }
        }
    }
}
