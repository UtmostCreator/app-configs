{
  # Default home aggregate (no GUI). Linux-cli and wsl import this directly.
  # linux-desktop and macos import ./gui.nix on top.
  imports = [
    ./cli.nix
    ./dev.nix
    ./ai-cli-updates.nix # hourly Claude Code + Codex self-updates (Linux)
    ./claude-remote-control.nix # 5-minute watchdog for claude-remote-control@ servers (Linux)
    ./codex-remote-control.nix # Codex remote-control daemon, 10-minute check, pairing prompt (Linux)
    ./audit.nix # weekly read-only ops/audit.sh --live timer (Linux)
    ./memory-limit.nix # RAM + swap cap on the systemd user app.slice (Linux)
    ./shell-packages.nix
    ./profile.nix # declares myConfig.profile (read by gui.nix). Option only;
    #               installs nothing unless a host sets it to "personal".
  ];
}
