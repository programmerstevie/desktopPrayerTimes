{
  inputs.nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-26.11";

  outputs = { nixpkgs, ... }:
  let
    forAllSystems = f: nixpkgs.lib.genAttrs
      [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ]
      (system: f nixpkgs.legacyPackages.${system});

    pkgJson = builtins.fromJSON (builtins.readFile ./package.json);

    pnpmFor = pkgs:
      if pkgJson ? packageManager
      then pkgs."pnpm_${builtins.head
        (builtins.match "pnpm@([0-9]+)[.].*" pkgJson.packageManager)}"
      else pkgs.pnpm;
  in {
    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [ pkgs.nodejs-slim_24 (pnpmFor pkgs) pkgs.electron ];
        ELECTRON_OVERRIDE_DIST_PATH = "${pkgs.electron}/bin";
        npm_config_manage_package_manager_versions = "false";
      };
    });

    packages = forAllSystems (pkgs: {
      default = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = pkgJson.name;
        version = pkgJson.version;
        src = pkgs.lib.cleanSource ./.;

        nativeBuildInputs = [
          pkgs.nodejs-slim_24
          (pnpmFor pkgs)
          pkgs.pnpmConfigHook
          pkgs.makeWrapper
          pkgs.copyDesktopItems
        ];

        pnpmDeps = pkgs.fetchPnpmDeps {
          inherit (finalAttrs) pname version src;
          pnpm = pnpmFor pkgs;
          fetcherVersion = 4;
          hash = "sha256-LFoAZywGsEQtHz/PFeWra7TmCwkAHSwWzcouQML7Esw=";
        };

        env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
        env.npm_config_manage_package_manager_versions = "false";

        buildPhase = ''
          runHook preBuild
          pnpm run package
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p $out/share/app
          cp -r . $out/share/app
          makeWrapper ${pkgs.lib.getExe pkgs.electron} $out/bin/${finalAttrs.pname} \
            --add-flags $out/share/app \
            --set ELECTRON_FORCE_IS_PACKAGED 1
          runHook postInstall
        '';

        desktopItems = [
          (pkgs.makeDesktopItem {
            name = finalAttrs.pname;
            desktopName = finalAttrs.pname;
            exec = finalAttrs.pname;
          })
        ];
      });
    });
  };
}
