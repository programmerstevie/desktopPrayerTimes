{
  inputs.nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-26.11";

  outputs = { nixpkgs, ... }:
  let
    forAllSystems = f: nixpkgs.lib.genAttrs
      [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ]
      (system: f nixpkgs.legacyPackages.${system});
    pkgJson = builtins.fromJSON (builtins.readFile ./package.json);
  in {
    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = [ pkgs.nodejs-slim_24 pkgs.pnpm pkgs.electron ];
        ELECTRON_OVERRIDE_DIST_PATH = "${pkgs.electron}/bin";
        npm_config_manage_package_manager_versions = "false";
      };
    });

    packages = forAllSystems (pkgs: {
      default = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = pkgJson.name;
        version = pkgJson.version;
        src = pkgs.lib.cleanSource ./.;

        nativeBuildInputs = with pkgs; [
          nodejs-slim_24 pnpm pnpmConfigHook zip makeWrapper copyDesktopItems
        ];

        pnpmDeps = pkgs.fetchPnpmDeps {
          inherit (finalAttrs) pname version src;
          pnpm = pkgs.pnpm;
          fetcherVersion = 4;
          hash = "sha256-LFoAZywGsEQtHz/PFeWra7TmCwkAHSwWzcouQML7Esw=";
        };

        env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
        env.npm_config_manage_package_manager_versions = "false";

        buildPhase = ''
          runHook preBuild
          export HOME=$TMPDIR
          export ELECTRON_ZIP_DIR=$TMPDIR/zips
          mkdir -p $ELECTRON_ZIP_DIR
          cp -r ${pkgs.electron.dist} $TMPDIR/dist
          chmod -R u+w $TMPDIR/dist
          version=$(node -p "require('electron/package.json').version")
          arch=$(node -p process.arch)
          (cd $TMPDIR/dist && zip -qr $ELECTRON_ZIP_DIR/electron-v$version-linux-$arch.zip .)
          substituteInPlace forge.config.js --replace-fail \
            "asar: true," "asar: true, electronZipDir: process.env.ELECTRON_ZIP_DIR,"
          node node_modules/@electron-forge/cli/dist/electron-forge.js package
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p $out/share/app
          cp -r out/*/resources/app.asar* $out/share/app/
          install -Dm644 images/icon.png $out/share/pixmaps/${finalAttrs.pname}.png
          makeWrapper ${pkgs.lib.getExe pkgs.electron} $out/bin/${finalAttrs.pname} \
            --add-flags $out/share/app/app.asar \
            --set ELECTRON_FORCE_IS_PACKAGED 1
          runHook postInstall
        '';

        desktopItems = [
          (pkgs.makeDesktopItem {
            name = finalAttrs.pname;
            desktopName = pkgJson.productName;
            exec = finalAttrs.pname;
            icon = finalAttrs.pname;
          })
        ];
      });
    });
  };
}
