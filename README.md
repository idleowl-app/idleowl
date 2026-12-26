<div align="center">

<img src="Resources/AppIcon.svg" width="128" height="128" alt="Idleowl app icon: an owl with wide-open amber eyes">

# Idleowl

[![CI](https://github.com/idleowlapp/idleowl/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/idleowlapp/idleowl/actions/workflows/ci.yml)

</div>

Idleowl is a menu-bar app that keeps your Mac awake, and apps from seeing you as idle. When you step away, it can dim the displays and show the total of your Dock's notification badges in one huge badge, readable from across the room. Touch the mouse or keyboard, and everything is back as it was.

![A dimmed desktop with a huge red badge showing 12, the total of the badges in the Dock](docs/dimmed-badge.jpg)

It's native, has no dependencies and needs macOS 26 or newer.

## Before you use it

Idleowl prevents display sleep and simulates user activity while enabled. This may interfere with automatic screen locking, increase power consumption and affect activity reporting in other applications. Always manually lock your Mac before leaving it unattended. Use Idleowl only where permitted.

## Install

There is no download: build it from source, with Xcode or its command line tools.

```sh
make install
```

This puts `Idleowl.app` in `~/Applications`; `make install INSTALL_DIR=…` puts it elsewhere, and `make` only builds `.build/Idleowl.app`.

The first time you turn it on, Idleowl asks for Accessibility access. It needs it to post the event that keeps apps from seeing you as idle, to notice the keyboard and to read the Dock's badges. While it's off, it doesn't watch your input.

- **macOS 27.3 and later:** under **System Settings → Privacy & Security → System & App Protection Override**, click **+**, pick Idleowl under **Recently Requested** (or use **Choose App…**), then choose **Override System Protections**.
- **Earlier versions:** enable Idleowl under **System Settings → Privacy & Security → Accessibility**.

Without access, the owl in the menu bar turns orange, with one eye open.

`make install` signs with the first code-signing certificate in your keychain, so that access carries over to the next build. Without a certificate the signature is ad hoc: if access stops working after a build, remove Idleowl from the list and add it again. Don't share a build signed with your certificate, which can hold your name or email address; `make` always signs ad hoc.

## Use

- **Click** the owl to turn Idleowl on (eyes open and yellow) or off (eyes shut). It always starts off.
- **Right-click** or Control-click it for the panel: its settings, About, with the version and license, and Quit.

### Keeping awake

While on, Idleowl holds a macOS assertion against display sleep. After four minutes without input it also posts a mouse move to where the pointer already is, which resets the idle time other apps see. The pointer doesn't move.

**Simulate Activity After** in the panel changes the four minutes. Many apps mark you as away after five, so a longer interval suits only those that wait longer.

### Dimming

Dimming is off by default. Enabled in the panel, it dims the displays to 30% after 10 minutes without input while Idleowl is on; you can change both. Each display gets its own brightness back on any input, and when you turn Idleowl off or quit. A display already darker than the chosen brightness stays as it is, and one that doesn't let macOS control its brightness isn't dimmed.

The displays don't dim while another app keeps them on, as browsers and players do during videos and calls. Once it's done, the full delay starts again.

**Preview Dimming** shows how it looks after 1.5 seconds without input, whatever the settings.

### The badge

While the displays are dimmed, each shows the total of the numbers on the Dock's app icons. It moves every five seconds or so, lets clicks through, follows the Dock, and goes away when there is nothing to count. `99+` counts as at least 99, so with one more the total is `100+`. Badges without a number are ignored.

## Log

Idleowl logs what it does, and why, to macOS's unified log, including the names of apps that keep the displays on. Follow it live, or look back; macOS decides how long it keeps the lines:

```sh
log stream --predicate 'subsystem == "app.idleowl"'
log show --last 1d --predicate 'subsystem == "app.idleowl"'
```

## Development

```sh
make            # build
make -j4 test   # unit tests, in Tests/
```

CI builds the app and runs the unit tests on macOS 26 on Intel, for each pull request and push to `main`, unless only `docs/`, `site/` or Markdown files at the top level changed. The Apple silicon jobs (macOS 26 and 27) are off for now, as GitHub often has no runner for them.

The icons are the SVGs in `Resources/`. `design/icons/index.html` shows the other ideas.

### Website

`site/` is the website: one page, without a build step or anything loaded from elsewhere. To see it, run `python3 -m http.server -d site` and open `http://localhost:8000`. Its panel copies the app's by hand, so change both together.

`script/deploy-site` puts it on [idleowl.app](https://idleowl.app). It needs `npx` and a login to the Cloudflare account that has the domain (`npx wrangler@4.148.0 login`). With `--dry-run` it only checks the configuration. Pushing to GitHub doesn't deploy. The redirects from `www.idleowl.app` and from HTTP are set up in the Cloudflare dashboard.

### End-to-end tests

These use real clicks and keys, in the `macos-dev` [Lima](https://lima-vm.io) virtual machine, so that your own mouse and keyboard stay yours. Output goes to `target/e2e-vm/<timestamp>/`, with screenshots.

```sh
script/vm/start                 # starts the VM ahead of a run; it's busy for its first minutes
script/vm/e2e                   # every scenario
script/vm/e2e panel settings    # only these; the scenarios= line of script/e2e/run names them all
script/vm/e2e --no-build idle   # with the app already built
```

The displays' brightness is simulated, as a VM has none to control. `script/e2e/kit/` is shared with other projects: don't edit it here. The **End-to-end tests (trial)** workflow, started by hand, runs the same scenarios on GitHub's macOS runner.

### Checks by hand

The tests don't cover these:

1. **Idle time:** leave the Mac alone for over five minutes. An app that marks you as away doesn't, and the pointer hasn't moved.
2. **Real displays:** each dims and gets its exact brightness back, also on a volume or brightness key or a trackpad gesture, and one unplugged while dimmed gets it back once reconnected. With several, each has a badge.
3. **Video and calls:** a video in Safari, Chrome, QuickTime Player or VLC, or a call in a browser, puts off dimming. The log names the app.
4. **Accessibility access:** turned on without it, Idleowl asks for it. Revoked while Idleowl is on, the owl turns orange within about five seconds.
5. **VoiceOver and keyboard:** the owl offers a Show Settings action, and with keyboard navigation on, Tab reaches every control of the panel.
6. **Launch at Login:** log out and in again. Idleowl runs, and is off.

### Releases

1. Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, and commit.
2. Push a tag with that version, such as `v1.6.0`.
3. GitHub Actions checks the tag, runs CI and drafts a source-only release. Review its notes and publish it.

## To do

- [ ] A Homebrew tap that builds from source.
- [ ] Review whether agents can work with the app. i.e. turn it on/off on schedule, etc.
- [ ] Give the menu a personality. It doesn't have to be a bland default macOS style.
- [ ] Improve the website.

## License

[MIT](LICENSE)
