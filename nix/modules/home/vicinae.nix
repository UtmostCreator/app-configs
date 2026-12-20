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
  # Choose pkgs.vicinae so a matching binary can come from cache.nixos.org.
  # A cache miss can still require a source build. Keep the upstream Home
  # Manager module and vicinae-extensions packages. To try the upstream build, set
  # `package = inputs.vicinae.packages.${pkgs.stdenv.hostPlatform.system}.default`
  # and ensure vicinae.cachix.org actually has a matching build (else expect a
  # source compile).
  #
  # Guarded on isLinux so an accidental non-Linux import is
  # a no-op (Vicinae is Linux-only).
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    programs.vicinae = {
      enable = true;
      # Prefer the nixpkgs build. See the cache note above.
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
