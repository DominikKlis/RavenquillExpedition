# Ravenquill Expedition: notes for Claude

A WoW Forever (interface 16001) addon suite. The clone lives outside the game folder; the game loads either the
CurseForge install or this clone, chosen with `scripts/switch-addons.ps1 dev|curseforge` (game closed).
`README.md` lists the addons and the repo layout. These notes are the rules for this repo.

- **Never run `git clean -x`/`-X`** and never delete untracked folders in the repo root: they are the user's
  other addons (the root `.gitignore` tracks only the suite).
- **Branches**: one branch per topic off `main`; commit each finished step (tests green), push it and open a PR (CI
  runs on PRs). Merge into `main` only after the user has checked it in game. The game loads this clone, so whatever
  is checked out here is what the user tests: say which branch is loaded when switching, and never switch while the
  user is logging in. A second session working in parallel uses its own worktree; to test it, switch this clone with
  `git switch --detach <branch>` and back to `main` afterwards.
- A push to `.github/workflows/` rejected for missing `workflow` scope: ask the user to run
  `gh auth refresh -h github.com -s workflow`.
- Releases are automatic and follow semantic-release: PR titles and commits are conventional commits. A merged PR
  with `feat:` bumps the minor version (0.17.0-beta), `fix:`/`perf:` the patch (0.16.1-beta); `chore:`, `docs:`, `ci:`,
  `refactor:`, `test:` publish nothing (`.github/workflows/auto-release.yml`). Still beta: every version ends in
  `-beta` and a breaking change (`!` or `BREAKING CHANGE:`) only bumps the minor. Never push a `v*` tag by hand.
  **Small things are `fix:`, not `feat:`**, even when they add something: a column, a tab, a popup, sorting, wording.
  Keep `feat:` for a new module or a big new feature. Every commit in the PR counts, so a single `feat:` commit
  bumps the minor. Put related changes in one PR, so one merge makes one release.
- `RavenquillExpedition_Workshop` ships. Its recipe data in `Data/` is maintained by hand: no generator, and no
  addon other than Auctionator may be needed at runtime or to build or test it (SimGear only for the optional score
  tests). `dev/harness_data.lua` checks the data.
- `RavenquillExpedition_CraftAdvisor/` is the Workshop's old folder, kept as a .toc with no files: it loads
  `RavenquillExpeditionCraftDB`, and the Workshop's `svFrom` takes that table over once (core `SetupDB`). Keep
  shipping it: a player whose first login after the rename comes later still needs it.
  `RavenquillExpedition_Workshop/dev/harness_handover.lua` checks the handover.
- Tests: `memcap bash scripts/run-tests.sh`. After a metric improves, run it with `RQ_UPDATE=1` to record the new
  baseline. Never re-record a `harness_compat.lua` golden to make a test pass: it guards wire bytes and
  SavedVariables. Fix bugs with a test that fails without the fix. `lua scripts/health.lua` lists hotspots.
- **No comments in the codebase**, anywhere (the scorecard enforces it). Use clear names instead.
- **No docs, license or notice files.** `README.md`, this file and `DESIGN.md` are the only prose.
- Shipped code is Lua 5.1 (the game); tests run on 5.4. No `//`, `goto`, bit operators, `table.unpack` in addons.
- A new file in a `.toc` (or a new addon folder) needs a full game restart, not just `/reload`.
- New modules: start from `templates/Module/`. Modules never call `SendAddonMessage`; they use `mod:NewChannel`
  (the core paces all modules together), with a test for what and how often they send.
- In-game checks: `bash scripts/dev-run.sh [tests]` queues in-game tests; ask the user to `/reload` twice (the run,
  then saving), then `bash scripts/devlog.sh --wait <id>` shows results and errors. Don't edit addon files while the
  user is logging in.
- Options go into the `/rq` overview, not chat commands. Player-facing text in English and German locale files.
- **Every UI looks and feels like Blizzard's own**: @DESIGN.md
