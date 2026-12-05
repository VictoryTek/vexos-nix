# grill-ui: upstream

- Source: https://github.com/VictoryTek/grill-ui
- Commit: `58ddd0b1b206ffc3c7a3eb6d1e72a6361f748d77` (2026-12-05)
- License: the UI under `ui/` is a lightly patched copy (patched by grill-ui, not here) of https://github.com/jasonku09/grill-with-ui at the commit in `ui/UPSTREAM_COMMIT` (MIT, Copyright (c) 2026 Jason Ku); the license text is in `ui/LICENSE.grill-with-ui`.
- Local changes: none. `SKILL.md` and `ui/` are byte-for-byte copies. Left out: `.github/`, `scripts/`, `test/`, `README.md` (upstream sync and test tooling).

`SKILL.md` loads the `grilling` and `domain-modeling` skills by name at run time, so both must stay in `files/agent-skills/`. It runs `node $SKILL/ui/server.mjs`, so Node 20+ must be on PATH (installed by `home-desktop.nix`; other roles have no Node). The server writes session state under `~/.grill-ui` (override with `GRILL_HOME`).

## Updating

Copy the same files from a fresh clone, read the diff, then update the commit above.
