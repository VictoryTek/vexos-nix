# modules/razer.nix
# OpenRazer kernel driver + daemon support for Razer peripherals (keyboards, mice, headsets).
# Loads out-of-tree kernel modules automatically, registers udev rules, and starts
# the per-user openrazer-daemon systemd service with the graphical session.
# polychromatic provides the GTK GUI for lighting / device configuration.
#
# Desktop-only: imported by configuration-desktop.nix (not by hosts/*.nix, which
# the /etc/nixos wrapper never loads). modules/gpu/vm.nix turns it off for guests.
{ config, pkgs, lib, ... }:
{
  hardware.openrazer = {
    enable = lib.mkDefault true;
    users                   = [ config.vexos.user.name ];
    syncEffectsEnabled      = true;
    devicesOffOnScreensaver = true;
  };

  # Follows hardware.openrazer.enable so VM guests (where it is forced off) skip the GUI too.
  environment.systemPackages = lib.optionals config.hardware.openrazer.enable [
    pkgs.polychromatic  # GTK GUI frontend for OpenRazer (lighting, DPI, macros)
  ];
}
