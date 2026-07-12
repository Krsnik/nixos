{ inputs, ... }: {
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    homeModules.gpg = { pkgs, ... }: {
      programs.gpg.enable = true;

      programs.ssh = {
        settings = {
          "Host *" = {
            IdentityAgent = "\${XDG_RUNTIME_DIR}/gnupg/S.gpg-agent.ssh";
          };
        };
      };

      services.gpg-agent =
        let
          oneDay = 60 * 60 * 24;
        in
        {
          enable = true;

          pinentry.package = pkgs.pinentry-gnome3;

          enableSshSupport = true;
          sshKeys = [ "A0B5D579ECACC45C51B2B38E317D346182083CD8" ];

          # The amount of time a key is kept in the cache before it is removed.
          # The timer is reset after each use within that window.
          defaultCacheTtl = oneDay;
          defaultCacheTtlSsh = oneDay;

          # The maximum amount after which the passphrase has to be retyped,
          # even if the key is still cached.
          maxCacheTtl = oneDay;
          maxCacheTtlSsh = oneDay;
        };

      # Disable gnome-keyring-ssh for gpg-agent to work
      # https://github.com/NixOS/nixpkgs/issues/101616
      xdg.configFile."autostart/gnome-keyring-ssh.desktop".text = ''
        [Desktop Entry]
        Type=Application
        Hidden=true
      '';
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          {
            directory = ".gnupg";
            mode = "0700";
          }
        ];
      };
    };
  };
}
