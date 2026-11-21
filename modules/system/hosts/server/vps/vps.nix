{
  flake = {
    nixosModules.vps = {
      networking = {
        hostName = "vps";
        firewall = {
          enable = true;
          allowPing = false;
        };
      };

      nix = {
        gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 14d";
        };
        # Collect garbage while copying a deploy instead of filling the disk.
        settings = {
          min-free = 3 * 1024 * 1024 * 1024;
          max-free = 8 * 1024 * 1024 * 1024;
        };
      };

      # IPv6 is off on purpose: Gandi hands out addresses from a /64 shared with other customers,
      # and Spamhaus lists IPv6 per /64, so a neighbour's spam lands our mail in spam folders.
      services.postfix.settings.main.inet_protocols = "ipv4";

      boot.loader.grub.configurationLimit = 10;
      services.journald.extraConfig = "SystemMaxUse=200M";
      # rspamd and a deploy's nix-daemon can peak together; without swap that ends in the OOM killer.
      swapDevices = [
        {
          device = "/var/lib/swapfile";
          size = 1024;
        }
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

      # This value determines the NixOS release from which the default
      # settings for stateful data, like file locations and database versions
      # on your system were taken. It`s perfectly fine and recommended to leave
      # this value at the release version of the first install of this system.
      # Before changing this value read the documentation for this option
      # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
      system.stateVersion = "24.05"; # Did you read the comment?
    };
  };
}
