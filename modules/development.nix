# modules/development.nix
# Development tools: VS Code, Python, Rust (via rustup), TypeScript/Node,
# Docker, and general app-development utilities installed system-wide.
#
# Enable on a per-host basis via /etc/nixos/features.nix:
#   vexos.features.development.enable = true;
#
# Requires: modules/flatpak.nix and modules/flatpak-bundles.nix (vexos.flatpak.bundles,
# used for Craft Anything, which upstream ships only as a release-asset .flatpak).
{ config, lib, pkgs, ... }:
let
  cfg = config.vexos.features.development;
  craftAnything = pkgs.vexos.craft-apps.craft-anything;
in
{
  options.vexos.features.development.enable = lib.mkEnableOption "development tools (Docker, VSCodium, Python, Node, Rust via rustup, Go, Claude Code, Codex, opencode, T3 Code, Nix LSP)";

  config = lib.mkIf cfg.enable {
    # ── Flatpak ───────────────────────────────────────────────────────────────
    vexos.flatpak.extraApps = [
      "io.github.pol_rivero.github-desktop-plus"  # GitHub Desktop (community fork)
    ];

    vexos.flatpak.bundles = [
      { id = craftAnything.appId; inherit (craftAnything) version; src = craftAnything.bundle; }  # Craft Anything → Development folder
    ];

    # ── Docker ────────────────────────────────────────────────────────────────
    virtualisation.docker = {
      enable = true;
      package = pkgs.docker_29;
      autoPrune.enable = true; # weekly automatic cleanup of unused images/containers
    };

    # Add the primary user to the docker group so `docker` works without sudo.
    users.users.${config.vexos.user.name}.extraGroups = [ "docker" ];

    # ── GitHub CLI ────────────────────────────────────────────────────────────
    # Home Manager owns gh and its git credential helper, so the helper path in
    # ~/.config/git/config tracks the current gh (a hand-run `gh auth setup-git`
    # hardcodes a store path that vanishes after an update + GC).
    home-manager.users.${config.vexos.user.name}.programs.gh = {
      enable = true;
      gitCredentialHelper.enable = true;
      # HM writes gh/config.yml as a read-only symlink, so keep user settings here.
      settings.aliases.co = "pr checkout";
    };

    environment.systemPackages = [

      # ── Editor ────────────────────────────────────────────────────────────────
      # NOTE: vscode-fhs is managed by Home Manager in home-desktop.nix
      # (programs.vscode) so it lives in the user profile only, not system-wide.
      pkgs.vscodium-fhs # VSCodium (telemetry-free VS Code fork) in FHS sandbox — using stable until unstable cache catches up

      # ── Python ────────────────────────────────────────────────────────────────
      pkgs.python3 # CPython interpreter
      pkgs.uv # Fast Python package & project manager
      pkgs.ruff # Python linter & formatter

      # ── TypeScript / Node ─────────────────────────────────────────────────────
      pkgs.typescript # TypeScript compiler (tsc)
      pkgs.pnpm # Fast, disk-efficient Node package manager
      pkgs.bun # All-in-one JS/TS runtime & bundler

      # ── Containers ────────────────────────────────────────────────────────────
      pkgs.docker-compose # docker compose v2 plugin / standalone CLI

      # ── Flatpak development ───────────────────────────────────────────────────
      pkgs.flatpak-builder # Build Flatpak application bundles

      # ── General dev utilities ─────────────────────────────────────────────────
      pkgs.git-lfs # Git Large File Storage
      pkgs.jq # JSON processor / pretty-printer
      pkgs.yq-go # YAML / TOML / XML processor
      pkgs.pre-commit # Git hook framework
      pkgs.sqlite # Embedded SQL database + CLI
      pkgs.httpie # Human-friendly HTTP client
      pkgs.mkcert # Locally-trusted dev TLS certificates
      pkgs.gcc # C/C++ compiler (native modules; also the `cc` linker rustup toolchains need)

      # ── AI tooling ────────────────────────────────────────────────────────────
      # claude-code, codex and opencode (CLIs) are also installed by modules/ai.nix
      # when vexos.features.ai is on. Keep the two lists in step.
      # Agent skills for these CLIs are linked by modules/agent-skills.nix.
      pkgs.unstable.claude-code # Anthropic Claude CLI (unstable: releases land near-daily)
      pkgs.vexos.t3code # T3 Code GUI for coding agents (official AppImage; nixpkgs lags)
      pkgs.unstable.codex # OpenAI Codex CLI (unstable: stable lags far behind upstream)
      pkgs.vexos.chatgpt-desktop # ChatGPT desktop app incl. Codex (official .deb, unfree; not in nixpkgs)
      pkgs.vexos.photocraft-cli # PhotoCraft CLI; `photocraft-cli mcp` MCP server (release tarball; not in nixpkgs)
      pkgs.vexos.solidcraft-cli # SolidCraft CLI; `solidcraft-cli mcp` MCP server (release tarball; not in nixpkgs)
      # opencode: provider-agnostic coding agent (works with local models). T3 Code
      # drives the `opencode` CLI. From unstable: stable's opencode-desktop needs
      # electron 41, which nixpkgs marks insecure (EOL), and the CLI is a major behind.
      pkgs.unstable.opencode # opencode CLI / TUI
      pkgs.unstable.opencode-desktop # opencode desktop app
      # MCP server exposing NixOS/nixpkgs/home-manager option data to MCP-aware tools.
      # fastmcp 3.2.3's tests/server/providers/proxy/test_stateful_proxy_client.py fails in
      # the sandbox (anyio "exit a cancel scope" RuntimeError), which breaks the whole
      # system build. Skip that file until nixpkgs ships a fixed fastmcp, then drop the override.
      (pkgs.mcp-nixos.override {
        python3Packages = pkgs.python3Packages // {
          fastmcp = pkgs.python3Packages.fastmcp.overridePythonAttrs (o: {
            disabledTestPaths = (o.disabledTestPaths or [ ]) ++ [
              "tests/server/providers/proxy/test_stateful_proxy_client.py"
            ];
          });
        };
      })

      # ── Nix tooling ───────────────────────────────────────────────────────────
      pkgs.nil # Nix LSP server
      pkgs.nixpkgs-fmt # Nix code formatter
      pkgs.nix-output-monitor # Enhanced nix build output (nom)

      # ── Rust ──────────────────────────────────────────────────────────────────
      # The toolchain is managed by rustup (not nixpkgs), so `stable` tracks CI's
      # Rust and Clippy instead of lagging the nixpkgs release. Toolchains live in
      # ~/.rustup and are not part of the Nix closure.
      #
      #   Update stable (clippy, rustfmt, rust-analyzer, ...):
      #     rustup update stable
      #   First-time stable setup:
      #     rustup toolchain install stable --profile default -c clippy -c rustfmt
      #     rustup component add rust-analyzer       # else the rust-analyzer proxy recurses
      #     rustup target add wasm32-unknown-unknown # only for projects that need it
      #   MSRV checks (home-registry's rust-version):
      #     rustup toolchain install 1.88.0 --profile minimal
      #     cargo +1.88.0 check
      #
      # BREAKS AFTER GARBAGE COLLECTION: the nixpkgs rustup patches every
      # toolchain binary at install time to a store-path glibc interpreter. When a
      # system update and `nix-collect-garbage` remove that glibc, cargo/rustc fail
      # with "No such file or directory". `rustup update` and `install --force`
      # do NOT re-patch an up-to-date toolchain; it must be uninstalled and
      # reinstalled. `just rust-repair` does that for every broken toolchain and
      # keeps its components and targets.
      pkgs.rustup

      # ── Go ────────────────────────────────────────────────────────────────────
      pkgs.go # Go programming language

    ];
  };
}
