{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.emacs =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        inherit (builtins) concatStringsSep;
        inherit (lib) makeBinPath;
        inherit (pkgs) symlinkJoin makeBinaryWrapper writeShellScript;

        doomemacsSource = inputs.doomemacsSource;

        makeSharePath = lib.makeSearchPathOutput "share" "share";

        doomPackageDependencies = with pkgs; [
          git
          fontconfig
          less
          ripgrep
          fd
          shellcheck
        ];

        doomDataDependencies = with pkgs; [
          nerd-fonts.symbols-only
        ];
      in
      {
        programs.emacs = {
          enable = true;

          # Wrap Emacs to have the necessary dependencies for Doom Emacs
          overrides = self: super: {
            emacs = symlinkJoin {
              name = super.emacs.name;
              paths = [ super.emacs ];
              nativeBuildInputs = [ makeBinaryWrapper ];
              postBuild = ''
                for program in "$out/bin/emacs" "$out/bin/emacsclient"; do
                  wrapProgram $program \
                    --prefix PATH : "${makeBinPath doomPackageDependencies}" \
                    --prefix XDG_DATA_DIRS : "${makeSharePath doomDataDependencies}"
                done
              '';
            };
          };
        };

        services.emacs = {
          enable = config.programs.emacs.enable;
          # Need the graphical target, otherwise XAUTHORITY (used for password unlock) won't be set.
          startWithUserSession = "graphical";
          client = {
            enable = config.programs.emacs.enable;

            arguments = [
              # Create a new frame instead of trying to use the current Emacs frame
              "--create-frame"

              # Editor to fallback to if the server is not running
              # If EDITOR is the empty string, start Emacs in daemon
              # mode and try connecting again
              "--alternate-editor="
            ];
          };
        };

        # Doom Emacs Resources
        # * https://tech.j4m3s.eu/posts/emacs-nix-setup/
        # * https://discourse.nixos.org/t/advice-needed-installing-doom-emacs/8806/9
        home = {
          # Add doom binaries to PATH
          sessionPath = [
            "${doomemacsSource}/bin"
          ];

          # Give Doom Emacs a writable directory to write its settings to.
          sessionVariables = {
            "DOOMDIR" = "${config.xdg.configHome}/doom";
            "DOOMLOCALDIR" = "${config.xdg.dataHome}/doom";
          };

          file."${config.xdg.configHome}/emacs" = {
            source = doomemacsSource;
            # https://github.com/zeorin/dotfiles/blob/de83d7831933b85e8bc2cbd8e8d342668d07e239/home-manager/home.nix#L24-L114
            onChange = "${writeShellScript "doom-change" ''
              export DOOMDIR="${config.home.sessionVariables."DOOMDIR"}"
              export DOOMLOCALDIR="${config.home.sessionVariables."DOOMLOCALDIR"}"
              export PATH=$PATH:${concatStringsSep ":" config.home.sessionPath}:${
                makeBinPath [ config.programs.emacs.finalPackage ]
              };

              if [ ! -d "$DOOMLOCALDIR" ]; then
                doom install --no-env
              fi

              doom sync -u
            ''}";
          };
        };
      };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/doom"
          ".local/share/doom"
        ];
      };
    };
  };
}
