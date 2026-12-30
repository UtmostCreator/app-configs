# TODO(niri-trial): pending test and removal, see T-0032.
{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  veila = osConfig.myConfig.veilaTrial;
  lock =
    if veila.enable then
      "${pkgs.systemd}/bin/systemd-run --user ${lib.escapeShellArgs veila.requestArgs}"
    else
      "${pkgs.swaylock}/bin/swaylock -f";
  niriAction = "${pkgs.niri}/bin/niri msg action";
  h = config.home.homeDirectory;
  seedShell = pkgs.writeShellApplication {
    name = "app-configs-seed-shell";
    runtimeInputs = [
      pkgs.chezmoi
      pkgs.coreutils
      pkgs.gitMinimal
    ];
    text = builtins.readFile ./scripts/seed-shell.sh;
  };
  folders = [
    "Projects"
    "Documents"
    "Downloads"
    "Pictures"
    "Pictures/Screenshots"
    "Scratch"
    "Scratch/temp"
    "Scratch/logs"
    "Scratch/benchmarks"
    "Scratch/reports"
    "Scratch/screenshots"
    "Archive"
    "Archive/projects"
    "Archive/snapshots"
    "Archive/imports"
    ".ssh"
  ];
in
{
  imports = [
    inputs.vicinae.homeManagerModules.default
    ../../modules/home/vicinae.nix
    ../../modules/home/profile.nix
    ../../modules/home/cli.nix
    ../../modules/home/default-apps.nix
    ../../modules/home/qmd-gpu.nix
    # Workload memory ceilings (T-0064): app.slice and the terminal budget.
    ../../modules/home/memory-limit.nix
    ../../modules/home/terminal-memory-limits.nix
    ../../modules/home/herdr-trial.nix
    # Window helpers with the Niri backend (T-0031); config.kdl binds the keys.
    ../../modules/home/niri-window-actions.nix
    ./dux.nix
  ];
  home.stateVersion = "26.11";
  home.sessionVariables = {
    DEV_ROOT = "${h}/Projects";
    SCRATCH_ROOT = "${h}/Scratch";
    ARCHIVE_ROOT = "${h}/Archive";
  };
  # Fontconfig is supplied by the graphical NixOS system.
  fonts.fontconfig.enable = false;
  home.packages =
    (with pkgs; [
      brave
      brightnessctl
      ghostty
      keepassxc
      kopia
      playerctl
      swaylock
      vscode
      wireplumber
      # Daily applications the owner named for Niri (T-0101, 2026-12-29).
      android-studio
      obsidian
      telegram-desktop
      # ADR-0098: 14 days from the first use, then keep or remove.
      mpv
      imv
      # Needed when the network is broken, and then nix run cannot fetch them.
      dnsutils
      mtr
      # What this repository's own checks, Git settings and mise tasks call
      # (compared with linux-desktop on 2026-12-30). GNOME-only parts, Go and
      # project-specific scanners stay out.
      actionlint
      basedpyright
      bats
      bubblewrap
      deadnix
      delta
      difftastic
      gitleaks
      lazygit
      lychee
      markdownlint-cli
      neovim
      nh
      nix-output-monitor
      nixfmt
      nvd
      p7zip
      pavucontrol
      ruff
      shellcheck
      shfmt
      statix
      unzip
      wget
      wl-clipboard
      # Daily developer tools from the shared dev profile. Its standalone Home
      # Manager update timers do not apply to the integrated system generation.
      php84
      php84.packages.composer
      nodejs_22
      pnpm
      # As in modules/home/dev.nix: the commit hook runs pytest and lizard, and
      # its type check must find both in the Python on PATH.
      (python3.withPackages (ps: [
        ps.lizard
        ps.pytest
      ]))
      uv
      gh
      keychain
      openssh
      seedShell
    ])
    ++ lib.optional config.myConfig.groups.go pkgs.go;

  # As on the GNOME profile: a user service, without the tray.
  services.syncthing = {
    enable = true;
    tray.enable = false;
  };

  xdg.configFile."niri/config.kdl" =
    let
      configText = builtins.readFile ./config.kdl;
      swaylockBinding = ''Super+Alt+L hotkey-overlay-title="Lock" { spawn "swaylock" "-f"; }'';
      veilaBinding = ''Super+Alt+L allow-when-locked=true hotkey-overlay-title="Lock" { spawn-sh ${builtins.toJSON lock}; }'';
    in
    if veila.enable then
      {
        text =
          assert lib.hasInfix swaylockBinding configText;
          lib.replaceStrings [ swaylockBinding ] [ veilaBinding ] configText;
      }
    else
      { source = ./config.kdl; };
  # app.slice is the capped workload group. Keep the idle controller and the
  # locker out of it: swayidle starts swaylock for idle, sleep and logind
  # locks, and the lock shortcut makes Niri start swaylock in an
  # app-niri-swaylock-<pid>.scope. Niri itself runs in session.slice.
  # Checked in a guest by nix/tests/niri-workload-isolation.nix.
  systemd.user.services.swayidle.Service.Slice = "session.slice";
  xdg.configFile."systemd/user/app-niri-swaylock-.scope.d/50-session-slice.conf".text = ''
    [Scope]
    Slice=session.slice
  '';
  programs.vicinae = {
    enableNumen = false;
    enableFirefoxIntegration = false;
    enableChromeIntegration = false;
    # An application chosen in the Vicinae window is otherwise a child of the
    # Vicinae server and stays in vicinae.service (T-0064, measured in the
    # graphical guest). With this prefix niri starts it, in an
    # app-niri-<command>-<pid>.scope of its own under app.slice.
    settings.providers.applications.preferences.launchPrefix = "niri msg action spawn --";
  };
  services.swayidle = {
    enable = true;
    events = {
      inherit lock;
    }
    // lib.optionalAttrs (!veila.enable) {
      before-sleep = lock;
    };
    timeouts = [
      {
        timeout = 300;
        command = lock;
      }
      {
        timeout = 600;
        command = "${niriAction} power-off-monitors";
        resumeCommand = "${niriAction} power-on-monitors";
      }
    ];
  };

  home.activation.checkNiriDirectories = lib.hm.dag.entryBefore [ "writeBoundary" ] ''
    if [[ -L "$HOME" || ! -d "$HOME" ]]; then
      echo "Expected a directory at the configured home" >&2
      exit 1
    fi
    for folder in ${lib.escapeShellArgs folders}; do
      if [[ -L "$HOME/$folder" || ( -e "$HOME/$folder" && ! -d "$HOME/$folder" ) ]]; then
        echo "Expected a directory at $HOME/$folder" >&2
        exit 1
      fi
    done
  '';
  home.activation.createNiriDirectories = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for folder in ${lib.escapeShellArgs folders}; do
      if [[ ! -d "$HOME/$folder" ]]; then
        run mkdir -m 0700 "$HOME/$folder"
      fi
    done
  '';
}
