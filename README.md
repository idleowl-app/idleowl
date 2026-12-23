<div align="center">

<img src="Resources/AppIcon.svg" width="128" height="128" alt="Idleless app icon: an owl with wide-open amber eyes">

# Idleless

[![CI](https://github.com/klevo/idleless/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/klevo/idleless/actions/workflows/ci.yml)

</div>

Idleless is a native, menu-bar-only macOS app. While enabled, it prevents idle display sleep and posts a stationary mouse-move event after four minutes without input, so apps that watch for idle time keep seeing activity. The pointer does not visibly move.

It requires macOS 26 or newer and has no external dependencies.

## Build and install

Run:

```sh
make install
```

This compiles and signs `.build/Idleless.app`, then copies it to `~/Applications/Idleless.app`. To build without installing, run `make` or `make build`. To install elsewhere, use `make install INSTALL_DIR="/path/to/Applications"`.

Idleless needs Accessibility access, and asks for it when you first turn it on:

- **macOS 27.3 and later:** macOS no longer shows a prompt for apps like this one, so Idleless shows the steps itself. Under **System Settings → Privacy & Security → System & App Protection Override**, click **+**, pick Idleless under **Recently Requested** (or use **Choose App…**), then choose **Override System Protections**.
- **Earlier versions:** macOS asks. Enable Idleless under **System Settings → Privacy & Security → Accessibility**.

`make install` signs with the first code-signing certificate in your keychain, so access should carry over to the next build. Without a certificate, or with `make install CODESIGN_IDENTITY=-`, the signature is ad hoc and macOS may treat each build as a different app: if access stops working, remove Idleless from that list and add it again. Don't share a build signed with your certificate, since it can hold your name or email address; `make build` always signs ad hoc.

If permission is missing or later revoked, the menu-bar owl turns orange with only one eye open, and the right-click menu reports it.

## Icons

The app icon is drawn from `Resources/AppIcon.svg` at build time, and the menu-bar icons are the `Resources/StatusIcon-*.svg` files, black on an 18 × 18 canvas. macOS tints them to suit the menu bar, except the orange warning icon, which the app colors itself. The other ideas considered are in `design/icons/index.html`.

## Controls

- Left-click the menu-bar icon to turn Idleless on or off.
- Right-click it to turn Idleless on or off from the menu, configure display dimming, manage Launch at Login, open Accessibility settings when needed, or quit.
- While the panel is open, left-click or right-click the icon again to close it.
- Idleless always starts off, including when launched at login.

On macOS 27.0.0 and 27.0.1, Idleless runs `/usr/bin/killall Dock` once after each system wake to work around Spaces keyboard shortcuts no longer responding after sleep. This works whenever Idleless is running, even while its keep-awake mode is off. It does not run on display-only wakes or on other macOS versions, including 27.0.2 and 27.1.

Display dimming is off by default and only runs automatically while Idleless is on (the owl's eyes are open). Its timer uses the delay selected in “Dim After” (10 minutes by default). When the timer expires, Idleless remembers each controllable display's brightness and dims it to the configured level (30% by default). Keyboard, mouse, trackpad, or scroll input restores the remembered brightness, as does turning Idleless off or quitting.

Idleless also honors display-sleep assertions held by other applications, the same signal macOS uses to keep the screen on. It therefore does not dim during video playback—including non-fullscreen browser video—or calls in Safari, Chrome, QuickTime Player, VLC, and other apps that tell macOS their display content must remain visible. Both the current `PreventUserIdleDisplaySleep` assertion type and the legacy `NoDisplaySleepAssertion` alias that Chrome and VLC still request are recognized. If such an activity begins while the displays are dimmed, Idleless restores their brightness; after the activity ends, the full dimming delay starts again. MediaRemote's Now Playing state is not used: on current macOS it is unavailable to third-party apps and reports nothing even during playback.

While displays are dimmed, Idleless totals the visible numeric badges on application icons in the Dock. If the total is greater than zero, an extra-large, click-through Dock-style badge appears on each dimmed display and jumps to a random position about every five seconds. The total refreshes while dimmed and the overlay disappears when the badges clear or genuine input restores brightness. Badges such as `99+` are shown as a minimum total (for example, `100+` after adding another badge); nonnumeric custom badge labels are ignored.

Idleless's stationary keep-awake mouse event does not restore the brightness or restart the dimming timer. Each generated event carries a private marker that the input monitor recognizes and ignores. While keep-awake events are active, dimming also uses Idleless's own idle clock instead of the macOS system idle clock, because macOS treats generated input as activity. Only genuine user input resets that internal clock and restores the remembered brightness.

“Preview Dimming” enters the dimmed state after 1.5 seconds without input, regardless of the timer, dimming toggle, or Idleless state.

## Logging

Idleless writes a timestamped log of what it does and the events it responds to: launch and quit, turning on or off, the display-sleep assertion, Accessibility access changes, each stationary keep-awake mouse event, genuine input that ends an idle period, display activity that suspends dimming (with the owning app and assertion), dimming and brightness restoration per display, badge overlay changes, and every settings change. `make install` prints the log location.

The log lives at `~/Library/Logs/Idleless/Idleless.log`. Follow it with `tail -f ~/Library/Logs/Idleless/Idleless.log`. When the file grows past 2 MB it is trimmed in place to its most recent 1 MB, with a marker line noting how much was dropped. Entries are also mirrored to the unified log under the `io.github.klevo.idleless` subsystem, so `log stream --predicate 'subsystem == "io.github.klevo.idleless"'` works too.

Launch at Login uses macOS's native login-item service. If macOS requires manual approval, the menu shows that state and opens the Login Items settings page.

## Tests

`make test` builds and runs the unit tests in `Tests/`.

On every pull request and push to `main`, GitHub Actions builds the app and runs these tests on macOS 26 (Apple silicon and Intel) and macOS 27, and checks the workflows and shell scripts. On pull requests from outside contributors, the run waits for the maintainer's approval.

## End-to-end tests

`script/vm/e2e` builds the app and tests it in the `macos-dev` [Lima](https://lima-vm.io) virtual machine with real clicks and keys, so your own mouse and keyboard stay yours. It checks the app's log, its settings and macOS's power assertions, and moves the results, logs and screenshots to `target/e2e-vm/<timestamp>/`.

```sh
script/vm/start                 # starts the VM ahead of a run; it's busy for its first minutes
script/vm/e2e                   # every scenario
script/vm/e2e panel settings    # only these; the scenarios= line of script/e2e/run names them all
script/vm/e2e --no-build idle   # with the app already built
```

Each scenario launches Idleless on new settings and a log of its own. The display's brightness is simulated, because a virtual machine's display has none to control, and the idle scenarios shorten a minute to five seconds. The machinery in `script/e2e/kit/` is shared with other projects and copied from the `macos-vm-e2e` skill; don't edit it here.

As a trial, the **End-to-end tests (trial)** workflow runs the same scenarios on GitHub's own macOS runner, without Lima. Start it by hand from the repository's Actions tab. It attaches the screenshots and logs to the run.

The suite doesn't cover real display brightness, more than one display, missing Accessibility access (the app has Terminal's in the VM), Launch at Login, sleep and wake, or how other apps react to the keep-awake events. Check those by hand.

## Manual verification

1. Left-click the icon and confirm the owl opens both eyes.
2. Run `pmset -g assertions` and confirm `Idleless mode is enabled` appears only while Idleless is on.
3. Grant Accessibility access, leave the Mac untouched for longer than five minutes, and confirm that an app that marks you as away when idle doesn't, and that the pointer hasn't moved.
4. Move or type normally and confirm no synthetic event is posted until another four minutes of system input inactivity.
5. Revoke Accessibility access while Idleless is on and confirm the orange one-eyed owl and warning status appear within five seconds.
6. Disable and quit Idleless, checking that its assertion disappears immediately.
7. Toggle Launch at Login, verify its state in System Settings, then log out and back in. Idleless should launch in the off state.
8. Enable display dimming with a short delay and verify that it only dims while Idleless is on, genuine input restores the exact prior brightness, and Idleless's periodic stationary mouse event does not restore it.
9. Change “Dim After” and verify dimming follows the selected delay.
10. With numeric Dock badges present, preview dimming and verify the total appears as an extra-large red badge on every display, jumps between random positions about every five seconds, updates when badge values change, never intercepts clicks, and disappears on input or when the total reaches zero.
11. Play a non-fullscreen video in Safari and Chrome, in QuickTime Player, and in VLC, and join a browser-based video call. For each, leave the computer untouched past the dimming delay and confirm Idleless does not dim and the log reports `Display activity began` naming the app. Stop playback or leave the call and confirm the log reports `Display activity ended` and the full delay elapses before dimming resumes.
12. Run `make install`, confirm it prints the log path, and confirm `~/Library/Logs/Idleless/Idleless.log` records launch, on/off, dimming, and restore events.
13. On macOS 27.0.0 or 27.0.1, leave Idleless running with keep-awake mode off, put the Mac to sleep, and wake it. Confirm Dock restarts once, Spaces keyboard shortcuts work, and the log records one `System woke; running killall Dock` entry and its exit status. Repeat for a second sleep/wake cycle. Display-only wakes and other macOS versions should not restart Dock.
14. Right-click the icon to open the panel, then right-click it again and confirm the panel closes. Reopen it and left-click the icon; confirm the panel closes and Idleless stays in its current on/off state.

The first implementation intentionally uses a same-coordinate mouse event. If a future macOS version ignores that event, the event routine in `ActivityController` is the isolated place to add a one-pixel out-and-back fallback.

## Releases

Releases are source only: there is no app to download, so build it as described above.

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, and commit.
2. Tag that commit with the same version, such as `v1.6.0`, and push the tag.
3. GitHub Actions checks that the tag matches, runs CI and drafts a release. Review its notes and publish it.

# License

[MIT](LICENSE)

# To-dos

- [ ] See if it can be made more generic. The "prevent idle" interval should be configurable.
- [ ] Remove the `killAll` functionality - it's not related to the purpose of this app.
- [ ] "About" menu item, that display the version and license.
- [ ] HomeBrew repo and install instructions for that - shallow clone, compile from master and/or latest release tag?
