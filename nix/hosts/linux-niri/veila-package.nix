# TODO(niri-trial): use nixpkgs' Veila once the pinned version passes T-0032.
{
  lib,
  rustPlatform,
  fetchFromGitHub,
  makeWrapper,
  pkg-config,
  fontconfig,
  libxkbcommon,
  pam,
  systemd,
  wayland,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "veila";
  version = "0.6.0";

  src = fetchFromGitHub {
    owner = "naurissteins";
    repo = "Veila";
    tag = finalAttrs.version;
    hash = "sha256-4DOxOEv8jS2VSjD7/FAzV9cutJDQxyAId2eEhTJJwIs=";
  };
  cargoHash = "sha256-l5lD5GLBMhptuV+sxC+KlnhTvVDWaVQC/MWB4M8mb2A=";

  nativeBuildInputs = [
    makeWrapper
    pkg-config
  ];
  buildInputs = [
    libxkbcommon
    pam
    wayland
  ];
  cargoBuildFlags = [ "--workspace" ];
  cargoTestFlags = [ "--workspace" ];

  postInstall = ''
    install -Dm644 docs/man/veila.1 "$out/share/man/man1/veila.1"
    mkdir -p "$out/share/veila"
    cp -R assets/{fonts,icons,systemd,themes} "$out/share/veila/"
    wrapProgram "$out/bin/veila" \
      --set VEILA_ASSET_DIR "$out/share/veila" \
      --prefix PATH : "${
        lib.makeBinPath [
          fontconfig
          systemd
        ]
      }"
  '';

  meta = {
    description = "Wayland session locker";
    homepage = "https://naurissteins.com/veila";
    license = lib.licenses.gpl3Plus;
    mainProgram = "veila";
    platforms = lib.platforms.linux;
  };
})
