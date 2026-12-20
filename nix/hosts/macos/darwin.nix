{ vars, ... }:
{
  # The imported Darwin modules configure system defaults and Homebrew.
  system.stateVersion = 5;
  # Leave Nix and its daemon to the existing installation. The bootstrap
  # uses Determinate Nix when Nix is missing.
  nix.enable = false;
  users.users.${vars.username}.home = vars.profiles.macos.homeDirectory;
  imports = [ ../../modules/darwin ];
}
