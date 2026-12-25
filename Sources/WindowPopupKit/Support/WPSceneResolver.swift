import UIKit

enum WPSceneResolver {

    struct Traits: Equatable {
        var activationState: UIScene.ActivationState
        var ownsKeyWindow: Bool
        var hasActiveAppearance = false
        var isLastInteracted = false
    }

    /// "Key window" is only the last tie-breaker: a background iPad scene and every window of a Mac
    /// app can report one at once.
    static func preferredIndex(among candidates: [Traits]) -> Int? {
        candidates.indices.min { lhs, rhs in
            rank(candidates[lhs]) < rank(candidates[rhs])
        }
    }

    @MainActor
    static func preferredScene(
        among scenes: [UIWindowScene],
        lastInteracted: UIWindowScene? = nil
    ) -> UIWindowScene? {
        let traits = scenes.map {
            Traits(
                activationState: $0.activationState,
                ownsKeyWindow: $0.windows.contains(where: \.isKeyWindow),
                hasActiveAppearance: $0.traitCollection.activeAppearance == .active,
                isLastInteracted: $0 === lastInteracted
            )
        }
        return preferredIndex(among: traits).map { scenes[$0] }
    }

    private static func rank(_ traits: Traits) -> Int {
        let activation: Int
        switch traits.activationState {
        case .foregroundActive: activation = 0
        case .foregroundInactive: activation = 1
        case .background: activation = 2
        case .unattached: activation = 3
        @unknown default: activation = 3
        }
        return activation * 8
            + (traits.hasActiveAppearance ? 0 : 4)
            + (traits.isLastInteracted ? 0 : 2)
            + (traits.ownsKeyWindow ? 0 : 1)
    }
}
