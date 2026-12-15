{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:
let
  homePath = path: "${config.home.homeDirectory}/${path}";
  searchRoots = map homePath [
    "Desktop"
    "Documents"
    "Downloads"
    "Pictures"
    "Projects"
  ];

  commonExclusions = [
    ".agents"
    ".claude"
    ".codex"
    ".kotlin"
    "Backups"
    "backup"
    "backups"
    "build"
    "cache"
    "dist"
    "target"
    "temp"
    "tmp"
  ];
in
{
  # Vicinae launcher, managed via its official Home-Manager module
  # (programs.vicinae, provided by the `vicinae` flake input), with declarative
  # extension installation on the GNOME and Niri desktops.
  #
  # Why the module instead of just a package:
  #   - `extensions` installs Vicinae extensions reproducibly at build time, so
  #     they ship with the repo (no per-machine in-app Store clicks). Here we
  #     ship `vscode-recents` (preview / open recent VS Code projects).
  #   - `systemd.autoStart` runs the Vicinae server as a user service — a single
  #     source of truth for startup.
  #
  # Package: uses the nixpkgs build (pkgs.vicinae), which is built by Hydra and
  # cached on cache.nixos.org — so it installs WITHOUT compiling Vicinae from
  # source. We deliberately do NOT use the `vicinae` flake's own build: for our
  # current lock it is a cache miss against vicinae.cachix.org and would trigger
  # a long C++/Qt source build. We still consume the flake's Home-Manager MODULE
  # (programs.vicinae) and the `vicinae-extensions` packages — only the binary
  # comes from nixpkgs. If you later want the newer upstream Vicinae, set
  # `package = inputs.vicinae.packages.${pkgs.stdenv.hostPlatform.system}.default`
  # and ensure vicinae.cachix.org actually has a matching build (else expect a
  # source compile).
  #
  # Guarded on isLinux so an accidental non-Linux import is
  # a no-op (Vicinae is Linux-only).
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    programs.vicinae = {
      enable = true;
      # Hydra-cached nixpkgs build (no source compile). See note above.
      package = pkgs.vicinae;
      systemd = {
        enable = true;
        autoStart = true;
      };
      # T-0067: Vicinae 0.30.1 only accepts exact paths for exclusions.
      # Prune common disposable folders directly inside the allowed roots.
      settings.providers.files.preferences = {
        indexingPaths = searchRoots;
        excludedIndexingPaths = lib.concatMap (
          root: map (name: "${root}/${name}") commonExclusions
        ) searchRoots;
      };
      # The optional runtime file can replace the list with machine-specific paths.
      settingOverrides = [ "${config.xdg.configHome}/vicinae/file-index.local.json" ];
      # Declaratively installed extensions. Attr names match the folder names in
      # github:vicinaehq/extensions/extensions/<name>.
      extensions = with inputs.vicinae-extensions.packages.${pkgs.stdenv.hostPlatform.system}; [
        vscode-recents # open / preview recent VS Code projects
      ];
    };
  };
}
