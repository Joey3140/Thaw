# HiddenMenuBar — Rules for Claude


Inherits every rule in `~/.claude/CLAUDE.md` and `~/claude-projects/CLAUDE.md`. Only project deltas go below; duplicating global rules makes maintenance lossy.

## Project MUST DO

1. **Verify before committing** — there is no automatic test command; exercise the change the way this file describes (build script, live check, or manual run).

## Project PREFER

1. **Assess blast radius before broad changes** — if a task touches 10+ files, consider breaking it up.
2. **Structural/architectural changes** — suggest new rules and wait for review before restructuring.



## Tests (2.1.0)

- Upstream 2.1.0 ships `ThawTests/` (Swift unit tests). They are deliberately NOT the harness test command (Joey, 2026-11-13): they touch the real Thaw settings and the live menu bar. Run them on purpose, with Thaw quit, when a change touches what they cover; `./build.sh` (notarize + install + relaunch) stays the verify step.
- How: the `xcodebuild test` line in `docs/DEVELOPMENT.md` (the full run takes about 30 s once built). The test host is a Debug `Thaw.app` with the real bundle ID `com.stonerl.Thaw`, so it writes to the real settings domain (2026-12-16: it re-saved `DisplayIceBarConfigurations` / `KnownDisplays` and moved the permissions window frame). Snapshot first with `defaults export com.stonerl.Thaw <file>`, and `defaults import` it back after the run, while Thaw is still quit.
- First launch of a new major version shows a "Welcome to Thaw" / Get Started screen, and the menu bar icon appears only after it (2.1.0 on 2026-11-13). If the icon is missing after an install, `open -a /Applications/Thaw.app` brings that window up.

---

## Project-Specific Rules



