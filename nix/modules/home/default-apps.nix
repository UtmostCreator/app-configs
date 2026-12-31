{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Desktop-entry IDs verified present on this host (NixOS GNOME) under
  # /run/current-system/sw/share/applications and ~/.nix-profile/share/applications:
  #   brave-browser.desktop  (declares application/pdf + http/https + text/html)
  #   code.desktop           (VS Code)
  brave = "brave-browser.desktop";
  code = "code.desktop";

  # Programming / text file types that should open in VS Code by default.
  # These MIME types are what shared-mime-info commonly assigns to source
  # files; mapping them to code.desktop makes "Open" default to VS Code even
  # though code.desktop declares only text/plain, folders and its own workspaces.
  codeTypes = [
    "text/plain"
    "text/markdown"
    "text/x-markdown"
    "application/json"
    "application/x-yaml"
    "text/x-php"
    "application/x-php"
    "application/x-httpd-php"
    "text/javascript"
    "application/javascript"
    "application/x-javascript"
    "application/typescript"
    "text/x-python"
    "text/x-python3"
    "application/x-shellscript"
    "text/x-shellscript"
    "text/x-csrc"
    "text/x-c++src"
    "text/x-chdr"
    "text/x-java"
    "text/x-go"
    "text/x-rust"
    "text/css"
    "text/xml"
    "application/xml"
    "application/toml"
    "text/x-sql"
    "text/x-lua"
    "text/x-ruby"
  ];

  # Brave handles the web + PDFs (brave-browser.desktop declares these).
  braveTypes = [
    "application/pdf"
    "text/html"
    "application/xhtml+xml"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ];

  mkAssoc = entry: types: lib.genAttrs types (_: entry);

  # Only where these viewers are installed (the Niri laptop, ADR-0098).
  # Brave declares images too and would open them otherwise.
  installed = package: lib.elem package config.home.packages;
  imageTypes = map (type: "image/${type}") [
    "png"
    "jpeg"
    "gif"
    "webp"
    "bmp"
    "tiff"
  ];
  videoTypes = map (type: "video/${type}") [
    "mp4"
    "x-matroska"
    "webm"
    "quicktime"
    "x-msvideo"
    "mpeg"
  ];

  defaultApplications =
    mkAssoc brave braveTypes
    // mkAssoc code codeTypes
    // lib.optionalAttrs (installed pkgs.imv) (mkAssoc "imv.desktop" imageTypes)
    // lib.optionalAttrs (installed pkgs.mpv) (mkAssoc "mpv.desktop" videoTypes)
    # VS Code also declares folders and would open them otherwise. Not on
    # GNOME, which has Nautilus and its own extensions in this list.
    // lib.optionalAttrs (installed pkgs.doublecmd && !installed pkgs.gnomeExtensions.vicinae) {
      "inode/directory" = "doublecmd.desktop";
    }
    # Where Thunar is installed, it opens folders instead of Double Commander.
    // lib.optionalAttrs (installed pkgs.thunar) { "inode/directory" = "thunar.desktop"; };

  # Home Manager's xdg.mimeApps module links mimeapps.list directly into the
  # Nix store. GLib follows that link when changing a default application and
  # then tries to create its atomic-replacement file beside the store target,
  # which fails because /nix/store is read-only. Keep the visible XDG files
  # managed by Home Manager, but point them at this mutable user-state file.
  mutableMimeApps = "${config.xdg.stateHome}/home-manager/mimeapps.list";

  initialMimeApps = (pkgs.formats.ini { }).generate "mimeapps.list" {
    "Default Applications" = lib.mapAttrs (
      _: applications: lib.concatStringsSep ";" (lib.toList applications)
    ) defaultApplications;
  };

in
{
  # Default applications (Linux desktop only).
  #
  # Keep both standard locations linked to one mutable file. In particular,
  # this must not use xdg.mimeApps: that module intentionally generates a
  # read-only store link, which prevents GNOME from changing defaults.
  #
  # They count only where you have no preference (the owner, 2026-12-26). One of
  # yours is replaced when you say so: xdg-mime default brave-browser.desktop text/html
  #
  # Both Linux desktop profiles share these MIME defaults. macOS uses the
  # user activation in default-browser-macos.nix (Brave and Preview via duti).
  #
  # Guarded on isLinux so an accidental import on Darwin is a no-op rather than
  # writing a Linux mimeapps.list into a macOS home.
  xdg.configFile."mimeapps.list" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    source = config.lib.file.mkOutOfStoreSymlink mutableMimeApps;
    # Migrate a regular file too, while preserving its contents below.
    force = true;
  };

  # Deprecated, but still read by some applications. Point it at the same
  # mutable file so the two locations cannot drift apart.
  xdg.dataFile."applications/mimeapps.list" = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    source = config.lib.file.mkOutOfStoreSymlink mutableMimeApps;
    force = true;
  };

  home.activation.mutableMimeApps = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    # Preserve independent restored files before the forced XDG links replace
    # them. The helper leaves both visible paths to Home Manager.
    lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ] ''
      run ${pkgs.python3}/bin/python3 ${./scripts/merge-mimeapps.py} \
        ${lib.escapeShellArg mutableMimeApps} \
        ${lib.escapeShellArg "${config.xdg.configHome}/mimeapps.list"} \
        ${lib.escapeShellArg "${config.xdg.dataHome}/applications/mimeapps.list"} \
        ${initialMimeApps}
    ''
  );
}
