# Nix package for Veyak — wraps the prebuilt Flutter Linux release tarball.
#
# Build locally:
#   nix-build -E 'with import <nixpkgs> {}; callPackage ./package.nix {}'
#
# The tarball URL/sha256 are bumped by the release pipeline.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  gtk3,
  glib,
  cairo,
  pango,
  gdk-pixbuf,
  atk,
  libepoxy,
  libGL,
  xorg,
}:

stdenv.mkDerivation rec {
  pname = "veyak";
  version = "0.8.1";

  src = fetchurl {
    url = "https://github.com/iamdhakrey/veyak/releases/download/v${version}/veyak-linux-x86_64.tar.gz";
    # Updated by the release pipeline after the tarball is published.
    sha256 = lib.fakeSha256;
  };

  sourceRoot = "bundle";

  nativeBuildInputs = [ autoPatchelfHook ];

  buildInputs = [
    gtk3
    glib
    cairo
    pango
    gdk-pixbuf
    atk
    libepoxy
    libGL
    xorg.libX11
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/veyak $out/bin
    cp -r . $out/lib/veyak/
    ln -s $out/lib/veyak/veyak $out/bin/veyak

    mkdir -p $out/share/applications $out/share/icons/hicolor/256x256/apps
    cp ${../linux/com.iamdhakrey.veyak.desktop} $out/share/applications/com.iamdhakrey.veyak.desktop
    substituteInPlace $out/share/applications/com.iamdhakrey.veyak.desktop \
      --replace-fail "Exec=veyak" "Exec=$out/bin/veyak"
    cp ${../../assets/icon.png} $out/share/icons/hicolor/256x256/apps/veyak.png

    runHook postInstall
  '';

  meta = with lib; {
    description = "Blazing-fast, native, offline-first multi-protocol API studio";
    homepage = "https://github.com/iamdhakrey/veyak";
    license = licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "veyak";
  };
}
