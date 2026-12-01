{ config, pkgs, lib, ... }:

{
  imports = [
    ./modules/desktop-environment.nix  # declares vexos.desktop.environment (gnome/cosmic/hyprland), default gnome
    ./modules/gnome.nix
    ./modules/gnome-desktop.nix
    ./modules/cosmic-desktop.nix    # active only when vexos.desktop.environment == "cosmic"
    ./modules/hyprland-desktop.nix  # active only when vexos.desktop.environment == "hyprland"
    ./modules/hyprland-greeter.nix  # GDM login greeter; active only when vexos.desktop.environment == "hyprland"
    ./modules/gliff.nix             # remote desktop over SSH (gliff)
    ./modules/gaming.nix             # optional: vexos.features.gaming.enable (bundles gpu-gaming + system-gaming)
    ./modules/development.nix        # optional: vexos.features.development.enable
    ./modules/ai.nix                 # optional: vexos.features.ai.enable (AI assistant)
    ./modules/agent-skills.nix       # agent skills for ai/development (~/.claude/skills, ~/.agents/skills)
    ./modules/3d-print.nix           # optional: vexos.features.print3d.enable
    ./modules/virtualization.nix     # optional: vexos.features.virtualization.enable
    ./modules/audio.nix
    ./modules/gpu.nix
    ./modules/flatpak.nix
    ./modules/flatpak-desktop.nix   # desktop-only Flatpak apps via extraApps
    ./modules/flatpak-bundles.nix   # installs release-asset .flatpak bundles (Craft apps) set by flatpak-desktop.nix
    ./modules/network.nix
    ./modules/network-desktop.nix   # samba CLI
    ./modules/storage-remote.nix    # attach a NAS share (NFS/CIFS) via `just remote-storage attach`; inert until one is declared
    ./modules/packages-common.nix
    ./modules/packages-desktop.nix
    ./modules/branding.nix
    ./modules/branding-display.nix  # wallpapers, GDM logo/dconf (GDM logo gated to gnome/hyprland)
    ./modules/system.nix
    ./modules/system-latest-kernel.nix  # Linux 7.x (linuxPackages_latest)
    ./modules/system-custom-kernel.nix  # optional: `just feature enable kernel` (overrides the above)
    ./modules/system-nosleep.nix    # disable sleep/suspend/hibernate on desktop
    ./modules/security.nix          # AppArmor MAC baseline (all roles)
    ./modules/security-desktop.nix  # fail2ban SSH brute-force protection
    ./modules/nix.nix
    ./modules/notify.nix
    ./modules/nix-desktop.nix       # 14-day GC retention (workstation standard)
    ./modules/nix-noctalia-cache.nix # Noctalia binary cache (see home/noctalia.nix)
    ./modules/locale.nix
    ./modules/users.nix
    ./modules/appimage.nix
    ./modules/asus-opt.nix
    ./modules/boot-discovery.nix
    ./modules/razer.nix             # OpenRazer daemon + Polychromatic (off on VM guests via modules/gpu/vm.nix)
    ./modules/vpn.nix               # PIA VPN + toggleable kill switch (vexos-vpn / just vpn-*)
  ];

  # ---------- Branding ----------
  vexos.branding.role          = "desktop";
  boot.plymouth.enable         = true;   # graphical boot splash

  # ---------- Desktop-only tools ----------
  # gnome-boxes: virtual machine manager — useful on a full desktop, not on HTPC/server.
  # popsicle: USB ISO flasher — desktop-specific, not needed on HTPC/server roles.
  environment.systemPackages = with pkgs; [
    gnome-boxes
    popsicle
    marktext  # Markdown editor (Office folder)
  ];

  # ---------- State version ----------
  # This value determines the NixOS release from which the default
  # settings for stateful data (like file locations) were taken.
  # Do NOT change this after initial install — it stays at the version
  # NixOS was first installed with, regardless of nixpkgs channel upgrades.
  system.stateVersion = "25.11";
}
