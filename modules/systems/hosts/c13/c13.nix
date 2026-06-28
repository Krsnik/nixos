{ inputs, config, ... }:
{
  flake = {
    nixosConfigurations.c13 = inputs.nixpkgs.lib.nixosSystem {

      pkgs =
        let
          defaultAllowUnfreePredicate =
            pkg:
            builtins.elem (inputs.nixpkgs.lib.getName pkg) [
              ##########
              # System #
              ##########

              # Nvidia #
              "nvidia-x11"
              "nvidia-settings"
              # Cuda
              "cuda_cudart"
              "libcublas"
              "cuda_cccl"
              "cuda_nvcc"

              # Steam #
              "steam"
              "steam-original"
              "steam-run"
              "steam-unwrapped"

              # osu #
              "osu-lazer-bin"

              # VirtualBox #
              "Oracle_VM_VirtualBox_Extension_Pack"

              ###############################
              # Installed with Home Manager #
              ###############################
              "spotify"
              "vscode"
              "davinci-resolve"
              "vscode-extension-ms-python-vscode-pylance"
              "vscode-extension-github-copilot"
              "github-copilot-cli"

              # Work #
              # "citrix-workspace" # TODO: marked as broken
            ];
          allowUnfreePredicate = pkg: defaultAllowUnfreePredicate pkg; # TODO: || extraAllowUnfreePredicate pkg;
        in
        import inputs.nixpkgs {
          system = "x86_64-linux";

          config = {
            inherit allowUnfreePredicate;
            allowUnfree = false;
          };

          # TODO:
          overlays = [
            #   self.overlays.lib # add own lib
            #   self.overlays.pkgs # add all own packages
            #   self.overlays.unstable # add unstable branch
            #   # self.overlays.citrix_workspace # TODO: marked as broken

            inputs.nur.overlays.default
            inputs.vscode-extensions.overlays.default
            #   rhythia.overlays.default
          ];
          # ++ extraOverlays;
        };

      modules = [
        # Module from Inputs #
        inputs.disko.nixosModules.default
        inputs.impermanence.nixosModules.impermanence
        inputs.home-manager.nixosModules.home-manager

        # Common Desktop System Configuration Modules #
        config.flake.nixosModules.c13-hardware-configuration
        config.flake.nixosModules.c13-disko
        config.flake.nixosModules.audio
        config.flake.nixosModules.common
        config.flake.nixosModules.desktop
        config.flake.nixosModules.impermanence
        config.flake.nixosModules.nix
        config.flake.nixosModules.packages
        config.flake.nixosModules.printing
        config.flake.nixosModules.syncthing
        config.flake.nixosModules.virtualisation
        config.flake.nixosModules.vpn

        # Home Manager
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            users.kristian.imports = [
              # Host-Specialized Home #
              config.flake.homeModules.c13

              # Common Desktop Home Configuration Modules #
              config.flake.homeModules.bash
              config.flake.homeModules.default
              config.flake.homeModules.direnv
              config.flake.homeModules.emacs
              config.flake.homeModules.firefox
              config.flake.homeModules.fonts
              config.flake.homeModules.git
              config.flake.homeModules.gnome
              config.flake.homeModules.gpg
              config.flake.homeModules.jj
              config.flake.homeModules.keepassxc
              config.flake.homeModules.mpv
              config.flake.homeModules.nix-index-database
              config.flake.homeModules.obs-studio
              config.flake.homeModules.opencode
              config.flake.homeModules.packages
              config.flake.homeModules.spicetify
              config.flake.homeModules.starship
              config.flake.homeModules.thunderbird
              config.flake.homeModules.vscode
              config.flake.homeModules.zed
            ];
            backupFileExtension = "bak";
          };
        }

        {
          services.fprintd.enable = true; # use `fprintd-enroll` to add a fingerprint

          programs.bash.shellAliases = {
            nrs = "sudo nixos-rebuild switch --flake /etc/nixos#c13";
            nrb = "sudo nixos-rebuild boot --flake /etc/nixos#c13";
          };

          services.syncthing.settings = {
            devices = {
              "PC".id = "CSVMGRE-LEDIB6X-3ME5AAK-SAGLOZT-4V4DLTV-QVENHSF-G3US2MQ-AY42XQ6";
              "X1".id = "NQ3ILWR-IVXDJMJ-6UJ35ZW-RCIDFIJ-6OLVR7Z-5AFP4KQ-5GKIRYR-P3DFIQG";
              "T490".id = "NEVWVYV-FVIGVLD-IT6PRCO-KHRUWY3-ADNINYS-3JXKLNR-EFMVMML-YC26XQH";
            };

            folders."Sync".devices = [
              "PC"
              "X1"
              "T490"
            ];
            folders."Game Saves".devices = [
              "PC"
              "X1"
              "T490"
            ];
          };

          # This value determines the NixOS release from which the default
          # settings for stateful data, like file locations and database versions
          # on your system were taken. It`s perfectly fine and recommended to leave
          # this value at the release version of the first install of this system.
          # Before changing this value read the documentation for this option
          # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
          system.stateVersion = "24.05"; # Did you read the comment?
        }
      ];
    };
  };
}
