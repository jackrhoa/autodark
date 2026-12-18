{ lib, stdenv }:

stdenv.mkDerivation {
  pname = "autodark";
  version = "0.2.0";
  src = ./autodark.m;
  dontUnpack = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -fobjc-arc -o autodark $src -framework Cocoa -framework IOKit
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 autodark $out/bin/autodark
    runHook postInstall
  '';

  meta = {
    description = "Switch macOS between light and dark mode using the ambient light sensor";
    mainProgram = "autodark";
    platforms = lib.platforms.darwin;
  };
}
