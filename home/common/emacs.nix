{
  pkgs,
  ...
}:
rec {
  programs.emacs = {
    enable = true;
  };

  home.packages = with pkgs; [
    # Needed by Doom Emacs (see: `doom doctor`)
    ripgrep
    fd
    nerd-fonts.symbols-only
  ];

  services.emacs = {
    enable = programs.emacs.enable;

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

  # Doom Emacs: https://tech.j4m3s.eu/posts/emacs-nix-setup/
  home = {
    file.".emacs.d".source = pkgs.fetchFromGitHub {
      owner = "doomemacs";
      repo = "doomemacs";
      rev = "751ac6134b6abe204d9c514d300343b07b26da3c";
      hash = "sha256-9YmWw/AzUtKFvLlfO30eNfZDxBRnJvRwANojjd7YJjg=";
    };

    # Add doom binaries to PATH
    sessionPath = [
      "$HOME/.emacs.d/bin"
    ];

    # Doom Emcs expectds '.emacs.d' to be writable.
    # This is not possible, since '.emacs.d' is declaratively managed.
    # Give Doom Emacs a different directory to write its settings to.
    sessionVariables = rec {
      "DOOMLOCALDIR" = "$HOME/.local/share/doomemacs";
      "DOOMPROFILELOADFILE" = "${DOOMLOCALDIR}/profiles/load.el";
    };
  };
}
