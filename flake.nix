{
  description = "vexos-nix — Personal NixOS configuration";

  # Additive binary-cache config for flake-build operations that run before any
  # system config (and thus modules/nix-proxmox-cache.nix) has been applied —
  # the install / recovery path for a first `nixos-rebuild boot`. Lets that build
  # fetch prebuilt proxmox-ve closures instead of compiling the Perl tree from
  # source. `extra-` keys are additive. Nix applies flake nixConfig only after an
  # interactive y/N prompt, or when the caller passes --accept-flake-config (or
  # nix.conf has accept-flake-config = true); a non-interactive caller without
  # those ignores it with a warning and falls back to a source build — never a
  # hard failure. Post-install, modules/nix-proxmox-cache.nix makes this
  # unconditional on server + headless-server.
  nixConfig = {
    extra-substituters = [
      "https://cache.saumon.network/proxmox-nixos"
      # Noctalia — prebuilt shell closures. The noctalia input deliberately does
      # not follow this flake's nixpkgs (see inputs.noctalia), precisely so this
      # cache stays valid. Post-install this is made unconditional for the
      # desktop role by modules/nix-noctalia-cache.nix.
      "https://noctalia.cachix.org"
    ];
    extra-trusted-public-keys = [
      "proxmox-nixos:D9RYSWpQQC/msZUWphOY2I5RLH5Dd6yQcaHIuug7dWM="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # nixpkgs-unstable: supplies a small set of fast-moving packages via the
    # pkgs.unstable overlay (see unstableOverlayModule below). Current consumers:
    # home-desktop.nix (nodejs; vscode-fhs is present but disabled) and
    # modules/server/papermc.nix.
    # Do NOT add inputs.nixpkgs-unstable.follows = "nixpkgs" — that would
    # pin unstable to the stable revision, defeating its purpose.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    # home-manager: optional, for user-level dotfiles (future use)
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nix-community/impermanence: declarative persistence for tmpfs-rooted systems.
    # Used exclusively by the stateless role (configuration-stateless.nix).
    # Its own nixpkgs and home-manager pins follow ours (single copy in the lock).
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # disko: disk partitioning/formatting CLI. Used ONLY by
    # scripts/bare-metal-install.sh (fresh install of any role from the live
    # ISO), which runs it pinned to this lock file's revision via
    # `nix run --inputs-from`. No module from it is imported — the stateless
    # role's own subvolume layout is declared by modules/stateless-disk.nix;
    # every other role gets its fileSystems from a freshly generated
    # hardware-configuration.nix instead.
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # sops-nix: declarative encrypted secrets backend for server roles.
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Up — GTK4 + libadwaita system update GUI (all roles and variants).
    up = {
      url = "github:VictoryTek/Up";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # VexPortal — GTK4 + libadwaita GUI front end for this repo's justfile
    # (display-bearing roles only, same set as `up`).
    vexportal = {
      url = "github:VictoryTek/VexPortal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # VexTheater — GTK4 + libadwaita full-screen TV launcher that runs inside the
    # GNOME session (htpc role only; modules/htpc-theater.nix). Tracks main; the
    # lock file pins the revision and the daily flake-update job bumps it.
    vextheater = {
      url = "github:VictoryTek/VexTheater";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # proxmox-nixos: Proxmox VE hypervisor on NixOS. Used by modules/server/proxmox.nix.
    # Do NOT add inputs.proxmox-nixos.inputs.nixpkgs.follows = "nixpkgs" — the upstream
    # flake manages its own nixpkgs-stable pin; overriding it breaks package builds.
    proxmox-nixos.url = "github:SaumonNet/proxmox-nixos";

    # vexboard: VexOS Server dashboard (Rust + WASM). Used by modules/server/vexboard.nix.
    # Follows nixpkgs-unstable so it updates in sync with the outer flake's unstable pin
    # (same pattern as `up` following `nixpkgs`). Do NOT change follows to "nixpkgs"
    # (stable) — vexboard builds against nixos-unstable with rust-overlay and the stable
    # toolchain breaks the Rust/WASM build.
    vexboard = {
      url = "github:VictoryTek/vexboard";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # DankMaterialShell (DMS) — Quickshell + Go Wayland desktop shell (top bar,
    # control center, notification center, spotlight launcher, clipboard viewer,
    # process list, lock screen, OSDs, dynamic Material-You theming, tray).
    # Used by modules/hyprland-desktop.nix + home/dank-material-shell.nix,
    # desktop role only. Not in nixpkgs; the shell binary is built from source by
    # the flake's home/nixos modules (quickshell, dgop, matugen, cava, khal all
    # come from the nixpkgs 26.05 pin).
    #
    # Tracks the `stable` branch — the branch upstream designates for distro
    # packaging. The daily flake-update job still bumps it; pin to a release tag
    # (e.g. .../DankMaterialShell/v<x.y.z>) if an upstream change ever breaks the
    # shell or the greeter.
    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Noctalia — Wayland desktop shell (bar, dock, launcher, control center,
    # lock screen, OSDs, hot corners, Material-You theming). Replaces DMS as the
    # active Hyprland shell; see home/noctalia.nix. DMS stays installed but
    # disabled (home/dank-material-shell.nix) so a revert is a one-line change.
    #
    # Pinned to the v5.1.0 tag, not a branch: upstream has no `v5` branch (the
    # v5 line is `main`, v4 moved to `legacy-v4`), and a QML/C++ shell tracking
    # a moving branch can break the desktop on an unrelated `nix flake update`.
    # Bump this tag deliberately.
    #
    # DELIBERATE EXCEPTION — no `inputs.nixpkgs.follows` here, unlike dms above.
    # Overriding Noctalia's nixpkgs changes the derivation hash and causes a
    # total miss against the upstream Cachix cache (nixConfig above +
    # modules/nix-noctalia-cache.nix), forcing a full Qt/C++/Quickshell source
    # build. Upstream documents this directly:
    # docs/user/getting-started/nixos.mdx — "To use the binary cache, you have
    # to omit inputs.nixpkgs.follows". nixpkgs only carries noctalia-shell 4.7.5
    # (the v4 line), so there is no cached v5 route via our own pin either.
    # Same trade-off already accepted for proxmox-nixos and vexboard.
    noctalia = {
      url = "github:noctalia-dev/noctalia-shell/v5.1.0";
    };

    # vex-vpn — GTK4/libadwaita GUI + tray for the vexos-vpn PIA backend
    # (modules/vpn.nix). Installed only where vexos.features.vpn.enable is set
    # (always on stateless; opt-in on desktop/htpc). Not in nixpkgs or any binary cache, so it is
    # a cargo release build on first install — same class as `up`/`vexportal`.
    # Its own nixpkgs input is overridden so it builds against this flake's
    # 26.05 pin; crane (its only other input) has no inputs to follow.
    vex-vpn = {
      url = "github:victorytek/vex-vpn";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # gliff — remote desktop over SSH (VictoryTek fork, GNOME backend). NixOS
    # module installs gliff + gliff-server (programs.gliff); the feature toggle
    # lives in modules/gliff.nix. Not in nixpkgs or any binary cache, so it is a
    # cargo release build on first install — same class as vex-vpn.
    # Its own nixpkgs input is overridden so it builds against this flake's
    # 26.05 pin.
    gliff = {
      url = "github:VictoryTek/gliff";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # vexos-ai — the VexOS AI assistant (Claude Code launcher, skills,
    # agent deny policy). Install-only NixOS module (programs.vexos-ai); the
    # feature toggle lives in modules/ai.nix. Pure shell package, so it is cheap
    # to build.
    vexos-ai = {
      url = "github:VictoryTek/vexos-ai";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # skills — agent skills whose only home is that repo (land, grill-ui),
    # installed by modules/agent-skills.nix. A plain source tree, not a flake, so
    # it has no nixpkgs input to follow.
    skills = {
      url = "github:VictoryTek/skills";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, nixpkgs-unstable, home-manager, impermanence, sops-nix, up, ... }@inputs:
  let
    inherit (nixpkgs) lib;

    system = "x86_64-linux";

    # Dedicated pkgs instance for checks.gnome-boot (see there). nixosTest
    # supplies its own pkgs instance to the test VM; modules/nix.nix sets
    # nixpkgs.config.allowUnfree = true as a NixOS module option, which NixOS's
    # own module system rejects once pkgs is externally supplied with a
    # different config — building this up front with matching config avoids
    # that mismatch instead of fighting it from inside the test module.
    testPkgs = import nixpkgs { inherit system; config.allowUnfree = true; };

    # Inline NixOS module: exposes pkgs.unstable.* sourced from nixpkgs-unstable.
    # Used to pin a small set of fast-moving packages to latest (nodejs, papermc;
    # vscode-fhs when enabled).
    unstableOverlayModule = {
      nixpkgs.overlays = [
        (final: prev: {
          unstable = import nixpkgs-unstable {
            inherit (final) config;
            inherit (final.stdenv.hostPlatform) system;
          };
        })
      ];
    };

    # GUI update app — only for roles with a display (desktop, htpc, GUI server, stateless).
    upModule = { environment.systemPackages = [ up.packages.x86_64-linux.default ]; };

    # VexPortal GUI — same display-bearing roles as upModule. Installs the app,
    # polkit actions, D-Bus policy, and systemd unit; justfile path stays at the
    # module's default (/etc/nixos/justfile).
    vexportalModule = {
      imports = [ inputs.vexportal.nixosModules.default ];
      programs.vexportal.enable = true;
    };

    # VexTheater NixOS module (programs.vextheater options) — htpc role only. Only
    # the options are imported here; modules/htpc-theater.nix enables and configures
    # it (`imports` cannot reference the `inputs` module arg).
    vexTheaterModule = { imports = [ inputs.vextheater.nixosModules.default ]; };

    # vex-vpn GUI + tray NixOS module — desktop, htpc, stateless (the roles that
    # import modules/vpn.nix, which sets programs.vex-vpn.enable only when
    # vexos.features.vpn.enable is on). Imported here
    # rather than from modules/vpn.nix: `imports` cannot reference the `inputs`
    # module arg, and the /etc/nixos wrapper flake does not pass it as a
    # specialArg for every role (infinite recursion on `inputs`).
    vexVpnModule = { imports = [ inputs.vex-vpn.nixosModules.default ]; };

    # gliff NixOS module (programs.gliff options) — desktop, htpc, server, vanilla
    # (the roles that import modules/gliff.nix, which sets programs.gliff.enable
    # only when vexos.features.gliff.enable is on). Imported here for the same
    # reason as vexVpnModule: `imports` cannot reference the `inputs` module arg.
    gliffModule = { imports = [ inputs.gliff.nixosModules.default ]; };

    # vexos-ai NixOS module — desktop, htpc, server (the roles that import
    # modules/ai.nix, which sets programs.vexos-ai.enable only when
    # vexos.features.ai.enable is on). Imported here for the same reason as
    # vexVpnModule: `imports` cannot reference the `inputs` module arg.
    vexosAiModule = { imports = [ inputs.vexos-ai.nixosModules.default ]; };

    # Hands the `skills` input to modules/agent-skills.nix — desktop, htpc, server,
    # vanilla (the roles that import it). Set from here for the same reason as
    # vexVpnModule: the /etc/nixos wrapper does not pass `inputs` to every role.
    agentSkillsModule = { vexos.agentSkills.upstream = inputs.skills; };

    # Proxmox VE overlay — exposes pkgs.proxmox-ve (and related Proxmox packages).
    # Required by services.proxmox-ve.package (lazy default in the proxmox NixOS module).
    # The proxmox NixOS module does NOT auto-apply its own overlay; this must be
    # done explicitly. Scoped to server / headless-server roles only.
    proxmoxOverlayModule = {
      nixpkgs.overlays = [ inputs.proxmox-nixos.overlays.${system} ];
    };

    # Custom in-tree packages — exposes pkgs.vexos.* via pkgs/default.nix.
    # Applied to every role so any host can opt in to vexos.cockpit-navigator,
    # vexos.cockpit-zfs (Phase B), etc., simply by enabling the matching
    # vexos.server.cockpit.<plugin>.enable option.
    customPkgsOverlayModule = {
      nixpkgs.overlays = [ (import ./pkgs) ];
    };

    # ── Impure /etc/nixos/* host-file checks — mkHost-only, see roles.hostLocalModules ──
    # These three all read the *builder machine's* /etc/nixos at flake-eval time, which
    # is only meaningful when `nix` runs directly on the target host — true for `mkHost`
    # (real deployment from a plain repo checkout, see justfile:_resolve-flake-dir
    # falling back to $HOME/Projects/vexos-nix) but NOT for `mkBaseModule`
    # (nixosModules.*Base), whose actual consumer — template/etc-nixos-flake.nix — does
    # this exact same check itself with its own relative paths (./server-services.nix
    # etc., unambiguous since that file always lives at /etc/nixos/flake.nix). Baking
    # these into nixosModules.*Base too would be redundant (silently deduped by the
    # module system on a real host) and would make that module's own evaluation
    # dependent on ambient builder-machine state for no reason — see roles table below.

    # Optional opt-in services module loaded from the host's /etc/nixos.
    # Empty list when the file is absent so server/headless-server outputs stay
    # buildable on machines that haven't deployed server-services.nix yet.
    serverServicesModule =
      let path = /etc/nixos/server-services.nix;
      in if builtins.pathExists path then [ path ] else [];

    # Optional generated storage config, written by the storage recipes. Two
    # independently-owned files so local and remote configs never clobber each
    # other: storage-pool.nix (mergerfs branches + SnapRAID parity + backend,
    # from `just mergerfs-pool create`, server-only) and storage-remote.nix
    # (remote NFS/CIFS mounts, from `just remote-storage attach`, universal —
    # see storageRemoteModule below). Absent files ⇒ empty list, so outputs stay
    # buildable on hosts that never created a pool — same pattern as
    # serverServicesModule.
    storagePoolModule =
      let p = /etc/nixos/storage-pool.nix; in if builtins.pathExists p then [ p ] else [];

    # storage-remote.nix (remote NFS/CIFS mounts, from `just remote-storage attach`).
    # Split out from storagePoolModule because the remote-mount module is now
    # universal (modules/storage-remote.nix) — attached to desktop/htpc as well
    # as server/headless-server. Absent file ⇒ empty list.
    storageRemoteModule =
      let p = /etc/nixos/storage-remote.nix; in if builtins.pathExists p then [ p ] else [];

    # Optional per-host feature toggles for the desktop role.
    # Empty list when absent so desktop outputs stay buildable on machines that
    # haven't run `just feature enable` yet.
    featuresModule =
      let path = /etc/nixos/features.nix;
      in if builtins.pathExists path then [ path ] else [];

    # Optional VM guest platform selector for the stateless role.
    # Written by bare-metal-install.sh / migrate-to-stateless.sh for VirtualBox
    # guests (QEMU is the vexos.vm.platform default and needs no file). A
    # dedicated file rather than features.nix keeps the stateless role isolated
    # from the desktop feature-toggle options, which it does not declare.
    #
    # NOTE: only wired into roles.stateless below, same as
    # statelessUserOverrideModule — unlike template/etc-nixos-flake.nix (the
    # wrapper bare-metal-install.sh's own output uses), which now wires
    # vm-platform.nix into every role uniformly (vexos.vm.platform is declared
    # by modules/gpu/vm-guest-additions.nix, reachable from any role's `vm`
    # variant — headless-server and vanilla included). This mkHost path is for
    # a direct-checkout deployment (not what bare-metal-install.sh produces),
    # so the same gap exists here for headless-server/vanilla; flagged, not
    # fixed as part of the live-ISO install overhaul.
    statelessVmPlatformModule =
      let path = /etc/nixos/vm-platform.nix;
      in if builtins.pathExists path then [ path ] else [];

    # Optional per-machine user override for the stateless role.
    # Written by bare-metal-install.sh / migrate-to-stateless.sh at install time.
    # Without this file the compiled-in default is a locked account
    # (hashedPassword = "!") — the setup scripts must run before first use.
    statelessUserOverrideModule =
      let path = /etc/nixos/stateless-user-override.nix;
      in if builtins.pathExists path then [ path ] else [];

    # Overlay modules shared by every non-vanilla role (unstable channel + custom pkgs).
    commonBase = [ unstableOverlayModule customPkgsOverlayModule ];

    # Proxmox overlay + NixOS module shared by server and headless-server roles.
    proxmoxBase = [ proxmoxOverlayModule inputs.proxmox-nixos.nixosModules.proxmox-ve ];

    # VexBoard overlay + NixOS module — server and headless-server roles.
    # The overlay exposes pkgs.vexboard (required by the upstream NixOS module's
    # default package option). Both server and headless-server import
    # modules/server/default.nix which includes modules/server/vexboard.nix;
    # the NixOS module must be in scope for services.vexboard to be a valid option.
    vexboardBase = [
      {
        nixpkgs.overlays = [
          inputs.vexboard.overlays.default
          # trunk's libdeflate-sys 1.23.1 uses the `no-evex512` target attribute,
          # which GCC 16 rejects. Build trunk's C code with clang until nixpkgs
          # ships a fixed trunk, then drop this override.
          # nixpkgs-unstable's cargo-setup-hook exports
          # LIBSQLITE3_SYS_USE_PKG_CONFIG=1 for every Rust build, which makes
          # libsqlite3-sys link the system libsqlite3 even though sqlx uses the
          # bundled one (vexboard's own pinned nixpkgs predates the hook). Opt
          # vexboard out so the bundled SQLite is used. Drop once vexboard sets
          # this itself.
          (final: prev: {
            vexboard = (prev.vexboard.override {
              trunk = final.unstable.trunk.overrideAttrs (o: {
                nativeBuildInputs = o.nativeBuildInputs ++ [ final.unstable.clang ];
                env.CC_x86_64_unknown_linux_gnu = "clang";
              });
            }).overrideAttrs (_: {
              dontCargoUseSystemLibs = true;
            });
          })
        ];
      }
      inputs.vexboard.nixosModules.vexboard
    ];

    # sops-nix module shared by server and headless-server roles.
    sopsBase = [ sops-nix.nixosModules.sops ];

    # DankMaterialShell NixOS module — desktop role only. DMS ships no overlays,
    # so (unlike vexboardBase) there is no nixpkgs.overlays entry;
    # modules reference pkgs.quickshell / pkgs.dgop from nixpkgs directly and the
    # shell binary comes from the flake module defaults (dmsPkgs specialArg,
    # supplied by the module wrappers below).
    #
    #   • dank-material-shell — declares the NixOS-side programs.dank-material-shell
    #     option tree. Installs nothing: its config is guarded by
    #     programs.dank-material-shell.enable, which this repo sets only via the
    #     Home Manager module (home/dank-material-shell.nix, currently
    #     enable = false — Noctalia is the active shell), itself gated on
    #     vexos.desktop.environment == "hyprland".
    #
    # The DMS greeter module is intentionally NOT included — the login greeter
    # is GDM (modules/hyprland-greeter.nix, services.displayManager.gdm from
    # nixpkgs directly, no flake input needed).
    #
    # GNOME and COSMIC desktop hosts are therefore unaffected and nothing DMS is
    # ever built for them.
    dmsBase = [
      inputs.dms.nixosModules.dank-material-shell
    ];

    # Single source of truth for per-role wiring. Consumed by `mkHost` (per-host
    # nixosConfigurations) AND by `mkBaseModule` (the nixosModules.*Base exports
    # that template/etc-nixos-flake.nix imports). Keeping both pathways derived
    # from this same table is what prevents the historical drift between
    # commonModules and nixosModules.base.
    #
    # extraModules       — shared, pure modules included by BOTH mkHost and
    #                       mkBaseModule (e.g. impermanence).
    # hostLocalModules   — impure /etc/nixos/* file checks. Included by mkHost only
    #                       (real deployment from a repo checkout runs directly on the
    #                       target host, so this is legitimate there); deliberately
    #                       NOT included by mkBaseModule, since template/etc-nixos-flake.nix
    #                       — the actual consumer of nixosModules.*Base — already
    #                       performs the equivalent check itself. See the comment above
    #                       serverServicesModule/featuresModule/statelessUserOverrideModule.
    roles = {
      desktop = {
        homeFile         = ./home-desktop.nix;
        baseModules      = commonBase ++ [ upModule vexportalModule vexVpnModule vexosAiModule gliffModule agentSkillsModule ] ++ dmsBase;
        extraModules     = [];
        hostLocalModules = featuresModule ++ storageRemoteModule;
      };
      htpc = {
        homeFile         = ./home-htpc.nix;
        baseModules      = commonBase ++ [ upModule vexportalModule vexVpnModule vexosAiModule vexTheaterModule gliffModule agentSkillsModule ];
        extraModules     = [];
        hostLocalModules = featuresModule ++ storageRemoteModule;
      };
      stateless = {
        homeFile         = ./home-stateless.nix;
        baseModules      = commonBase ++ [ upModule vexportalModule vexVpnModule ];
        extraModules     = [ impermanence.nixosModules.impermanence ];
        hostLocalModules = statelessUserOverrideModule ++ statelessVmPlatformModule;
      };
      server = {
        homeFile         = ./home-server.nix;
        # upModule: server has a display — GUI update app is included.
        # proxmoxBase: overlay + NixOS module imported here (not in
        # modules/server/proxmox.nix) to avoid infinite recursion — `imports`
        # cannot safely reference _module.args.
        # vexboardBase: overlay + NixOS module for the default server dashboard.
        baseModules      = commonBase ++ [ upModule vexportalModule vexosAiModule gliffModule agentSkillsModule ] ++ proxmoxBase ++ sopsBase ++ vexboardBase;
        extraModules     = [];
        hostLocalModules = serverServicesModule ++ featuresModule ++ storagePoolModule ++ storageRemoteModule;
      };
      headless-server = {
        homeFile         = ./home-headless-server.nix;
        # No upModule — headless servers have no display, so the GUI update
        # app is intentionally omitted.
        # proxmoxBase: overlay + NixOS module imported here to avoid infinite
        # recursion (same reason as server above).
        # vexboardBase: modules/server/vexboard.nix is imported by both server and
        # headless-server (via modules/server/default.nix). Including vexboardBase
        # here ensures services.vexboard option exists so the wrapper evaluates
        # cleanly even when disabled. Not enabled by default (no mkDefault in
        # configuration-headless-server.nix) — users can opt in via server-services.nix.
        baseModules      = commonBase ++ proxmoxBase ++ sopsBase ++ vexboardBase;
        extraModules     = [];
        hostLocalModules = serverServicesModule ++ storagePoolModule ++ storageRemoteModule;
      };
      vanilla = {
        homeFile         = ./home-vanilla.nix;
        baseModules      = [ gliffModule agentSkillsModule ];
        extraModules     = [];
        # Optional feature toggles (gaming, development, print3d, virtualization,
        # gliff) are available on vanilla too — same /etc/nixos/features.nix
        # mechanism as desktop/server/htpc. Empty list when absent so vanilla
        # outputs stay buildable on machines that haven't run `just feature enable`.
        hostLocalModules = featuresModule;
      };
    };

    # Home Manager wiring shared by every role. The only thing that varies
    # between roles is which home-*.nix file feeds the primary user.
    mkHomeManagerModule = homeFile: { config, ... }: {
      imports = [ home-manager.nixosModules.home-manager ];
      home-manager = {
        useGlobalPkgs    = true;  # share nixpkgs instance (+ overlays) with the system
        useUserPackages  = true;  # install user packages into /etc/profiles instead of ~/.nix-profile
        extraSpecialArgs = { inherit inputs; userName = config.vexos.user.name; };
        users.${config.vexos.user.name} = import homeFile;
        # Prevents activation abort when managed files (e.g. ~/.bashrc) already
        # exist as regular files on the host. Conflicting files are renamed to
        # *.backup instead of causing checkLinkTargets to exit non-zero.
        backupFileExtension = "backup";
      };
    };

    # Build a complete NixOS system for a (role, gpu, optional nvidiaVariant)
    # tuple. Module list ordering is preserved exactly to match the legacy
    # hand-written nixosConfigurations entries:
    #   1. /etc/nixos/hardware-configuration.nix   (host-specific)
    #   2. role.baseModules                        (overlay, upModule, proxmox …)
    #   3. home-manager wiring                     (per-role homeFile)
    #   4. role.extraModules + role.hostLocalModules (impermanence / serverServicesModule)
    #   5. ./hosts/<role>-<gpu>.nix                (host file)
    #   6. legacyExtra                             (gpu/nvidia.nix + { vexos.gpu.nvidiaDriverVariant = …; })
    mkHost = { name, role, gpu, nvidiaVariant ? null }:
      let
        r           = roles.${role};
        hostFile    = ./hosts + "/${role}-${gpu}.nix";
        # legacyExtra imports gpu/nvidia.nix itself because hosts/vanilla-nvidia.nix
        # (nouveau baseline) does not — the legacy variant needs the module that
        # declares vexos.gpu.nvidiaDriverVariant and enables the proprietary driver.
        # For the other roles the host file already imports the same path; the
        # module system deduplicates path imports, so this is a no-op there.
        # legacy_580 tracks the role's normal kernel — its 580.x closed modules
        # build on Linux 7.2 unpatched, so no kernel pin.
        legacyExtra = lib.optional (nvidiaVariant != null) {
          imports = [ ./modules/gpu/nvidia.nix ];
          vexos.gpu.nvidiaDriverVariant = nvidiaVariant;
        };

        # Variant stamp: identifies the active build variant in /etc/nixos/vexos-variant.
        # Non-stateless: use standard environment.etc (file managed by NixOS etc activation).
        # Stateless: use vexos.variant option which feeds a persistent-aware activation
        # script in modules/impermanence.nix (bypasses tmpfs/bind-mount timing race).
        variantModule =
          if role == "stateless"
          then { vexos.variant = name; }
          else { environment.etc."nixos/vexos-variant".text = "${name}\n"; };
      in
      nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };
        modules =
          [ { nixpkgs.hostPlatform = system; } ]
          ++ [ /etc/nixos/hardware-configuration.nix ]
          ++ r.baseModules
          ++ [ (mkHomeManagerModule r.homeFile) ]
          ++ r.extraModules
          ++ r.hostLocalModules
          ++ [ hostFile ]
          ++ legacyExtra
          ++ [ variantModule ];
      };

    # ── Host descriptor table — single source of truth for which systems exist ──
    # 30 outputs total: 25 role/GPU variants + 5 vanilla role variants.
    # Output names use the no-underscore "legacy580" suffix; the option value
    # uses the underscored form "legacy_580".
    hostList = [
      # Desktop
      { name = "vexos-desktop-amd";              role = "desktop";         gpu = "amd"; }
      { name = "vexos-desktop-nvidia";           role = "desktop";         gpu = "nvidia"; }
      { name = "vexos-desktop-nvidia-legacy580"; role = "desktop";         gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-desktop-intel";            role = "desktop";         gpu = "intel"; }
      { name = "vexos-desktop-vm";               role = "desktop";         gpu = "vm"; }

      # Stateless
      { name = "vexos-stateless-amd";              role = "stateless";     gpu = "amd"; }
      { name = "vexos-stateless-nvidia";           role = "stateless";     gpu = "nvidia"; }
      { name = "vexos-stateless-nvidia-legacy580"; role = "stateless";     gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-stateless-intel";            role = "stateless";     gpu = "intel"; }
      { name = "vexos-stateless-vm";               role = "stateless";     gpu = "vm"; }

      # GUI Server
      { name = "vexos-server-amd";              role = "server";           gpu = "amd"; }
      { name = "vexos-server-nvidia";           role = "server";           gpu = "nvidia"; }
      { name = "vexos-server-nvidia-legacy580"; role = "server";           gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-server-intel";            role = "server";           gpu = "intel"; }
      { name = "vexos-server-vm";               role = "server";           gpu = "vm"; }

      # Headless Server
      { name = "vexos-headless-server-amd";              role = "headless-server"; gpu = "amd"; }
      { name = "vexos-headless-server-nvidia";           role = "headless-server"; gpu = "nvidia"; }
      { name = "vexos-headless-server-nvidia-legacy580"; role = "headless-server"; gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-headless-server-intel";            role = "headless-server"; gpu = "intel"; }
      { name = "vexos-headless-server-vm";               role = "headless-server"; gpu = "vm"; }

      # HTPC
      { name = "vexos-htpc-amd";              role = "htpc";               gpu = "amd"; }
      { name = "vexos-htpc-nvidia";           role = "htpc";               gpu = "nvidia"; }
      { name = "vexos-htpc-nvidia-legacy580"; role = "htpc";               gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-htpc-intel";            role = "htpc";               gpu = "intel"; }
      { name = "vexos-htpc-vm";               role = "htpc";               gpu = "vm"; }
      # Vanilla (stock NixOS baseline)
      { name = "vexos-vanilla-amd";              role = "vanilla"; gpu = "amd"; }
      { name = "vexos-vanilla-nvidia";           role = "vanilla"; gpu = "nvidia"; }
      { name = "vexos-vanilla-nvidia-legacy580"; role = "vanilla"; gpu = "nvidia"; nvidiaVariant = "legacy_580"; }
      { name = "vexos-vanilla-intel";            role = "vanilla"; gpu = "intel"; }
      { name = "vexos-vanilla-vm";               role = "vanilla"; gpu = "vm"; }
    ];

    # Build a nixosModules.*Base export from the same per-role wiring table.
    # Reuses roles.${role}.baseModules directly (the same set mkHost draws from),
    # so overlay/upModule/proxmox/sops/vexboard membership can never drift between
    # the two — see the `roles` table's own comment above. The only intentional
    # divergences from `mkHost` are:
    #   • imports the role's configuration-*.nix (not a ./hosts/<role>-<gpu>.nix
    #     host file) — these *Base modules are consumed by the thin wrapper at
    #     /etc/nixos/flake.nix on each host, which provides the per-host bits.
    #   • does NOT import /etc/nixos/hardware-configuration.nix — that's already
    #     handled by the consumer flake.
    mkBaseModule = role: configFile: { config, ... }: {
      imports =
        [ home-manager.nixosModules.home-manager configFile ]
        ++ roles.${role}.baseModules
        ++ roles.${role}.extraModules;
      home-manager = {
        useGlobalPkgs    = true;
        useUserPackages  = true;
        extraSpecialArgs = { inherit inputs; userName = config.vexos.user.name; };
        users.${config.vexos.user.name} = import roles.${role}.homeFile;
        # Drift fix: previously absent on `nixosModules.base` only. This is an
        # additive default — consumers of these *Base modules don't override it.
        backupFileExtension = "backup";
      };
    };
  in
  {
    # ── nixosConfigurations — generated from hostList via mkHost ─────────────
    # 30 outputs. To add/remove a system, edit `hostList` above; nothing else.
    nixosConfigurations = lib.listToAttrs (map (h: {
      name  = h.name;
      value = mkHost {
        inherit (h) name role gpu;
        nvidiaVariant = h.nvidiaVariant or null;
      };
    }) hostList);

    # ── Custom kernel package outputs ────────────────────────────────────────
    # Exposes every entry of pkgs/kernels/ as packages.<system>.kernel-<name>,
    # so the kernel-builder service can build one by name:
    #   nix build path:/etc/nixos#kernel-ogc
    #
    # Built from the same overlay set (commonBase) that every nixosConfiguration
    # uses, so the derivation is identical to the one a desktop asks for — which
    # is what makes the Harmonia cache hit instead of the client compiling
    # locally. modules/server/kernel-builder.nix consumes these.
    packages.${system} =
      let
        kernelPkgs = import nixpkgs {
          inherit system;
          overlays = [ (import ./pkgs) ];
          config.allowUnfree = true;
        };
      in
      lib.mapAttrs' (n: v: lib.nameValuePair "kernel-${n}" v) kernelPkgs.vexos.kernels
      // {
        # Host-file maintenance tool. Deliberately built here rather than in
        # pkgs/default.nix: it bakes in the server service names, and deriving
        # those inside the overlay would make the overlay's own `final`
        # reachable from the evaluation that reads them. Kept out of the
        # overlay, no nixosConfiguration ever evaluates it.
        vexos-prune-services = kernelPkgs.callPackage ./pkgs/vexos-prune-services {
          serviceNames = import ./lib/server-service-names.nix {
            inherit lib;
            pkgs = kernelPkgs;
          };
        };
      };

    # ── Flake apps ───────────────────────────────────────────────────────────
    # prune-services is exposed as an app so a host can run it with no rebuild:
    #   nix run github:VictoryTek/vexos-nix#prune-services -- --apply
    # vexos-update invokes this same app at the locked revision before its
    # dry-build, so the logic is never the stale copy installed on the host.
    apps.${system}.prune-services = {
      type = "app";
      program = "${self.packages.${system}.vexos-prune-services}/bin/vexos-prune-services";
    };

    # ── NixOS modules (consumed by /etc/nixos/flake.nix on the host) ─────────
    # The thin wrapper at /etc/nixos/flake.nix imports these instead of
    # building directly from the repo, so hardware-configuration.nix never
    # needs to leave /etc/nixos.
    nixosModules = {
      # Full stack: desktop + gaming + audio + performance + controllers + network + flatpak
      base               = mkBaseModule "desktop"         ./configuration-desktop.nix;

      # HTPC stack: media-centre focused, no gaming/development/virtualization.
      htpcBase           = mkBaseModule "htpc"            ./configuration-htpc.nix;

      # Server stack: GUI server, no gaming/development/virtualization.
      serverBase         = mkBaseModule "server"          ./configuration-server.nix;

      # Headless server stack: no GUI, no audio, no Flatpak.
      # Suitable for production servers accessed via SSH.
      headlessServerBase = mkBaseModule "headless-server" ./configuration-headless-server.nix;

      # Vanilla stack: stock NixOS baseline. No desktop, no custom GPU,
      # no performance tuning. Suitable for system restore or fresh start.
      vanillaBase = mkBaseModule "vanilla" ./configuration-vanilla.nix;

      # Stateless stack: minimal, without gaming/development/virtualization/asus.
      # Suitable for a clean daily-driver focused on stateless and basic productivity.
      # Adds the disko module + default disk on top of the shared mkBaseModule output.
      statelessBase = { lib, ... }: {
        imports = [
          (mkBaseModule "stateless" ./configuration-stateless.nix)
          ./modules/stateless-disk.nix
        ];
        vexos.stateless.disk = {
          enable = true;
          device = lib.mkDefault "/dev/nvme0n1";
        };
      };

      # Guard: disable VirtualBox guest additions on all bare-metal variants.
      # hardware-configuration.nix generated inside a VirtualBox VM sets
      # virtualisation.virtualbox.guest.enable = true; lib.mkForce false here
      # ensures that value can never survive into a non-VM build, preventing
      # VirtualBox-GuestAdditions from attempting to compile against a kernel
      # that has removed the required DRM symbols (Linux 6.12+).
      gpuAmd = { ... }: {
        imports = [ ./modules/gpu/amd.nix ];
      };
      gpuNvidia = { ... }: {
        imports = [ ./modules/gpu/nvidia.nix ];
      };
      gpuIntel = { ... }: {
        imports = [ ./modules/gpu/intel.nix ];
      };

      # Headless server GPU modules: compute/VA-API without early KMS / display init.
      gpuAmdHeadless = { ... }: {
        imports = [ ./modules/gpu/amd-headless.nix ];
      };
      gpuNvidiaHeadless = { ... }: {
        imports = [ ./modules/gpu/nvidia-headless.nix ];
      };
      gpuIntelHeadless = { ... }: {
        imports = [ ./modules/gpu/intel-headless.nix ];
      };
      gpuVm = { ... }: {
        imports = [ ./modules/gpu/vm.nix ];
      };
      # Vanilla VM: same guest additions as gpuVm but without vexos.btrfs /
      # vexos.swap option references — those options are declared in
      # modules/system.nix which the vanilla role does not import.
      gpuVanillaVm = { ... }: {
        imports = [ ./modules/gpu/vanilla-vm.nix ];
      };
      statelessGpuVm = { lib, ... }: {
        imports = [ ./modules/gpu/vm.nix ];
        vexos.stateless.disk.device = lib.mkForce "/dev/vda";
      };
      asus = ./modules/asus-opt.nix;
    };

    # ── Checks — invoked individually, never via `nix flake check` ──────────
    # (see FORBIDDEN COMMANDS in CLAUDE.md — that would evaluate/build every
    # check for every one of the 30 nixosConfigurations in parallel).
    # Run with: nix build .#checks.x86_64-linux.gnome-boot
    checks.${system}.gnome-boot = testPkgs.testers.nixosTest {
      name = "gnome-boot";

      # Reuses vexos-desktop-vm's exact module composition (mkHost, above),
      # minus /etc/nixos/hardware-configuration.nix — that's host-specific
      # and impure; nixosTest supplies its own QEMU-appropriate virtual
      # hardware automatically, same as every other NixOS test.
      nodes.machine = {
        imports =
          roles.desktop.baseModules
          ++ [ (mkHomeManagerModule roles.desktop.homeFile) ]
          ++ roles.desktop.extraModules
          ++ roles.desktop.hostLocalModules
          ++ [ ./hosts/desktop-vm.nix ];

        # modules/network.nix sets networking.hostName via lib.mkDefault, which
        # conflicts with the testing framework's own same-priority default —
        # force it so evaluation doesn't have to pick a winner between two
        # equal-priority mkDefaults.
        networking.hostName = lib.mkForce "gnome-boot-test";

        # nixosTest supplies its own externally-created pkgs instance, and
        # NixOS unconditionally forbids setting any nixpkgs.config.* option
        # once that's the case (regardless of whether the value matches) —
        # modules/nix.nix sets nixpkgs.config.allowUnfree = true, so force it
        # empty for this test only. Safe here: the VM path never needs an
        # unfree package (no NVIDIA driver, and hosts/desktop-vm.nix already
        # force-disables Steam).
        nixpkgs.config = lib.mkForce { };
      };

      testScript = { nodes, ... }:
        let
          user = nodes.machine.config.users.users.${nodes.machine.config.vexos.user.name};
          uid = toString user.uid;
        in ''
          machine.start()
          machine.wait_for_unit("multi-user.target")
          machine.wait_for_unit("display-manager.service")
          machine.wait_for_unit("graphical.target")

          # A GNOME/mutter regression that produces a black screen still
          # often leaves display-manager.service/graphical.target reporting
          # "active" — the Wayland socket only appears once a real
          # compositor session is actually running, so that's the
          # meaningful signal for this specific regression class.
          machine.wait_for_file("/run/user/${uid}/wayland-0", timeout=180)
          machine.succeed("pgrep -f gnome-shell")
        '';
    };
  };
}
