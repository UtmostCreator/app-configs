{ stdenvNoCC, fetchurl }:
let
  release = builtins.fromJSON (builtins.readFile ./release.json);
  archive = release.archives.${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "codebase-memory-mcp-ui";
  inherit (release) version;
  src = fetchurl {
    inherit (archive) url;
    sha256 = archive.hash;
  };
  sourceRoot = ".";
  dontStrip = true; # Preserve embedded browser assets.
  installPhase = ''
    runHook preInstall
    install -Dm755 codebase-memory-mcp "$out/bin/codebase-memory-mcp"
    runHook postInstall
  '';
  # Reject a release that cannot start against this platform before activation.
  doInstallCheck = stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR/cbm-check-home"
    mkdir -p "$HOME"
    actual="$(timeout 10 "$out/bin/codebase-memory-mcp" --version)"
    if [ "$actual" != "codebase-memory-mcp $version" ]; then
      echo "Expected codebase-memory-mcp $version, got: $actual" >&2
      exit 1
    fi
    runHook postInstallCheck
  '';
}
