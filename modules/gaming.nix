# modules/gaming.nix
# Gaming stack: Steam, Proton, MangoHud, Gamescope, GameMode,
# Wine/Proton tooling, Distrobox, Lutris, ProtonPlus, PrismLauncher.
#
# Enable on a per-host basis via /etc/nixos/features.nix:
#   vexos.features.gaming.enable = true;
# Bundled: gpu-gaming.nix (32-bit libs, shader cache) and system-gaming.nix
# (kernel params, SCX LAVD) are imported here and activate with the same option.
{ config, pkgs, lib, ... }:
let
  cfg = config.vexos.features.gaming;

  # Electron 37 on native Wayland crashes at startup on hybrid NVIDIA/AMD
  # laptops: gnome-shell cannot import the dmabufs it allocates ("failed to
  # import supplied dmabufs"), kills the client, and Chromium then traps
  # (SIGTRAP). Override the system-wide ELECTRON_OZONE_PLATFORM_HINT=auto so
  # WowUp runs through XWayland instead.
  #
  # Icon fix: pkgs.unstable.wowup-cf 2.26.0 ships Electron's default atom icon
  # at every hicolor size (16-256), so GNOME's app grid shows the atom. Replace
  # every size with the WowUp "W", downscaled from the 512x512 icon pinned at
  # upstream v2.25.5.
  # Remove once pkgs.unstable.wowup-cf ships correct WowUp icons at all sizes
  # (check by viewing the 256x256 icon in the package).
  wowup-cf-icon = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/WowUp/WowUp/ad9002d1a8cc03839f84575fdefe96e8c2b9db89/wowup-shell/electron-build/flatpak/icon_512x512x32.png"; # v2.25.5
    hash = "sha256-oPZ8k0uAi+Ne7iaiCRYyFgn6VNYyxc0w5tkuvsk9o38=";
  };
  wowup-cf = pkgs.symlinkJoin {
    name = "wowup-cf";
    paths = [ pkgs.unstable.wowup-cf ];
    nativeBuildInputs = [ pkgs.makeWrapper pkgs.imagemagick ];
    postBuild = ''
      wrapProgram $out/bin/wowup-cf --set ELECTRON_OZONE_PLATFORM_HINT x11

      icons=$out/share/icons/hicolor
      # symlinkJoin links: delete the links, never write through them.
      find $icons -path '*/apps/wowup-cf.png' -delete
      install -Dm444 ${wowup-cf-icon} $icons/512x512/apps/wowup-cf.png
      for n in 16 32 48 64 128 256; do
        magick ${wowup-cf-icon} -filter Lanczos -resize ''${n}x''${n} PNG32:resized.png
        install -Dm444 resized.png $icons/''${n}x''${n}/apps/wowup-cf.png
      done
    '';
  };
in
{
  imports = [
    ./gpu-gaming.nix
    ./system-gaming.nix
  ];

  options.vexos.features.gaming.enable = lib.mkEnableOption "gaming stack (Steam, Proton, GameMode, Wine, controllers, GPU gaming libs, gaming kernel params)";

  config = lib.mkMerge [
    # Declare ownership unconditionally so these apps are removed when gaming is
    # disabled (flatpak.nix uninstalls managed apps absent from appsToInstall).
    { vexos.flatpak.managedApps = [
        "net.lutris.Lutris"
        "com.vysp3r.ProtonPlus"
        "org.prismlauncher.PrismLauncher"
        "dev.vencord.Vesktop"
        "com.discordapp.Discord"
      ];
    }

    (lib.mkIf cfg.enable {
    # ── Steam ─────────────────────────────────────────────────────────────────
    # programs.steam.enable also enables hardware.steam-hardware.enable automatically.
    programs.steam = {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = false;
      gamescopeSession.enable = true; # Gamescope session for Steam gaming mode

      # Proton-GE as an additional compatibility tool (unfree)
      extraCompatPackages = [
        pkgs.proton-ge-bin
      ];
    };

    # ── Gamescope micro-compositor (HDR, VRR, frame limiting) ─────────────────
    programs.gamescope = {
      enable = true;
      capSysNice = true; # lets gamescope renice itself for lower latency
    };

    # ── GameMode — performance daemon (CPU/GPU boost on game start) ───────────
    programs.gamemode = {
      enable = true;
      settings = {
        general = {
          renice = 10;             # negated by gamemode → nice = -10 (higher priority)
          inhibit_screensaver = 1; # prevent GNOME screen-lock mid-game
        };
        cpu = {
          # Auto-pin game threads to preferred cores on Ryzen 3D V-Cache and
          # Intel P+E-core (12th gen+) CPUs; no-op on unsupported hardware.
          pin_cores = "yes";
        };
        # gpu section is GPU-vendor-specific — see modules/gpu/amd.nix (AMD)
      };
    };

    # ── Gaming utilities ──────────────────────────────────────────────────────
    environment.systemPackages = [
      # Proton / Wine tooling
      pkgs.protontricks    # winetricks wrapper for Steam games
      pkgs.umu-launcher    # Proton launcher for non-Steam games

      # Display / overlay
      pkgs.mangohud        # In-game performance overlay; use mangohud %command% in Steam launch options
      pkgs.vkbasalt        # Vulkan post-processing layer (CAS, FXAA, etc.)

      # Wine (Staging + Wow64 multilib)
      pkgs.wineWow64Packages.stagingFull

      # Disk / prefix maintenance
      pkgs.duperemove      # deduplicates Wine prefix content

      # Game addon management
      wowup-cf             # World of Warcraft addon updater (CurseForge); unfree; X11 wrapper above
      pkgs.vexos.curseforge # CurseForge app (game mod/addon manager); unfree AppImage, see pkgs/curseforge

      # Container tooling (Distrobox for running other distro environments)
      pkgs.distrobox

      # Emulation
      pkgs.ryubing         # Nintendo Switch emulator (Ryujinx fork)
      pkgs.retroarch       # multi-system emulator frontend

      # GNOME Shell extension for GameMode status indicator (tray icon)
      pkgs.gnomeExtensions.gamemode-shell-extension
    ];

    # Activate GameMode GNOME Shell extension when gaming is enabled.
    vexos.gnome.extraExtensions = [ "gamemodeshellextension@trsnaqe.com" ];

    # ── Gaming Flatpak apps ───────────────────────────────────────────────────
    vexos.flatpak.extraApps = [
      "net.lutris.Lutris"                # Game manager / Wine frontend
      "com.vysp3r.ProtonPlus"            # Proton/Wine version manager
      "org.prismlauncher.PrismLauncher"  # Minecraft launcher

      # Communication — installed as Flatpak, not nixpkgs: native builds of
      # both apps cannot screen-share on this hybrid AMD+NVIDIA laptop
      # (portal/PipeWire screencast dies regardless of GPU-selection env
      # vars, driver branch, or Wayland/XWayland — see
      # .github/docs/subagent_docs/discord_vulkan_gpu_select_*.md). Verified
      # working via Flatpak on this exact hardware (Bazzite comparison test,
      # then confirmed directly on this system).
      "dev.vencord.Vesktop"      # feature-rich Discord client (Vencord-based)
      "com.discordapp.Discord"   # official Discord client
    ];

    # ── Controllers ───────────────────────────────────────────────────────────
    # Gamepad and controller support: Xbox (xone/xpadneo), Nintendo Switch,
    # Sony DualShock/DualSense, and generic HID udev rules.

    # Xbox One / Series S|X USB dongle and wired controllers
    hardware.xone.enable = true;
    # Xbox wireless controllers via Bluetooth
    hardware.xpadneo.enable = true;

    # Nintendo Switch Pro Controller / Joy-Cons; Sony controllers (kernel drivers)
    boot.kernelModules = [ "hid_nintendo" "hid_sony" ];

    services.udev.extraRules = ''
      # ── Sony DualShock 4 (USB) ──
      KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="05c4", MODE="0660", GROUP="input"
      KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="09cc", MODE="0660", GROUP="input"
      # ── Sony DualSense (USB) ──
      KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="0ce6", MODE="0660", GROUP="input"
      # ── Sony DualSense Edge (USB) ──
      KERNEL=="hidraw*", ATTRS{idVendor}=="054c", ATTRS{idProduct}=="0df2", MODE="0660", GROUP="input"
      # ── Sony controllers via Bluetooth ──
      KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="054c", MODE="0660", GROUP="input"
      # ── 8BitDo Ultimate Bluetooth ──
      SUBSYSTEM=="input", ATTRS{idVendor}=="2dc8", ATTRS{idProduct}=="3106", MODE="0660", GROUP="input"
      # ── Generic: allow all input devices for the input group ──
      SUBSYSTEM=="input", MODE="0660", GROUP="input"
    '';

    # Grant the primary user access to GameMode CPU governor and input devices.
    # (Controller/USB peripheral access is granted via the udev GROUP="input" rules
    # below, not a "plugdev" group — NixOS doesn't declare one, and nothing here
    # ever targets it.)
    users.users.${config.vexos.user.name}.extraGroups = [ "gamemode" "input" ];

    # ── bubblewrap setuid override ────────────────────────────────────────────
    # bubblewrap 0.11.x removed setuid priv mode. programs.steam.enable still
    # sets security.wrappers.bwrap with setuid = true, which causes bwrap to
    # abort on launch ("setuid use of bubblewrap is not supported in this build").
    # Override the wrapper to remove the setuid bit; bwrap uses unprivileged
    # user namespaces (CLONE_NEWUSER) instead, which the kernel supports.
    security.wrappers.bwrap = lib.mkForce {
      source      = "${pkgs.bubblewrap}/bin/bwrap";
      setuid      = false;
      setgid      = false;
      owner       = "root";
      group       = "root";
      permissions = "u+rx,g+x,o+x";
    };

    # ── AppArmor Wine baseline ─────────────────────────────────────────────────
    # wineWow64Packages.stagingFull installs setuid wrappers (wineserver, wine-preloader)
    # that could be misused by a compromised Wine prefix. Place wineserver in
    # AppArmor complain mode so that deviations from normal operation appear in
    # audit logs without blocking legitimate games.
    # Switch to "enforce" once a site-specific profile is tuned.
    security.apparmor.policies."usr.bin.wineserver".profile = ''
      #include <tunables/global>

      ${pkgs.wineWow64Packages.stagingFull}/bin/wineserver flags=(complain) {
        #include <abstractions/base>
        capability sys_ptrace,
        @{PROC}/@{pid}/mem rw,
        @{PROC}/@{pid}/task/*/mem rw,
        /tmp/** rwk,
        @{HOME}/.wine/** rwlk,
        @{HOME}/.local/share/Steam/** rwlk,
        owner @{HOME}/** rwlk,
      }
    '';
    }) # end lib.mkIf cfg.enable
  ]; # end lib.mkMerge
}
