# AGENTS.md
**vexos-nix** — Personal NixOS system configuration (Nix flake, one `nixosConfiguration` per role and GPU variant). Languages: Nix, Bash. Frameworks: NixOS, nixpkgs (stable + unstable overlay), home-manager, impermanence, disko, sops-nix. Package manager(s): Nix (flakes, `flake.lock`).

## Commands

Build:
- `sudo nixos-rebuild dry-build --flake .#vexos-<role>-<gpu>` (outputs are listed in `hostList` in `flake.nix`)
- `nix eval --impure ".#nixosConfigurations.<config>.config.system.build.toplevel.drvPath"` (full evaluation without building; what CI runs per config)
- Validate by area touched (dry-build each): changes under `modules/`, `hosts/` or `configuration-*.nix` → `vexos-desktop-amd`, `vexos-desktop-nvidia`, `vexos-desktop-vm`; plus `vexos-server-amd` and `vexos-headless-server-amd` when `modules/server/` or those roles change; plus `vexos-stateless-amd` and `vexos-htpc-amd` when those roles change

Test:
- `nix flake show --impure` (flake structure check, low RAM)

Preflight (final gate): `bash scripts/preflight.sh`
Fast verify (also run by the Stop hook): `nix flake show --impure`

## Repository

- Key directories:
  - `.` — `flake.nix` (`hostList` → `mkHost`), `configuration-<role>.nix`, `home-<role>.nix`
  - `hosts/` — per-output host configs `<role>-<gpu>.nix`
  - `modules/` — universal base modules and role/feature additions; `modules/gpu/` per GPU; `modules/server/` one file per service
  - `home/` — shared home-manager modules; `pkgs/` — custom packages; `lib/` — shared Nix helpers
  - `just/` — justfile recipes (`*.just`) and `lib.sh`, imported by the root `justfile`
  - `scripts/` — install, storage and migration scripts, plus `preflight.sh`
- Architecture: Thin flake; host-generated `/etc/nixos/hardware-configuration.nix` is imported by reference. Modules follow "common base + role additions": `modules/<subsystem>.nix` applies to every role that imports it, `modules/<subsystem>-<qualifier>.nix` holds role/feature additions, and each `configuration-<role>.nix` expresses its role entirely through its import list.
- Constraints:
  - CI: GitHub Actions (`ubuntu-latest`); `.github/workflows/ci.yml` runs static checks, then evaluates every config in 6 parallel groups (one per role) with a stub `hardware-configuration.nix`
  - OS requirements: Linux with Nix. `nixos-rebuild dry-build` needs `/etc/nixos/vexos-variant` and `/etc/nixos/hardware-configuration.nix` on the machine. On a Windows checkout, run Nix through WSL.
  - Build layout: Validate per target, never all outputs at once (see Forbidden commands). Untracked new files are invisible to a `git+file` flake ref; evaluate with `path:.#...` before they are staged.
  - `hardware-configuration.nix` is generated per host and must never be committed
  - Do not add `lib.mkIf` guards that gate shared-module content by role, display, or gaming flag; create a `modules/<subsystem>-<qualifier>.nix` file instead. `lib.mkIf` on an option the same module declares (e.g. `vexos.btrfs.enable`) is fine.
  - `system.stateVersion` in `configuration-*.nix` must never change
  - New flake inputs set `inputs.nixpkgs.follows = "nixpkgs"` unless a comment in `flake.nix` justifies the exception
  - Keep the inline `unstableOverlayModule` (`pkgs.unstable.*`); never make `nixpkgs-unstable` follow `nixpkgs`
  - Recipe names and parameter order in `just/` are a contract with VexPortal (`just --dump`); recipes may run with stdin closed (no terminal)
  - Server modules (`modules/server/`): no plaintext credential assignments, no hardcoded secrets, no world-writable files

## Forbidden commands

Never run these. Settings block them where possible.

- `nix flake check` (any form, any flags) — reason: evaluates every `nixosConfigurations` output in parallel and exhausts RAM on any single machine. Use instead: `nix flake show --impure` plus per-target `nix eval --impure ...drvPath` or `sudo nixos-rebuild dry-build`
- `nixos-rebuild switch` (with or without `sudo`) — reason: applies the configuration to the live system; user-initiated only. Use instead: `sudo nixos-rebuild dry-build --flake .#vexos-<role>-<gpu>`
- `nixos-rebuild boot` (with or without `sudo`) — reason: schedules activation on next boot; user-initiated only. Use instead: `sudo nixos-rebuild dry-build --flake .#vexos-<role>-<gpu>`

## How to work

State the task's tier in one line before starting. If it fits two, use the larger.

- **Tier 1 — ask or explore** (questions, reading code, anything that changes no files): just answer.
- **Tier 2 — standard change** (bug fix, small feature, config or docs change, tests; a few files, no new dependency, no change to a public interface, schema, or build/CI config).
- **Tier 3 — major change** (new dependency; many files or modules; public interface, schema, or migration; security-sensitive code; build, CI, or deploy config; hard to reverse): plan mode, and **wait for approval** before editing.

For Tier 2 and 3, and whenever a workflow skill runs, load the `land` skill before the first edit: it holds the steps, the git and GitHub rules, review, merging, and commit text. If it is not installed, say so and stop at an open pull request. The user can ask for more or less process ("just do it", "full process"); forbidden commands, verification, review, and the merge rules still apply.

The git guard hook is for accidents: add no rules or parsing to it for contrived bypasses.

Merge policy: ask before merging, then merge when the `land` skill's merge rules hold. To make a human click merge instead, change this line to "Merge policy: stop at an open pull request."

## Agent skills

### Issue tracker

Issues are tracked in this repo's GitHub Issues, through the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
