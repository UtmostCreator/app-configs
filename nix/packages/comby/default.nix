# Upstream release binary: nixpkgs marks comby broken (OCaml `http` dependency
# unavailable for OCaml 4.14). Drop this package once nixpkgs builds it again.
{
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  sqlite,
  zlib,
  libev,
}:
let
  # nixpkgs removed pcre (EOL); the comby release still links PCRE 1.
  pcre = stdenv.mkDerivation rec {
    pname = "pcre";
    version = "8.45";
    src = fetchurl {
      url = "https://downloads.sourceforge.net/project/pcre/pcre/${version}/pcre-${version}.tar.bz2";
      hash = "sha256-Ta5v3NK7C7bDe1+Xwzwr6VTadDmFNpzdrDVG4yGL/7g=";
    };
    configureFlags = [
      "--enable-utf8"
      "--enable-unicode-properties"
    ];
  };
in
stdenvNoCC.mkDerivation rec {
  pname = "comby";
  version = "1.8.1";
  src = fetchurl {
    url = "https://github.com/comby-tools/comby/releases/download/${version}/comby-${version}-x86_64-linux";
    hash = "sha256-iu62Uerke7r9jJh7u+4AMxaWJXnyfaH69hgk1+YoPco=";
  };
  dontUnpack = true;
  dontStrip = true;
  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
  ];
  buildInputs = [
    sqlite
    zlib
    libev
    pcre
  ];
  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/comby"
    # The release links Debian's libpcre.so.3; pcre 8.x ships the same ABI as .so.1.
    patchelf --replace-needed libpcre.so.3 libpcre.so.1 "$out/bin/comby"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    [ "$("$out/bin/comby" -version)" = "$version" ]
  '';
  meta.platforms = [ "x86_64-linux" ];
}
