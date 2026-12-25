# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.2] - 2026-12-25

### Fixed

- `displayDuration = .seconds(_:)` no longer crashes on a value that cannot be
  waited for. An infinite value now means the same as `.infinity`; a negative
  value or NaN dismisses the popup as soon as it has appeared, as zero does; a
  value above a year is cut to a year.
- Dragging a sheet up no longer lifts it off the bottom of the window with the
  screen behind it showing underneath. A popup that rests on the bottom edge now
  stretches and keeps that edge; one that floats still moves, as before.
- In a bottom sheet, a finger that moves up on a list at its top scrolls the
  list. It pulled the sheet up instead and held the list where it was.
- A popup no longer jumps when it takes over a drag, most visibly by the whole
  distance a list had just been scrolled in the same drag. A centered popup could
  even be dismissed by it.
- The dimming is back to full strength when a drag turns around past the
  popup's resting place.

## [1.1.1] - 2026-11-27

### Fixed

- A drag that starts outside a sheet's scroll view, on a header or a grab
  handle, now always moves the sheet. It was ignored while the scroll view was
  scrolled away from its top, so a sheet with a long list could not be dragged
  away by its handle until the list had been scrolled all the way back. A drag
  that starts on the scroll view still scrolls it first, as before.
- `maxWidth` / `maxHeight` now win over the size they sit beside. Next to a
  `.fill`, `.ratio` or `.constant` that asked for more, both were required
  constraints and Auto Layout broke one of them, usually the cap. A capped
  `.fill(padding:)` width now fills the window up to the cap and is then
  centered in the safe area, inside its padding; a capped `.fill` height keeps
  the edge its position anchors. A popup without a cap is laid out as before.

## [1.1.0] - 2026-11-27

### Added

- Mac Catalyst support (`.macCatalyst(.v16)`); the example app builds for
  "My Mac (Mac Catalyst)".
- `WPPopupConfiguration.windowScene` to present a popup in a specific scene
  when the app has several windows on screen. A scene that is no longer
  connected when the popup is shown is ignored, and the popup goes to the
  window it would have been given without one.
- `WPPopup.startTrackingActiveWindow()` to start recording the window the user
  was last in at launch rather than with the first popup. The record follows
  the window that last took focus (iOS 17 and later) and the last touch;
  touches are watched by a gesture recognizer added to each window, which only
  observes them and never recognizes, cancels or delays them.
- An "Open another window" row in the example app (iPad and Mac).
- An agent skill, `skills/window-popup-kit`, that teaches AI coding agents how
  to integrate the package; its code examples are compiled against the
  package.
- `PositionConstraints.topInsetFromSafeArea` to stretch a bottom-anchored popup
  up to a line below the safe area, so its height follows the window.
- A "Modal" row in the example app.

### Changed

- `defaultModal` no longer captures a height from the screen the first time it
  is read; it now sits 59 pt below the top safe-area inset and follows the
  window through resizes, rotation and an iPhone Duo fold. On a Dynamic Island
  iPhone in portrait the result is within a few points of before; in landscape,
  on iPad and on windows without a top inset the gap differs from 1.0.0.
- `defaultToast` keeps an 8 pt margin from the top edge of windows where
  nothing covers it. Hosted SwiftUI toasts do not move where the safe area is
  taller than that.
- A popup sized by `.intrinsic`, `.constant` or `.ratio` is centered in the
  safe area rather than the window, and kept inside the window; the two only
  differ when the horizontal insets are asymmetric. `.fill(padding:)` is
  unchanged.
- With several scenes connected, a popup is presented in a foreground window:
  the one that has focus, or when none has (a Mac app that is not frontmost)
  the one the user was last in. 1.0.0 took whichever scene happened
  to be listed first, which could be one in the background, leaving the popup
  invisible.

### Fixed

- Popups no longer slide under the window controls of a windowed iPad scene,
  and on a display with rounded corners but no top inset (iPhone Duo) content
  at the top starts clear of the corners. The popup's window adopts the
  corner-adapted safe area (iOS 26+, when built with Xcode 26 or later): about
  43 pt more at the top of an iPad window, 17 pt on iPhone Duo, nothing on an
  iPhone with a Dynamic Island in portrait.
- The entrance animation measured its off-screen start before the popup had
  been laid out in its window, so in a windowed iPad scene a toast began its
  slide partly on screen. Layout is now settled first.
- A popup animated with a custom `Animation.anchorPoint` stayed displaced by
  part of its own size when the window was resized, rotated or folded during
  the animation. The anchor is now part of the transform and the layer's
  anchor point is left alone.
- `PositionConstraints.SafeArea` now takes effect. In 1.0.0 the inset behind
  `overridesTop` / `overridesBottom` was read before the popup reached a window
  and so was always zero: every popup was anchored to the window edge whatever
  the flags said. A `.top` / `.bottom` popup is now anchored to the safe-area
  layout guide unless the matching flag is set.

  **Behaviour change:** a custom `.top` or `.bottom` configuration that leaves
  the flags at their default moves inside the safe area — a bottom popup sits
  above the home indicator instead of reaching the window edge, and a top
  popup's own background no longer runs under the status bar. Set
  `overridesBottom` / `overridesTop` to `true` to keep the 1.0.0 look. The
  presets are unaffected: `defaultSheet` and `defaultModal` set
  `overridesBottom`, `defaultToast` sets `overridesTop`, and a full-screen
  popup or a `.fill` height always spans the window.

## [1.0.0] - 2026-06-01

### Added

- First stable public release.
- `WPPopup` engine presenting SwiftUI, `UIViewController`, or `UIView` content
  in a dedicated pass-through `UIWindow` with automatic level stacking.
- `async/await` presentation that returns the user's result, plus a
  fire-and-forget `showPopup(...) -> WPPopupDismissAction` variant.
- Presets: `toast`, `popup`, `sheet`, `loading`, `modal`, `fullScreen`, and
  `defaultPopup(at:)`.
- `WPToast` and `WPLoading` convenience layers.
- `wpPopupDismiss` on `UIView` / `UIViewController` to dismiss (optionally with a
  return value) from within UIKit content.
- Rich `WPPopupConfiguration`: position, size constraints, screen/content
  interaction, scroll-to-dismiss, background, shadow, rounded corners, border,
  entrance/exit animations, haptics, and lifecycle hooks.
- Zero third-party dependencies (pure UIKit + SwiftUI).

[Unreleased]: https://github.com/thuyetngocluong/WindowPopupKit/compare/1.1.2...HEAD
[1.1.2]: https://github.com/thuyetngocluong/WindowPopupKit/compare/1.1.1...1.1.2
[1.1.1]: https://github.com/thuyetngocluong/WindowPopupKit/compare/1.1.0...1.1.1
[1.1.0]: https://github.com/thuyetngocluong/WindowPopupKit/compare/1.0.0...1.1.0
[1.0.0]: https://github.com/thuyetngocluong/WindowPopupKit/releases/tag/1.0.0
