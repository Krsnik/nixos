{
  config,
  lib,
  pkgs,
  ...
}:
rec {
  programs.emacs = {
    enable = true;

    # Wrap Emacs to have the necessary dependencies for Doom Emacs
    overrides =
      let
        inherit (lib) makeBinPath;
        inherit (pkgs) symlinkJoin makeBinaryWrapper;

        makeSharePath = lib.makeSearchPathOutput "share" "share";

        doomPackageDependencies = with pkgs; [
          git
          fontconfig
          less
          ripgrep
          fd
          shellcheck
          marked
        ];
        doomDataDependencies = with pkgs; [
          nerd-fonts.symbols-only
        ];
      in
      self: super: {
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
    enable = programs.emacs.enable;
    # Need the graphical target, otherwise XAUTHORITY (used for password unlock) won't be set.
    startWithUserSession = "graphical";
    client = {
      enable = programs.emacs.enable;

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
  home =
    let
      inherit (builtins) concatStringsSep;
      inherit (pkgs) writeShellScript;

      doomemacsSourcePath = "${config.xdg.configHome}/emacs";
      doomemacsSource = pkgs.fetchFromGitHub {
        owner = "doomemacs";
        repo = "doomemacs";
        rev = "751ac6134b6abe204d9c514d300343b07b26da3c";
        hash = "sha256-9YmWw/AzUtKFvLlfO30eNfZDxBRnJvRwANojjd7YJjg=";
      };
    in
    rec {
      # Add doom binaries to PATH
      sessionPath = [
        "${doomemacsSource}/bin"
      ];

      # Give Doom Emacs a writable directory to write its settings to.
      sessionVariables = {
        "DOOMDIR" = "${config.xdg.configHome}/doom";
        "DOOMLOCALDIR" = "${config.xdg.dataHome}/doom";
      };

      file."${doomemacsSourcePath}" = {
        source = doomemacsSource;
        # https://github.com/zeorin/dotfiles/blob/de83d7831933b85e8bc2cbd8e8d342668d07e239/home-manager/home.nix#L24-L114
        onChange = "${writeShellScript "doom-change" ''
          export DOOMDIR="${sessionVariables."DOOMDIR"}"
          export DOOMLOCALDIR="${sessionVariables."DOOMLOCALDIR"}"
          export PATH=$PATH:"${concatStringsSep ":" config.home.sessionPath}";

          if [ ! -d "$DOOMLOCALDIR" ]; then
            doom install --no-env
          else
            doom sync -u
          fi
        ''}";
      };
    };
}
