# Real installation, update, interruption and rollback of the standalone
# Home Manager setup, in a throwaway guest without a network (T-0097).
#
# Real: this repository and all of ops/, Nix, Home Manager, chezmoi, mise,
# lefthook and Git. Made up: the user alice, her files, the server the
# repository comes from (a local bare repository) and nix/flake.nix. That small
# flake has the same outputs with few packages, and takes its inputs from the
# guest's store, so a new version builds offline in seconds. So this does not
# prove that the packages of the real profiles build: the flake check does.
#
# Run: mise run test:guests
{
  pkgs,
  inputs,
  part, # update | interruption | recovery: guests that can run at the same time
}:
let
  inherit (pkgs) lib;
  # As GitHub serves them. With a `path:` input, Nix reads all 40,000 files of
  # nixpkgs again in every call, which takes 20 s in the guest.
  tarball =
    name:
    pkgs.runCommand "${name}.tar.gz" { } ''
      tar -C ${inputs.${name}} --transform 's,^\.,source,' --sort=name -c . | gzip -1 > "$out"
    '';
  # What alice's flake builds; evaluated here too, so that the guest has every
  # build input.
  flake = pkgs.writeText "flake.nix" ''
    {
      inputs = {
        nixpkgs.url = "tarball+file://${tarball "nixpkgs"}";
        home-manager.url = "tarball+file://${tarball "home-manager"}";
        home-manager.inputs.nixpkgs.follows = "nixpkgs";
        selection = { url = "path:./selection"; flake = false; };
        # The input that gets a new version.
        tool = { url = "git+file:///srv/tool"; flake = false; };
      };
      outputs = { self, nixpkgs, home-manager, selection, tool }: import ./acceptance.nix {
        inherit nixpkgs home-manager;
        version = nixpkgs.lib.fileContents "''${tool}/version";
      };
    }
  '';
  outputs = import ./home-acceptance-flake.nix {
    inherit (inputs) nixpkgs home-manager;
    version = "0";
  };
  home = outputs.homeConfigurations.linux-cli;
  repository =
    pkgs.runCommand "acceptance-repository"
      {
        nativeBuildInputs = [ pkgs.gitMinimal ];
      }
      ''
        export HOME=$TMPDIR GIT_AUTHOR_DATE=2001-01-01T00:00:00Z GIT_COMMITTER_DATE=2001-01-01T00:00:00Z
        cp -r --no-preserve=ownership ${../..} repo && chmod -R u+w repo && cd repo
        cp ${flake} nix/flake.nix
        cp ${./home-acceptance-flake.nix} nix/acceptance.nix
        rm nix/flake.lock
        sed -i 's/^  username = ".*";/  username = "alice";/' nix/vars/default.nix
        git init -q -b main && git add -A
        git -c user.name=fixture -c user.email=fixture@example.invalid commit -qm fixture
        git bundle create "$out" main
      '';
in
pkgs.testers.runNixOSTest {
  name = "home-acceptance-${part}";
  nodes.machine = {
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
      linger = true;
    };
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      substituters = lib.mkForce [ ];
    }
    // (
      if part == "recovery" then
        # A computer without the disk setting: sys-update asks for it, as a trusted user.
        { trusted-users = [ "alice" ]; }
      else
        # The system waits for the disk, and Nix does not trust alice (T-0081).
        { fsync-store-paths = true; }
    );
    environment.systemPackages = with pkgs; [
      git
      jq
      python3
      fish
      gitleaks
    ];
    # Part of the system, so that garbage collection in the guest leaves the files
    # of the host alone and deletes only what the guest made.
    system.extraDependencies = [
      repository
      (tarball "nixpkgs")
      (tarball "home-manager")
      inputs.nixpkgs.outPath
      inputs.home-manager.outPath
      pkgs.stdenv
      pkgs.stdenvNoCC
      home.activationPackage
      home.activationPackage.inputDerivation
      home.config.home.path.inputDerivation
      home.config.home-files.inputDerivation
    ]
    ++ lib.attrValues outputs.packages.x86_64-linux;
    virtualisation = {
      memorySize = 3072;
      cores = 4;
      diskSize = 8192;
      # Outside the build sandbox, QEMU would let the guest use the host's network.
      restrictNetwork = true;
      writableStore = true;
      # On the disk, as on a real computer: in memory, a power cut would lose it.
      writableStoreUseTmpfs = false;
      # The host's own list of duplicate files; Nix would read all of it.
      fileSystems."/nix/store/.links" = {
        fsType = "tmpfs";
        options = [ "mode=0755" ];
      };
    };
  };
  testScript = ''
    repository = "${repository}"
    part = "${part}"
  ''
  + builtins.readFile ./home-acceptance.py;
}
