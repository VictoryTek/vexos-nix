# pkgs/default.nix
# vexos-nix custom package overlay.
# All custom packages are exposed under the `vexos` namespace
# (pkgs.vexos.<name>) to avoid future collisions with upstream nixpkgs.
# Wired into every nixosConfiguration via the `customPkgsOverlayModule`
# helper in flake.nix.
final: prev: {
  # TEMPORARY: nixpkgs' default yt-dlp JS runtime (deno) pulls rusty-v8, whose
  # from-source build currently fails (gn "Assignment had no effect") and is not
  # in the binary cache. Use the cached nodejs runtime instead. Drop this
  # override once deno/rusty-v8 builds again on the pinned nixpkgs.
  # yt-dlp only enables deno by default, so also pass `--js-runtimes node`.
  yt-dlp = (prev.yt-dlp.override { jsRuntime = final.nodejs; }).overrideAttrs (old: {
    nativeBuildInputs = old.nativeBuildInputs ++ [ final.makeWrapper ];
    postInstall = (old.postInstall or "") + ''
      wrapProgram $out/bin/yt-dlp --add-flags "--js-runtimes node"
    '';
  });

  vexos = (prev.vexos or { }) // {
    cockpit-navigator    = final.callPackage ./cockpit-navigator { };
    cockpit-file-sharing = final.callPackage ./cockpit-file-sharing { };
    cockpit-identities   = final.callPackage ./cockpit-identities { };  # Phase D
    # ── Browsers ────────────────────────────────────────────────────────────
    brave-origin         = final.callPackage ./brave-origin { };
    # ── AI & Privacy ────────────────────────────────────────────────────────
    kiji-proxy           = final.callPackage ./kiji-proxy { };
    # ── System ──────────────────────────────────────────────────────────────
    vexos-update         = final.callPackage ./vexos-update { };
    vexos-vpn            = final.callPackage ./vexos-vpn { };     # PIA WireGuard/OpenVPN + kill switch CLI
    # ── Utilities ───────────────────────────────────────────────────────────
    curseforge           = final.callPackage ./curseforge { };  # game mod/addon manager (AppImage)
    # ── Development ─────────────────────────────────────────────────────────
    t3code               = final.callPackage ./t3code { };
    chatgpt-desktop      = final.callPackage ./chatgpt-desktop { };  # ChatGPT desktop app incl. Codex (.deb)
    photocraft-cli       = final.callPackage ./photocraft-cli { };   # PhotoCraft CLI + MCP server (release tarball)
    solidcraft-cli       = final.callPackage ./solidcraft-cli { };   # SolidCraft CLI + MCP server (release tarball)
    # ── Flatpak bundles (release assets, not on Flathub) ────────────────────
    # pkgs.vexos.craft-apps.<name>.{appId,version,bundle}; installed by
    # modules/flatpak-bundles.nix. Plain import (not callPackage) so the set is
    # exactly the apps in pins.json — callPackage would add override attrs that
    # break iteration (the update workflow maps over it).
    craft-apps           = import ./craft-apps { inherit (final) lib fetchurl; };
    # ── Kernels ─────────────────────────────────────────────────────────────
    # Registry of custom kernels (pkgs.vexos.kernels.<name>). Built by the
    # opt-in kernel-builder service and served over Harmonia; see
    # pkgs/kernels/default.nix for how to add another.
    kernels              = final.callPackage ./kernels { };
  };
}
