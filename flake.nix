{
  inputs.nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-26.11";

  outputs = { nixpkgs, ... }:
  let
    forAllSystems = f: nixpkgs.lib.genAttrs
      [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ]
      (system: f nixpkgs.legacyPackages.${system});
  in {
    devShells = forAllSystems (pkgs: {
      default =
        let
          pkgJson = builtins.fromJSON (builtins.readFile ./package.json);
          major = builtins.head
            (builtins.match "pnpm@([0-9]+)[.].*" pkgJson.packageManager);
        in pkgs.mkShell {
          packages = [
            pkgs.nodejs-slim_24
            (if pkgJson ? packageManager then pkgs."pnpm_${major}" else pkgs.pnpm)
          ];
          npm_config_manage_package_manager_versions = "false";
        };
    });
  };
}
