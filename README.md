
<div align="center">
   <img src="files/pixmaps/desktop/system-logo-white.png" alt="vexos-nix logo" width="200" style="height:auto;"/>
</div>

<div align="center">

# VexOS

</div>

Personal NixOS config (GNOME, PipeWire, latest kernel). 
Comes in five roles:
**Desktop** (full gaming/workstation stack),
**Stateless** (impermanent, minimal build, security-focused),
**Server** (GUI server with GNOME desktop + service stack),
**Headless Server** (CLI-only service stack, no GUI),
**HTPC** (media centre build).
No cloning required — `/etc/nixos` is the only working directory you need.

Each role utilizes "just" to give a variety of options. Simply type "just" in a terminal to see the options.


## Fresh install

One command, from either starting point:

```bash
curl -fsSL https://raw.githubusercontent.com/VictoryTek/vexos-nix/main/scripts/install.sh | bash
```

- **NixOS already installed:** the script downloads the flake wrapper into `/etc/nixos` if it isn't there yet, asks which role and which GPU variant to install (AMD, NVIDIA, Intel, or VM), runs the build, and offers to reboot when complete. After this first build, `/etc/nixos/vexos-variant` is written automatically and kept in sync on every future rebuild.
- **NixOS live ISO, blank disk:** detected automatically — asks which role, GPU variant and disk, then partitions the disk (Btrfs; the stateless role gets its own `@nix`/`@persist` subvolume split, every other role a single conventional root), runs `nixos-install`, and offers to reboot. If a previous attempt formatted the disk but `nixos-install` then failed, re-running offers to resume instead of wiping it again.

### Unattended install

Every question can be answered with a flag, and `--yes` means "never prompt" — no terminal is needed. Anything left unanswered takes a safe default (no ASUS, no Limine, no reboot, GNOME) or aborts naming the missing flag.

```bash
curl -fsSL https://raw.githubusercontent.com/VictoryTek/vexos-nix/main/scripts/install.sh \
  | bash -s -- --role desktop --gpu amd --yes
```

Run with `--help` for the full list (`--desktop`, `--nvidia-branch`, `--vm-platform`, `--asus`, `--grub-device`, `--efi-device`, `--limine`, `--reboot`, and for a live-ISO install `--disk`, `--wipe` and `--password-hash`). The same answers can be given as `VEXOS_ANSWER_<NAME>` environment variables. `--yes` also confirms the destructive "proceed" prompt of a live-ISO install, so it only runs when you have passed `--disk` explicitly.


## How it works

`/etc/nixos/flake.nix` is a tiny wrapper that pulls the full config from GitHub. Your `hardware-configuration.nix` never leaves `/etc/nixos`. On every rebuild NixOS uses the pinned version in `/etc/nixos/flake.lock`.

The running config writes `/etc/nixos/vexos-variant` (a one-line file, e.g. `vexos-desktop-amd`) on every build so tooling like vexos-updater "Up" always knows which variant is active.


## Variants
# Switching variants

You can switch between variants (and roles) at any time — no reinstall required. Simply rebuild with the new variant target using "just":


<div align="center">
   <img src="files/background_logos/desktop/fedora_darkbackground.svg" alt="Desktop Role Logo" width="300"/>
</div>

### Desktop role — full gaming/workstation stack

| Variant | Use for |
|---|---|
| `vexos-desktop-amd` | AMD GPU (RADV, ROCm, LACT) |
| `vexos-desktop-nvidia` | NVIDIA GPU (proprietary, open kernel modules) |
| `vexos-desktop-nvidia-legacy580` | NVIDIA Maxwell/Pascal/Volta — required (580.x driver; 590+ dropped this hardware) |
| `vexos-desktop-intel` | Intel iGPU or Arc dGPU |
| `vexos-desktop-vm` | QEMU/KVM or VirtualBox guest |

> just switch desktop amd          # direct (any GPU variant)
> just switch                      # interactive prompt





<div align="center">
   <img src="files/background_logos/stateless/fedora_darkbackground.svg" alt="Stateless Role Logo" width="300"/>
</div>

### Stateless role — minimal build (no gaming / dev / virt / ASUS)

| Variant | Use for |
|---|---|
| `vexos-stateless-amd` | AMD GPU, minimal stack |
| `vexos-stateless-nvidia` | NVIDIA GPU, minimal stack |
| `vexos-stateless-nvidia-legacy580` | NVIDIA Maxwell/Pascal/Volta legacy, minimal stack |
| `vexos-stateless-intel` | Intel iGPU or Arc dGPU, minimal stack |
| `vexos-stateless-vm` | QEMU/KVM or VirtualBox guest, minimal stack |

> just switch stateless amd        # direct (any GPU variant)
> just switch                      # interactive prompt





<div align="center">
   <img src="files/background_logos/server/fedora_darkbackground.svg" alt="Server Role Logo" width="300"/>
</div>

### GUI Server role — GNOME desktop + service stack

| Variant | Use for |
|---|---|
| `vexos-server-amd` | AMD GPU |
| `vexos-server-nvidia` | NVIDIA GPU |
| `vexos-server-nvidia-legacy580` | NVIDIA Maxwell/Pascal/Volta legacy |
| `vexos-server-intel` | Intel iGPU or Arc dGPU |
| `vexos-server-vm` | QEMU/KVM or VirtualBox guest |

### Headless Server role — CLI only service stack

| Variant | Use for |
|---|---|
| `vexos-headless-server-amd` | AMD GPU |
| `vexos-headless-server-nvidia` | NVIDIA GPU |
| `vexos-headless-server-nvidia-legacy580` | NVIDIA Maxwell/Pascal/Volta legacy |
| `vexos-headless-server-intel` | Intel iGPU or Arc dGPU |
| `vexos-headless-server-vm` | QEMU/KVM or VirtualBox guest |

> just switch server amd           # direct (any GPU variant)
> just switch                      # interactive prompt





<div align="center">
   <img src="files/background_logos/htpc/fedora_darkbackground.svg" alt="HTPC Role Logo" width="300"/>
</div>

### HTPC role — media centre build

| Variant | Use for |
|---|---|
| `vexos-htpc-amd` | AMD GPU |
| `vexos-htpc-nvidia` | NVIDIA GPU |
| `vexos-htpc-nvidia-legacy580` | NVIDIA Maxwell/Pascal/Volta legacy |
| `vexos-htpc-intel` | Intel iGPU or Arc dGPU |
| `vexos-htpc-vm` | QEMU/KVM or VirtualBox guest |

> just switch htpc amd             # direct (any GPU variant)
> just switch                      # interactive prompt


> **Switching GPU drivers?** A reboot is recommended after switching between AMD, NVIDIA, and Intel variants so the kernel modules load cleanly.

#### Theater mode and desktop mode

The HTPC boots into **theater mode**: a full-screen, remote-friendly tile launcher ([VexTheater](https://github.com/VictoryTek/VexTheater)) running on top of the normal GNOME session (`modules/htpc-theater.nix`). GDM logs in automatically and the launcher starts as a systemd user service, so GNOME is always underneath: **desktop mode** is simply the launcher hidden.

- **To desktop:** the *Desktop Mode* tile. **Back to theater:** the home key, or *Theater Mode* in the GNOME app grid / dock.
- **Navigate** with arrows/Enter/Backspace (Esc also goes back), the mouse (it hides when idle), or a TV remote through HDMI-CEC. **Home** on the Fire TV remote (`homeKey`, the `XF86HomePage` key) or **F10** on a keyboard (`extraHomeKeys`) closes the running app and returns to the launcher, from any app and from desktop mode; it is a GNOME keyboard shortcut running `vextheater --home`.
- If the launcher fails to start you are simply in GNOME: it is a separate user service, so nothing leaves a black screen. A launcher that crashes five times in a minute is not restarted again; start it by hand with *Theater Mode* in the app grid, or turn it off with `vexos.htpc.theater.enable = false`. Ctrl+Alt+F2 opens a text console as a last resort.
- A launcher that crashes in desktop mode restarts in desktop mode; a new login always starts in theater mode.

Settings go in `/etc/nixos/features.nix` (then `just switch`):

```nix
{ config, lib, ... }:
let mkWebApp = config.vexos.htpc.theater.mkWebApp; in
{
  # Tiles are added to the defaults (before Desktop Mode / Power).
  # Use lib.mkForce [ ... ] to replace the whole list instead.
  vexos.htpc.theater.apps = [
    # Any website as a tile: opens full-screen in its own Brave profile.
    (mkWebApp {
      name = "Netflix";
      icon = /etc/nixos/htpc-icons/netflix.png;  # an image file, or an icon-theme name
      url  = "https://www.netflix.com";
    })
    # Any program.
    { name = "Kodi"; icon = /etc/nixos/htpc-icons/kodi.png; command = "kodi"; }
    # An installed application, by desktop file id, or a Flatpak, by app id.
    { name = "Files"; icon = "org.gnome.Nautilus"; desktop = "org.gnome.Nautilus.desktop"; }
    { name = "FreeTube"; icon = "io.freetubeapp.FreeTube"; flatpak = "io.freetubeapp.FreeTube"; }
    # A submenu (defined below).
    { name = "Music"; icon = /etc/nixos/htpc-icons/music.png; submenu = "Music"; }
  ];

  vexos.htpc.theater.submenus.Music = [
    (mkWebApp { name = "Spotify"; icon = /etc/nixos/htpc-icons/spotify.png; url = "https://open.spotify.com"; })
  ];
}
```

- Every tile has a `name`, an `icon` (an image file, SVG or PNG/WebP with transparency, or an icon-theme name such as `system-shutdown-symbolic`), an optional `description` shown while it is selected, and **exactly one** action: `command`, `desktop`, `flatpak`, `submenu` or `builtin` (`"desktop-mode"`, `"shutdown"`, `"restart"`). These become `/etc/vextheater/config.json`; the schema is documented in the VexTheater repository.
- `mkWebApp { tvUserAgent = true; }` sends a Smart-TV user agent, so sites like `youtube.com/tv` serve their TV interface.
- Web apps use Brave because nixpkgs Chromium has no Widevine (DRM). Each new web-app profile is pre-set to allow Widevine, which Brave downloads on first use, so DRM video may need a moment the first time.
- Flex Launcher's `command = ":submenu Music"`, `":shutdown"`, `":fork …"` and `.desktop` file paths no longer work: the build stops with a message naming the replacement.
- The launcher styles itself, so the `vexos.htpc.theater.theme.*` options, `defaultMode`, `user` and `gamepad.enable` are gone. Setting one fails the build with a message saying so; remove it from `features.nix`.

Other options:

| Option | Default | Purpose |
|---|---|---|
| `vexos.htpc.theater.enable` | `true` | `false` restores plain GNOME without the launcher |
| `vexos.htpc.theater.homeKey` | `"XF86HomePage"` | `F1`–`F12`, `Home` or `XF86HomePage` |
| `vexos.htpc.theater.extraHomeKeys` | `[ "F10" ]` | Further keys that also go home (each its own GNOME shortcut); same values as `homeKey` |
| `vexos.htpc.theater.gamepad.homeButton` | `false` | Gamepad Guide/PS button acts as the home key |
| `vexos.htpc.theater.cec.enable` | `false` | TV remote over HDMI-CEC (needs a CEC adapter, e.g. Pulse-Eight USB-CEC) |

The first switch from the old launcher replaces greetd with GDM, so it is queued for the next boot and `just switch` asks for a reboot.

#### Amazon Fire TV remote (Bluetooth)

The HTPC remaps five buttons of the Fire TV Bluetooth remote (it shows up as the input device "AR Keyboard", vendor `0171`, product `0427`) with a udev hwdb entry in `modules/htpc-theater.nix`. It matches only this remote (`evdev:input:b0005v0171p0427*`); every other button keeps the kernel's mapping.

| Button | HID usage | Key |
|---|---|---|
| Rewind | `c00b4` | Left |
| Fast forward | `c00b3` | Right |
| Settings | `c0033` | `KEY_CONFIG` (opens GNOME Settings) |
| Recent apps | `c0002` | Left Super (opens the Overview) |
| Back | `700f1` | Escape (web apps treat Escape as Back; the launcher already accepts it) |
| Home | | `KEY_HOMEPAGE`, the VexTheater home key (not remapped) |

To check it on the HTPC after `just switch` (pair the remote first):

```bash
sudo "$(nix build nixpkgs#evtest --no-link --print-out-paths)/bin/evtest"   # pick the "AR Keyboard" entry, then press each button
udevadm info /dev/input/eventN | grep -E 'KEYBOARD_KEY|ID_INPUT_KEY'   # eventN = the number evtest showed
systemd-hwdb query 'evdev:input:b0005v0171p0427e0000'   # should list the five KEYBOARD_KEY_… lines
```

In `evtest`, the Rewind button should report `KEY_LEFT`, Fast forward `KEY_RIGHT`, Settings `KEY_CONFIG`, Recent apps `KEY_LEFTMETA` and Back `KEY_ESC`; before the remap Settings and Recent apps showed `KEY_UNKNOWN` and Back showed `KEY_BACK`. Each press also prints a `MSC_SCAN` line (for example `value c00b4`): that is the scancode the hwdb entry matches. If a button still shows its old key, the remote's bus, vendor or product differs from the match line (compare with the `Input device ID` line `evtest` prints: `bus 0x5 vendor 0x171 product 0x427`), or the remote needs to be re-paired or the hwdb refreshed with `sudo systemd-hwdb update && sudo udevadm trigger --subsystem-match=input`. `evtest` also shows the Home button as `KEY_HOMEPAGE`.


## Updating to the latest config

The canonical update paths are `just update` (terminal) and the **Up** app (GUI).
Both run the same `vexos-update` script from `modules/nix.nix`, which uses a
known-heavy block engine before applying any change:

- **Local builds** (system glue, custom vexos scripts, Rust crates, binary
  wrappers like Discord/Steam, the NVIDIA userspace driver, the OpenRazer DKMS
  module, and the per-host kernel module aggregate) — build locally in seconds
  to minutes; logged as `VEXOS_LOCAL_BUILD`; update proceeds normally. The
  NVIDIA userspace driver, patched OpenRazer, and the kernel module aggregate
  are never in the binary cache — unfree, locally patched, or host-specific — so
  blocking on them would stall updates permanently.
- **Heavy builds** (the kernel source build itself) — take hours if not
  pre-built by Hydra; update paused; `flake.lock` restored; logged as
  `VEXOS_CACHE_BLOCK`.

When a heavy-build block occurs, use `just deploy` to apply config-only changes
from the repo without bumping flake inputs, then retry `just update` in 1-3 days
once the Hydra binary cache catches up.

### Manual / emergency update (advanced)

> **Warning:** The commands below bypass miss classification and cache safety
> checks. Use only for recovery or advanced troubleshooting.

```bash
cd /etc/nixos && sudo nix flake update
sudo nixos-rebuild switch --flake /etc/nixos#$(cat /etc/nixos/vexos-variant)
```


## Notes

```bash
sudo nix --extra-experimental-features 'nix-command flakes' flake update --flake /etc/nixos
```

## Agent skills

Agent skills are installed once per device and shared by every agent: Claude Code reads `~/.claude/skills`, Codex, opencode and others read `~/.agents/skills`. The set is published read-only at `/etc/vexos/agent-skills`, and each skill is linked individually into both directories for the primary user. Your own skills in those directories are left alone.

- **Your skills** live in `files/agent-skills/<name>/` (one folder per skill with a `SKILL.md` whose `name:` matches the folder). Skills copied from elsewhere keep a `LICENSE` and an `UPSTREAM.md` with the source URL and commit, either in their own folder or, for a set copied together (mattpocock-skills), in `files/agent-skills/.upstream/<set>/`. A folder without a `SKILL.md` is not a skill and is not linked. They are linked when `vexos.features.ai` or `vexos.features.development` is on.
- **`land` and `grill-ui`** come from [VictoryTek/skills](https://github.com/VictoryTek/skills) (the `skills` flake input), their only home. Same condition as your skills. Change them there; the daily flake-update workflow (04:00 UTC) picks the change up. To take it sooner, run `nix flake update skills` in this repo and commit `flake.lock`. A host built from `/etc/nixos` keeps its own pin of this repo, so once the new `flake.lock` is on `main` run `just update` there (`just rebuild` alone does not move the pin). `grill-ui` needs the `grilling` and `domain-modeling` skills from `files/agent-skills/`, and Node 20+, which only the desktop role installs.
- **The VexOS skills** (`vexos`, `vexos-diagnose`) come from the vexos-ai input and are linked only when `vexos.features.ai` is on, because they rely on the policy that feature installs.
- The module is `modules/agent-skills.nix`, imported by the desktop, htpc, server and vanilla roles. Stateless and headless-server have neither feature, so they get no skills.
- To add a skill, put its folder in `files/agent-skills/` and run `just switch`. A skill name that appears in two of these sources fails the build.
- A real directory at a link path (for example an old `~/.claude/skills/unslop`) is replaced by the link, so move it into `files/agent-skills/` first. A skill you delete from the repo, or one whose feature you turn off (for example `vexos` and `vexos-diagnose` when you turn ai off), leaves a dangling link behind; remove it with `rm`.
- Check with `ls -l ~/.claude/skills ~/.agents/skills`.

## Rollback

```bash
sudo nixos-rebuild switch --rollback
```

Reset NixOS back to default configuration:

```bash
sudo rm -f /etc/nixos/flake.nix /etc/nixos/flake.lock && sudo nixos-generate-config --root / && sudo nixos-rebuild switch
```


## Updating nixpkgs-unstable (GNOME stack)

The GNOME shell, mutter, GDM, and related packages are sourced from `nixpkgs-unstable` to track the latest GNOME releases. The daily CI auto-update job (`.github/workflows/update-flake-lock-daily.yml`) updates `nixpkgs`, `nixpkgs-unstable`, `up`, `vexboard`, `vexportal`, `vextheater`, `vexos-ai`, `gliff` and `skills`; it does not update every flake input. Because GNOME stack updates occasionally introduce regressions that break Wayland session startup on VM guests (black screen on boot), it is worth verifying a VM build boots correctly after any unstable bump lands.

If a regression is introduced by a daily bump, roll it back with:

```bash
git revert HEAD  # or manually restore the previous flake.lock revision
```

**To bump nixpkgs-unstable outside the daily schedule:**

```bash
# 1. Bump nixpkgs-unstable in the flake.lock
cd /path/to/vexos-nix
nix flake update nixpkgs-unstable

# 2. Verify a VM variant dry-builds
sudo nixos-rebuild dry-build --flake .#vexos-desktop-vm

# 3. Run the automated GNOME boot test — boots a VM in QEMU and checks that
#    a real Wayland session actually starts (the specific signal a "black
#    screen" regression breaks; NEVER use `nix flake check` — see FORBIDDEN
#    COMMANDS — this builds only the one named check):
nix build .#checks.x86_64-linux.gnome-boot

# 4. Optionally, also do a live VM test (GNOME Boxes or virt-manager) as a
#    final human check for anything the automated test doesn't cover.
#    A black screen means the new nixpkgs-unstable has a GNOME regression.
#    Roll back with:
git revert HEAD  # or manually restore the previous flake.lock revision

# 5. If the automated test (and any manual check) pass, the bump is safe to leave in place.
```


## NixOS stable channel upgrades (e.g. 25.11 → 26.05)

When a new NixOS stable release ships, update the `nixpkgs` input and the
`system.stateVersion` comment (do **not** change the value itself — it must
stay at the version the system was first installed on):

```bash
# 1. Update the stable nixpkgs input to the new release branch
cd /path/to/vexos-nix
nix flake update nixpkgs

# 2. Update the flake.nix input ref from nixos-25.11 → nixos-26.05
#    (edit flake.nix: inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05")

# 3. Dry-build to catch any breakage before switching
sudo nixos-rebuild dry-build --flake .#vexos-desktop-amd

# 4. Switch when ready
just switch
```

> **Do NOT change `system.stateVersion`** even when upgrading to a new
> NixOS release. It must remain at the version the system was *first installed*
> on. Changing it can corrupt stateful data managed by NixOS activation scripts.

