# modules/asus-opt.nix
# Opt-in ASUS ROG/TUF **laptop** hardware support. Import in all configuration-*.nix files.
#
# These services require ASUS WMI/ACPI platform interfaces that exist only on
# ASUS ROG/TUF laptops — do NOT enable on ASUS desktop motherboards.
# For desktop Aura RGB use programs.openrgb.enable = true instead.
#
# Set `vexos.hardware.asus.enable = true` in the relevant hosts/*.nix file
# for any machine built on ASUS ROG / TUF laptop hardware.
#
# This module is imported by every configuration-*.nix so the option is
# always declared regardless of role.  Only host files for physical ASUS
# machines should set the option.
#
# Architecture note: the lib.mkIf guard below is a hardware-enable-flag gate,
# NOT a role gate.  This is valid under the project's Option B architecture —
# a dedicated hardware module may gate its own content on a hardware flag.
# Do NOT replicate this pattern in role configuration files.
#
# VM guests: do NOT set vexos.hardware.asus.enable = true on vm variants.
# asusd and supergfxd have no ASUS platform devices to manage in a VM.
{ config, lib, pkgs, ... }:
{
  options.vexos.hardware.asus = {
    enable = lib.mkEnableOption "ASUS ROG/TUF hardware support (asusd, supergfxctl, fan curves)";

    batteryChargeLimit = lib.mkOption {
      type    = lib.types.ints.between 20 100;
      default = 100;
      description = ''
        Maximum battery charge level as a percentage (20–100).
        100 = no limit (default).  Set to 80 for daily-driver longevity,
        or 60 if the laptop is almost always on AC power.

        Applied on every boot via a systemd service that writes directly to
        the kernel's power_supply sysfs interface — the same mechanism asusd
        uses internally.  Does not require a full asusd.ron config file.

        Runtime change (no rebuild needed):
          asusctl charge-control --end 80
          # verify: cat /sys/class/power_supply/BAT0/charge_control_end_threshold
      '';
    };
  };

  config = lib.mkIf config.vexos.hardware.asus.enable {
    # asusd: ASUS ROG daemon — fan curves, battery charge limit, power/thermal profiles,
    # keyboard backlight (Aura), GPU MUX switching, Anime Matrix LED.
    # Enabling this also enables services.supergfxd via lib.mkDefault (see nixpkgs source).
    services.asusd.enable = true;

    # supergfxd: GPU switching daemon (integrated / hybrid / VFIO / dedicated modes).
    # Explicitly set to ensure it's always enabled regardless of asusd's mkDefault.
    # The supergfxd module auto-installs pkgs.supergfxctl into environment.systemPackages.
    services.supergfxd.enable = true;

    # power-profiles-daemon: required for `asusctl profile` switching
    # (Quiet / Balanced / Performance modes).
    # Note: when ppd is active it takes over CPU governor management, so
    # powerManagement.cpuFreqGovernor in modules/system.nix becomes advisory
    # and does not conflict.
    services.power-profiles-daemon.enable = true;

    # asusctl CLI tool + rog-control-center GUI (bundled in the same package).
    # supergfxctl is already added to systemPackages by the supergfxd NixOS module.
    environment.systemPackages = with pkgs; [
      asusctl  # CLI: asusctl; GUI: rog-control-center (both included in this package)
    ];

    # Apply static white Aura LED on every boot via asusctl CLI.
    # asusd 6.x removed the per-user service; setting the mode via CLI on startup
    # lets asusd persist the config to /etc/asusd/aura_<prod_id>.ron itself.
    #
    # Race-condition fix: asusd registers its D-Bus name before its Aura/HID subsystem
    # finishes the USB device handshake. busctl-wait + retry loop bridges that gap.
    systemd.services.asus-aura-init = {
      description = "Set ASUS keyboard Aura to static white";
      requires = [ "asusd.service" ];
      after    = [ "asusd.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type            = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "asus-aura-init" ''
          ${pkgs.systemd}/bin/busctl wait --system --timeout=30 org.asuslinux.Daemon 2>/dev/null || true
          for i in 1 2 3 4 5; do
            ${pkgs.asusctl}/bin/asusctl aura effect static -c ffffff && exit 0
            sleep 2
          done
          exit 1
        '';
      };
    };

    # HID LampArray keyboard light (ITE controller 0B05:19B6 on I2C-HID, e.g. TUF A16 FA608UP).
    #
    # These keyboards expose the standard HID LampArray collection (report IDs
    # 0x41-0x46) and none of the older ASUS report IDs (0x5a / 0x5d), so neither
    # hid-asus nor asusd can drive the light: brightness written to
    # asus::kbd_backlight or via `asusctl` is accepted and changes nothing. The
    # firmware lights the keys during the ASUS logo and then switches them off;
    # something must take the controller out of autonomous mode and set a colour.
    #
    # The ASUS-specific copy of the same collection (0x31-0x36) is driven too, as
    # the controller answers both. Applied twice a few seconds apart so a late
    # hid-generic -> hid_asus rebind at boot cannot undo it. Triggered when the
    # hidraw node appears (boot, driver rebind), after resume from sleep, and on
    # every lid event. White while the lid is open, off while it is closed (the
    # laptop is typically docked to an external display and logind ignores the
    # lid, so nothing else would turn the keys off).
    # Harmless on models without the device: the service exits 0.
    services.udev.extraRules = ''
      SUBSYSTEM=="hidraw", ACTION=="add", KERNELS=="0018:0B05:19B6.*", TAG+="systemd", ENV{SYSTEMD_WANTS}+="asus-lamparray.service"
    '';

    # Re-evaluate the keyboard light whenever the lid opens or closes. The script
    # reads the lid state itself, so one handler covers both events.
    services.acpid.enable = true;
    services.acpid.lidEventCommands = ''
      ${config.systemd.package}/bin/systemctl restart --no-block asus-lamparray.service
    '';

    systemd.services.asus-lamparray =
      let
        lampArrayOn = pkgs.writers.writePython3 "asus-lamparray-on" { flakeIgnore = [ "E501" "E741" ]; } ''
          import fcntl
          import glob
          import os
          import struct
          import sys
          import time


          def find_node():
              # No such HID device at all (other ASUS models): do not wait.
              if not glob.glob("/sys/bus/hid/devices/0018:0B05:19B6.*"):
                  return None
              for _ in range(20):
                  hits = glob.glob("/sys/bus/hid/devices/0018:0B05:19B6.*/hidraw/hidraw*")
                  if hits:
                      return "/dev/" + os.path.basename(sorted(hits)[-1])
                  time.sleep(0.5)
              return None


          def lid_closed():
              for path in glob.glob("/proc/acpi/button/lid/*/state"):
                  try:
                      with open(path) as f:
                          return "closed" in f.read()
                  except OSError:
                      pass
              return False


          def apply(node):
              # Lid closed (e.g. docked to an external display): keys dark.
              level = 0 if lid_closed() else 255
              try:
                  fd = os.open(node, os.O_RDWR)
              except OSError as err:
                  # Node vanished (driver rebind); the caller looks it up again.
                  print("cannot open %s: %s" % (node, err), file=sys.stderr)
                  return False
              try:
                  def ioc(nr, buf):
                      fcntl.ioctl(fd, 0xC0004800 | (len(buf) << 16) | nr, buf, True)
                      return buf

                  ok = False
                  # (attributes, range update, control) report IDs: standard, then ASUS copy.
                  for base in (0x40, 0x30):
                      try:
                          attrs = bytearray(23)
                          attrs[0] = base + 1
                          count = struct.unpack_from("<H", ioc(7, attrs), 1)[0]
                          ioc(6, bytearray([base + 6, 0]))  # autonomous mode off
                          ioc(6, bytearray(struct.pack("<BBHH4B", base + 5, 1, 0, max(count, 1) - 1, level, level, level, level)))
                          ok = True
                      except OSError as err:
                          print("report base 0x%02x failed: %s" % (base, err), file=sys.stderr)
                  return ok
              finally:
                  os.close(fd)


          node = find_node()
          if node is None:
              print("no 0B05:19B6 hidraw device found; nothing to do")
              sys.exit(0)

          ok = apply(node)
          time.sleep(4)
          node = find_node()
          ok = (node is not None and apply(node)) or ok
          sys.exit(0 if ok else 1)
        '';
      in
      {
        description = "Light the ASUS keyboard via HID LampArray";
        # Boot is covered by the udev rule above; only resume needs the targets.
        wantedBy = [
          "suspend.target" "hibernate.target" "hybrid-sleep.target" "suspend-then-hibernate.target"
        ];
        after = [
          "suspend.target" "hibernate.target" "hybrid-sleep.target" "suspend-then-hibernate.target"
        ];
        # Lid events can arrive in quick bursts; never let the start rate limit
        # refuse one and leave the keys in the wrong state.
        unitConfig.StartLimitIntervalSec = 0;
        serviceConfig = {
          Type      = "oneshot";
          ExecStart = lampArrayOn;
        };
      };

    # Battery charge limit — applied on every boot via sysfs.
    # Writes to the kernel power_supply interface directly; the same path
    # that asusd uses internally.  Only active when batteryChargeLimit < 100.
    systemd.services.asus-battery-charge-limit = lib.mkIf
      (config.vexos.hardware.asus.batteryChargeLimit < 100)
      {
        description = "Set ASUS battery charge limit to ${toString config.vexos.hardware.asus.batteryChargeLimit}%";
        after        = [ "multi-user.target" ];
        wantedBy     = [ "multi-user.target" ];
        serviceConfig = {
          Type            = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.bash}/bin/bash -c 'f=/sys/class/power_supply/BAT0/charge_control_end_threshold; [ -e \"$f\" ] && echo ${toString config.vexos.hardware.asus.batteryChargeLimit} > \"$f\" || echo \"asus-battery-charge-limit: $f not found, skipping\"'";
        };
      };
  };
}
