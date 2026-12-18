{ lib, stdenv, replaceVars }:

stdenv.mkDerivation (finalAttrs: {
  pname = "autodark";
  version = "0.3.0";
  src = ./autodark.m;
  dontUnpack = true;

  infoPlist = replaceVars ./Info.plist { inherit (finalAttrs) version; };

  buildPhase = ''
    runHook preBuild
    mkdir -p autodark.app/Contents/MacOS
    install -m644 $infoPlist autodark.app/Contents/Info.plist
    $CC -O2 -Wall -fobjc-arc -o autodark.app/Contents/MacOS/autodark $src \
      -framework Cocoa -framework IOKit -framework ServiceManagement
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/Applications $out/bin
    cp -R autodark.app $out/Applications/
    ln -s ../Applications/autodark.app/Contents/MacOS/autodark $out/bin/autodark
    runHook postInstall
  '';

  meta = {
    description = "Switch macOS between light and dark mode using the ambient light sensor";
    mainProgram = "autodark";
    platforms = lib.platforms.darwin;
  };
})
