# Native Idleless macOS Menu-Bar App

## Summary

Replace the original shell script with a lightweight native Swift/AppKit application. It will live only in the macOS menu bar, prevent display sleep, and keep the Mac from appearing idle to other apps without visibly moving the cursor.

## Implementation

- Create a menu-bar-only `.app` using `NSStatusItem` and `LSUIElement`, with no Dock icon or main window.
- Left-click toggles Idleless mode:
  - Off: neutral sleep icon.
  - On: highlighted/filled awake icon.
- Right-click opens a small menu containing status, “Launch at Login,” and Quit.
- While enabled:
  - Hold `kIOPMAssertionTypePreventUserIdleDisplaySleep` through IOKit instead of launching `caffeinate`.
  - Monitor system input-idle duration.
  - Shortly before apps commonly mark the user idle, post a `CGEvent` mouse-move event at the pointer’s unchanged coordinates.
  - Request Accessibility access on first activation and clearly report when permission is missing.
- Release the power assertion and stop the activity timer immediately when disabled or when the application exits.
- Register the main app at login using `SMAppService.mainApp`; reflect denied or externally changed login-item status in the menu.
- Package it as a locally ad-hoc-signed app, with a small build/install command placing it in the user’s Applications directory. No paid developer account or external dependencies such as `cliclick` are required.

## Testing

- Confirm left-click reliably toggles state and changes the icon.
- Verify `pmset -g assertions` shows the display assertion only while enabled.
- Leave the Mac untouched for longer than five minutes and confirm the system idle time was reset without visible cursor displacement.
- Confirm genuine input postpones synthetic events.
- Test missing, granted, and revoked Accessibility permission.
- Confirm disabling and quitting remove all assertions and timers.
- Confirm launch-at-login registration, reboot/login startup, and System Settings denial behavior.

## Assumptions

- Minimum deployment target is macOS 26 or newer.
- Idleless starts disabled after launch, including login launch.
- Accessibility permission is acceptable; avoiding visible pointer movement is the priority.
- The first implementation will empirically verify that a same-coordinate event resets the system idle time. If macOS ignores it, the fallback is the existing imperceptible one-pixel out-and-back movement.
- The app is built from source and will use ad-hoc signing rather than Developer ID signing or notarization.
