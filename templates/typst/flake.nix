{
  description = "PLACEHOLDER";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = {
    self,
    nixpkgs,
  }: let
    supportedSystems = ["x86_64-linux" "x86_64-darwin" "aarch64-linux" "aarch64-darwin"];
    forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    pkgs = forAllSystems (system: nixpkgs.legacyPackages.${system});
  in rec {
    getTypstPackagePaths = forAllSystems (
      system: let
        attrsets = pkgs.${system}.lib.attrsets;
        lists = pkgs.${system}.lib.lists;
      in
        dir: let
          contents = builtins.readDir dir;
          subdirs = builtins.filter (x: x != null) (attrsets.mapAttrsToList (key: value:
            if value == "directory"
            then key
            else null)
          contents);
        in
          if (builtins.filter (x: x == "typst.toml") (builtins.attrNames contents)) == []
          then lists.flatten (builtins.map (subdir: getTypstPackagePaths.${system} "${dir}/${subdir}") subdirs)
          else [dir]
    );

    mkTypstPackageSet = forAllSystems (system: packagesData: let
      lists = pkgs.${system}.lib.lists;
      strings = pkgs.${system}.lib.strings;
    in
      pkgs.${system}.stdenvNoCC.mkDerivation {
        name = "";
        src = ./.;

        installPhase = ''
          ${
            strings.concatStringsSep "\n" (lists.flatten (lists.forEach (builtins.attrNames packagesData) (
              namespace: let
                srcs = packagesData.${namespace};
              in
                lists.forEach srcs (
                  s: let
                    packages = getTypstPackagePaths.${system} s;
                  in
                    lists.forEach packages (
                      package: let
                        p = (builtins.fromTOML (builtins.readFile "${package}/typst.toml")).package;
                      in ''
                        mkdir -p $out/${namespace}/${p.name}
                        cp -r ${package} $out/${namespace}/${p.name}
                      ''
                    )
                )
            )))
          }
        '';
      });

    mkTypstPackage = forAllSystems (system: {
      namespace,
      src,
    }: let
      inherit ((builtins.fromTOML (builtins.readFile "${src}/typst.toml")).package) name version;
    in
      pkgs.${system}.stdenvNoCC.mkDerivation {
        inherit name src;

        buildPhase = ''
          mkdir -p $out/${namespace}/${name}
          cp -r $src $out/${namespace}/${name}/${version}
        '';
      });

    mkTypstDerivation = forAllSystems (system: {
      src,
      name ? "main",
      entrypoint ? "main.typ",
      format ? "pdf",
      ppi ? null, # ignored if format is not png
      enablePreviewPackages ? false,
      fonts ? [], # TODO: Seems currently broken in Typst
      packages ? [],
      typstPackage ? pkgs.${system}.typst,
      previewPackagesRepository ? "${
        (pkgs.${system}.fetchFromGitHub {
          owner = "typst";
          repo = "packages";
          rev = "0a5370faafd3b0662310255c4f827f9f2f1425cb";
          sha256 = "J7dJnrTzBzj0DI9Y3G7RNAtgPdp6AmbQo5AhAw79L2U=";
        })
      }/packages",
    }: let
      validFormats = ["pdf" "png" "svg"];
      fmt =
        if builtins.elem format validFormats
        then format
        else throw "Invalid format. Choices: ${builtins.toString validFormats}";
      lists = pkgs.${system}.lib.lists;
      strings = pkgs.${system}.lib.strings;

      packagesRepos =
        if enablePreviewPackages
        then packages ++ [previewPackagesRepository]
        else packages;
    in
      pkgs.${system}.stdenvNoCC.mkDerivation {
        inherit name src;

        # Add the main package repository to the local cache as well extra packages from different sources.
        # Collitions result in build error.
        # This is done as Typst cannot access the internet in the sandbox.
        configurePhase = ''
          HOME=$(pwd)

          ${
            strings.concatStringsSep "\n" (
              lists.flatten (
                lists.forEach packagesRepos (
                  packagesRepo:
                    lists.forEach (getTypstPackagePaths.${system} packagesRepo) (
                      package: let
                        inherit ((builtins.fromTOML (builtins.readFile "${package}/typst.toml")).package) name version;
                        namespace = builtins.elemAt (lists.reverseList (strings.split "/" package)) 4;
                      in ''
                        mkdir -p $HOME/.cache/typst/packages/${namespace}/${name}
                        ln -s ${package} $HOME/.cache/typst/packages/${namespace}/${name}/${version}
                      ''
                    )
                )
              )
            )
          }
        '';

        nativeBuildInputs = [
          typstPackage
        ];

        buildPhase = ''
          typst compile --format ${fmt} ${
            if fmt == "png" && ppi != null
            then "--ppi ${builtins.toString ppi}"
            else ""
          }
          $src/${entrypoint} ${
            if builtins.elem fmt ["png" "svg"]
            then "${name}{n}" # 0-padded page-number
            else name
          }.${fmt}
        '';

        installPhase = ''
          mkdir $out
          install -m 444 ${name}*.${fmt} $out/
        '';
      });

    # `nix build`
    packages = forAllSystems (system: rec {
      default = mkTypstDerivation.${system} {
        src = ./src;
        enablePreviewPackages = true;
        format = "png";
        ppi = 144;
        packages = [polylux2];
      };

      polylux1 = mkTypstPackage.${system} {
        namespace = "local1";
        src = pkgs.${system}.fetchFromGitHub {
          owner = "andreasKroepelin";
          repo = "polylux";
          rev = "d9063c2c3f41561d376b41f776aa055ecdd7a7a3";
          sha256 = "jErxl2s2xez2huUwpsT6N1pZANvuZMdIt4taFOurCtU=";
        };
      };

      polylux2 = mkTypstPackage.${system} {
        namespace = "local2";
        src = pkgs.${system}.fetchFromGitHub {
          owner = "andreasKroepelin";
          repo = "polylux";
          rev = "84dfc1682dc4a1679d36fee14e986586040896d6";
          sha256 = "cXR/lcJoQcQX39G6m6qXm2Lp9qGRdOLsBS9VJfMKbGw=";
        };
      };

      polyluxSet = mkTypstPackageSet.${system} {
        "preview" = [
          polylux1
          polylux2
        ];
      };
    });

    # `nix fmt`
    formatter = forAllSystems (system: pkgs.${system}.alejandra);

    # `nix develop`
    devShells = forAllSystems (system: {
      default = pkgs.${system}.mkShellNoCC {
        packages = with pkgs.${system}; [
          typst
        ];
      };
    });
  };
}
