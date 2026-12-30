# TODO(niri-trial): pending test and removal, see T-0032.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # The installed system supplies sudo, nixos-rebuild and the verifier.
  maintenance = pkgs.writeShellScript "linux-niri-maintenance" (builtins.readFile ./maintenance.sh);
  command =
    name:
    pkgs.writeShellScriptBin "sys-${name}" ''
      export PATH=/run/wrappers/bin:/run/current-system/sw/bin:${lib.makeBinPath [ pkgs.jq ]}:"$PATH"
      exec ${maintenance} ${name} "$@"
    '';
in
{
  imports = [ ../../modules/nixos/desktop-stability.nix ];
  # Installed systems retain earlier boots even on a freshly created /var.
  # journald's disk-space limits still follow the size of the root filesystem.
  services.journald.settings.Journal.Storage = lib.mkDefault "persistent";
  assertions = [
    {
      assertion =
        config.boot.loader.systemd-boot.configurationLimit == null
        || config.boot.loader.systemd-boot.configurationLimit >= 2;
      message = "The Niri update command needs room for the working and staged boot entries.";
    }
  ];
  environment.systemPackages =
    map command [
      "install"
      "update"
      "readiness"
      "cleanup"
    ]
    ++ [
      # The one command after the first login, from any folder. `mise run
      # niri:setup` needs the checkout as folder, and mise must trust it first.
      (pkgs.writeShellScriptBin "niri-setup" ''
        exec bash "$HOME/Projects/app-configs/ops/niri/setup.sh" "$@"
      '')
    ];
}
