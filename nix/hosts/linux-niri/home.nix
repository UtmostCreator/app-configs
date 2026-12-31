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
  # Set in the command itself: this host does not load home.sessionVariables.
  # No usage data, and no update notice that suggests a second copy (ADR-0031).
  maestro = pkgs.symlinkJoin {
    name = "maestro-${pkgs.maestro.version}";
    paths = [ pkgs.maestro ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/maestro \
        --set MAESTRO_CLI_NO_ANALYTICS 1 \
        --set MAESTRO_DISABLE_UPDATE_CHECK true
    '';
  };
  dockedDisplay = pkgs.writeShellApplication {
    name = "niri-docked-display";
    runtimeInputs = [
      pkgs.jq
      pkgs.niri
    ];
    text = ''
      outputs=$(niri msg --json outputs)
      laptop=$(jq -r 'keys | map(select(startswith("eDP-"))) | if length == 1 then .[0] else empty end' <<< "$outputs")
      [[ -n "$laptop" ]] || exit 0
      dell=$(jq -r 'to_entries[] | select(.value.model == "DELL S3425DW" and .value.logical != null) | .key' <<< "$outputs")
      laptop_enabled=$(jq -r --arg laptop "$laptop" '.[$laptop].logical != null' <<< "$outputs")

      # A stale compositor output is insufficient to turn off the laptop panel.
      if [[ -n "$dell" && "$dell" != *$'\n'* ]]; then
        for status in /sys/class/drm/card*-"$dell"/status; do
          if [[ -r "$status" && $(<"$status") == connected ]]; then
            if [[ "$laptop_enabled" == true ]]; then
              niri msg action focus-monitor "$dell"
              niri msg output "$laptop" off
            fi
            exit 0
          fi
        done
      fi

      if [[ "$laptop_enabled" == false ]]; then
        niri msg output "$laptop" on
      fi
    '';
  };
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
    ../../modules/home/herdr.nix
    # Background jobs moved over from the GNOME desktop (owner, 2026-12-31): the
    # weekly read-only audit, the AI CLI updaters with the login check, and the
    # remote-control watchers. The updaters and watchers skip until a
    # self-installed claude or codex exists in ~/.local/bin; the Nix packages
    # in system.nix are updated by sys-update.
    ../../modules/home/audit.nix
    ../../modules/home/ai-cli-updates.nix
    ../../modules/home/claude-remote-control.nix
    ../../modules/home/codex-remote-control.nix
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
      # just and osv-scanner are what `just doctor` of advanced-gym needs.
      just
      osv-scanner
      hyperfine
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
      repomix
      ruff
      scc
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
      # Books to Markdown (markdown-tools/convert.sh in the personal library).
      calibre
      pandoc
      poppler-utils
      # Drag files from Yazi into a browser upload area: Ctrl+D
      # (home/dot_config/yazi/keymap.toml).
      ripdrag
      gh
      keychain
      openssh
      seedShell
    ])
    # Android development, personal only (ADR-0026). Gradle 8.13 of advanced-gym
    # runs on JDK 17 or 21, not Studio's bundled 25; Maestro runs its UI flows.
    ++ lib.optionals (config.myConfig.profile == "personal") [
      pkgs.android-studio
      pkgs.jdk21
      maestro
    ]
    ++ lib.optional config.myConfig.groups.go pkgs.go;

  # As on the GNOME profile: a user service, without the tray.
  services.syncthing = {
    enable = true;
    tray.enable = false;
  };

  xdg.configFile."niri/config.kdl" =
    let
      configText = builtins.readFile ./config.kdl;
      # Both lock shortcuts must follow the selected locker.
      swaylockBinding = ''hotkey-overlay-title="Lock" { spawn "systemctl" "--user" "start" "niri-swaylock.service"; }'';
      veilaBinding = ''allow-when-locked=true hotkey-overlay-title="Lock" { spawn-sh ${builtins.toJSON lock}; }'';
    in
    if veila.enable then
      {
        text =
          assert lib.hasInfix swaylockBinding configText;
          lib.replaceStrings [ swaylockBinding ] [ veilaBinding ] configText;
      }
    else
      { source = ./config.kdl; };
  xdg.configFile."swaylock/config".text = ''
    color=111111
    font=monospace
    indicator-idle-visible
    show-keyboard-layout
    indicator-radius=72
    indicator-thickness=5
    inside-color=111111
    ring-color=66788a
    key-hl-color=79d4d4
    ring-wrong-color=d26666
    text-wrong-color=ffffff
  '';
  # On this laptop, the output-profile trial left the panel off after unplug.
  systemd.user.services.niri-docked-display = {
    Unit = {
      ConditionEnvironment = "NIRI_SOCKET";
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = lib.getExe dockedDisplay;
      TimeoutStartSec = "5s";
    };
  };
  systemd.user.timers.niri-docked-display = {
    Unit.PartOf = [ "graphical-session.target" ];
    Timer = {
      OnActiveSec = "1s";
      OnUnitInactiveSec = "2s";
      AccuracySec = "500ms";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
  # Niri 26.12 gives every spawned command the same scope prefix. Keep
  # the fallback locker outside app.slice without exempting other apps.
  systemd.user.services.swayidle.Service.Slice = "session.slice";
  systemd.user.services.niri-swaylock = lib.mkIf (!veila.enable) {
    Unit = {
      Description = "Lock the Niri session";
      PartOf = [ "graphical-session.target" ];
      Requisite = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe pkgs.swaylock;
      Slice = "session.slice";
    };
  };
  programs.vicinae = {
    enableNumen = false;
    enableFirefoxIntegration = false;
    enableChromeIntegration = false;
    # An application chosen in the Vicinae window is otherwise a child of the
    # Vicinae server and stays in vicinae.service (T-0064, measured in the
    # graphical guest). With this prefix niri starts it in a
    # niri-spawn-<pid>.scope of its own under app.slice.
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
