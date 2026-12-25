# The outputs of the small flake in the home-acceptance guest.
{
  nixpkgs,
  home-manager,
  version,
}:
let
  system = "x86_64-linux";
  pkgs = nixpkgs.legacyPackages.${system};
  home = home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = [
      (
        { lib, ... }:
        let
          # The test holds or fails the activation here, at an exact moment.
          stop = lib.concatMapStrings (point: ''
            if [[ -e /srv/control/fail-${point} ]]; then echo "acceptance: fault at ${point}" >&2; exit 1; fi
            if [[ -e /srv/control/hold-${point} ]]; then
              : > /srv/control/holding
              while [[ -e /srv/control/hold-${point} ]]; do sleep 0.1; done
            fi
          '');
        in
        {
          home = {
            username = "alice";
            homeDirectory = "/home/alice";
            stateVersion = "24.11";
            packages = [ (pkgs.writeShellScriptBin "acceptance-tool" "echo ${version}") ];
            file.".config/acceptance/managed".text = "version ${version}\n";
            activation = {
              acceptanceFiles = lib.hm.dag.entryBetween [ "installPackages" ] [ "linkGeneration" ] (stop [
                "files"
              ]);
              acceptanceEnd = lib.hm.dag.entryAfter [ "installPackages" ] (stop [ "end" ]);
            };
          };
          programs.home-manager.enable = true;
          manual.manpages.enable = false;
        }
      )
    ];
  };
in
{
  packages.${system} = {
    inherit (pkgs) chezmoi mise lefthook;
    home-manager = home-manager.packages.${system}.default;
  };
  checks.${system}.home = home.activationPackage;
  homeConfigurations.linux-cli = home;
}
