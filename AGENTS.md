# Working on Idleless

[README.md](README.md) describes the app, how to build it, its log and its tests.

## Keep private information out

This repo is public, its history included: a later commit doesn't take back what an earlier one published. The rules cover everything that gets pushed or posted: code, comments, docs, test data, screenshots, file and branch names, commit and tag messages, releases, issues and pull requests.

- Never write in anything about the author's employer, clients or other work: names, products, repositories, hosts, tickets, people, or machines and VMs named after them. The same goes for the author's other projects that aren't public.
- Never write in personal details (email and postal addresses, phone numbers, accounts, calendar or message contents), absolute home paths, internal hostnames or IP addresses, or credentials of any kind. The only exception is the author's name and email in Git's author field, and the name in `LICENSE` and `Info.plist`.
- Use neutral stand-ins: `~` or `$HOME`, `another VM`, `another project`, `example.com`, `[app]`. Invent test data; don't copy it from a real log, Dock, screen or database.
- What you know from your own instructions, skills, memory or other repos is private unless this repo already says it. Don't quote it here, and don't name a private term here as an example of what to avoid.
- Files copied in from elsewhere, `script/e2e/kit/` above all, follow the same rules. Read their diff each time they're vendored. Fix a problem at its source, then vendor again.
- Before each commit, read the whole of `git diff --cached` and the message for the above. Leave logs, screenshots and end-to-end output in the ignored `target/`.
- If you find something private, stop and tell the user before pushing. If it's already pushed, say so and don't rewrite history on your own: which fix is right is the user's decision.

## Unit tests

- Run `make test` after a change to the app. `.github/workflows/ci.yml` runs it on macOS 26 and 27.
- Pin actions in `.github/workflows/` to a full commit SHA, with the version in a comment. Dependabot updates both.

## End-to-end tests

- Load the `macos-vm-e2e` skill before running, writing or debugging a scenario, and run `script/vm/start` when work begins on something that needs a run. Leave the VM running: other projects share it.
- After a change to the app, run `script/vm/e2e` and look at the screenshots in `target/e2e-vm/<timestamp>/`. While fixing something, run the scenarios it touches by name.
- Never run `script/e2e/run` on the Mac itself unless asked: it takes over the mouse and keyboard. `.github/workflows/e2e.yml` may, because its runner is a VM that is thrown away.
- Never edit `script/e2e/kit/`. Change it in the skill and vendor it again.
- The app's side is `Sources/Idleless/DebugSupport.swift`, all of it off without `IDLELESS_DEBUG=1`. Its header lists the variables.
- macOS passes clicks on the menu-bar icon to the app without the driver's tag. Use the `click_icon` and `right_click_icon` helpers, which post once and wait for the app's log. Use `drive session …` for keys to the panel, for its pop-up menu and for alerts.

## Log lines the tests rely on

Change these only together with `script/e2e/run`:

- `AppLog` lines: the startup settings, `Menu-bar icon …`, `Idleless turned on` and `turned off`, `Display dimming enabled`, `Dimming delay set to`, `Dim brightness set to`, `Dimmed … display(s) to`, `Restored brightness on`, `Preview failed`, `Posted stationary keep-awake mouse event`, `Display activity began` and `ended`, `Dock badge total is`, `Badge overlay monitoring stopped`, `Idleless terminated`.
- Debug lines, on stderr only: `input TAG KIND …`, `status item at X,Y`, `control LABEL at X,Y` (the control's accessibility label), `panel shown`, `panel closed`, `badge overlay at X,Y`, `simulated brightness N%`.
