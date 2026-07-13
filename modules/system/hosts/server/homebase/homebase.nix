{ self, ... }: {
  flake = {
    nixosModules.homebase = { pkgs, ... }: {

      system.stateVersion = "23.05";

      networking.hostName = "pi";
      networking.firewall.enable = true;
      networking.firewall.allowPing = false;

      nix.settings = {
        experimental-features = "nix-command flakes";
        auto-optimise-store = true;
        trusted-users = [
          "root"
          "@wheel"
        ];
      };

      nixpkgs.overlays = [
        self.overlays.nginx-with-libressl
      ];

      security.sudo = {
        enable = true;
        execWheelOnly = true;
        wheelNeedsPassword = false; # So we don't have to set a password for our user
      };

      environment.systemPackages = with pkgs; [
        git
        magic-wormhole
      ];

      time.timeZone = "Europe/Vienna";

      i18n.defaultLocale = "en_US.UTF-8";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "de_AT.UTF-8";
        LC_IDENTIFICATION = "de_AT.UTF-8";
        LC_MEASUREMENT = "de_AT.UTF-8";
        LC_MONETARY = "de_AT.UTF-8";
        LC_NAME = "de_AT.UTF-8";
        LC_NUMERIC = "de_AT.UTF-8";
        LC_PAPER = "de_AT.UTF-8";
        LC_TELEPHONE = "de_AT.UTF-8";
        LC_TIME = "de_AT.UTF-8";
      };

      users = {
        mutableUsers = false; # Disallow creation of new users and groups

        users."kristian" = {
          isNormalUser = true;
          extraGroups = [ "wheel" ];
          openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
          ];
        };
      };
    };
  };
}
