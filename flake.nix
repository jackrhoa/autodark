{
  description = "Automatic macOS dark mode driven by the ambient light sensor";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.11";

  outputs = { self, nixpkgs }:
    let
      systems = [ "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      overlays.default = final: prev: {
        autodark = final.callPackage ./package.nix { };
      };

      packages = forAllSystems (pkgs:
        let autodark = pkgs.callPackage ./package.nix { };
        in { inherit autodark; default = autodark; });

      darwinModules.default = ./module.nix;
    };
}
