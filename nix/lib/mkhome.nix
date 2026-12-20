{ inputs }:

{
  system,
  username,
  homeDirectory,
  stateVersion,
  modules,
  overlays ? [ ],
  extraSpecialArgs ? { },
}:

let
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
    overlays = [ (import ../overlays { inherit inputs; }) ] ++ overlays;
  };
in
inputs.home-manager.lib.homeManagerConfiguration {
  inherit pkgs;
  modules = modules ++ [
    {
      home = { inherit username homeDirectory stateVersion; };
      # Install the Home Manager CLI for standalone profiles.
      # See ops/validate-config.sh for the programs allowlist.
      programs.home-manager.enable = true;
    }
  ];
  # `username` is authoritative: it comes from the mkHome argument and wins over
  # any `username` a caller puts in extraSpecialArgs.
  extraSpecialArgs = extraSpecialArgs // {
    inherit inputs username;
  };
}
