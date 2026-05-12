# microvm refers to microvm.nixosModules
{ config, lib, ... }:
let
  microVMService =
    {
      name,
      configuration ? { },
      shares ? [ ],
      forwardPorts ? [ ],
      vsockCid ? null,
      volumes ? [ ], # { label, mountPoint, size } volumes are impermanent
    }:
    let
      volumesDirectory = "/var/lib/microvms/${name}/volumes";
    in
    {
      config = {
        microvm = {
          preStart = ''
            mkdir -p ${volumesDirectory}
            rm -f ${volumesDirectory}/*.img
          '';

          vsock = lib.mkIf (vsockCid != null) {
            cid = vsockCid;
            ssh.enable = true;
          };

          inherit forwardPorts;

          volumes = map (volume: rec {
            inherit (volume) label mountPoint size;

            image = "${volumesDirectory}/${label}.img";
            autoCreate = true;
            fsType = "ext4";
          }) volumes;

          shares = [
            {
              source = "/nix/store";
              mountPoint = "/nix/.ro-store";
              tag = "ro-store";
              proto = "virtiofs";
            }
          ]
          ++ shares;

          interfaces = [
            {
              type = "user";
              id = "usernet";
              mac = "02:00:00:01:01:01";
            }
          ];
        };

        users.users."kristian" = {
          isNormalUser = true;
          hashedPassword = "$y$j9T$3iFGtNa/RdsK5p4r7UEJj.$DdNnW/Ol6RXYpHMuPQ2Z/hjyneGpHW5E7HniV.LXOc7";
          extraGroups = [ "wheel" ];
        };

        imports = [
          configuration
        ];
      };
    };
in
{
  imports = [
    (import ./jellyfin.nix {
      # TODO: depends on mount systemd units
      animePath = "/mnt/media/Anime";
      moviesPath = "/mnt/media/Movies";
      musicPath = "/mnt/media/Music";
      showsPath = "/mnt/media/Shows";
      youtubePath = "/mnt/media/YouTube";
      configPath = "/mnt/configs/jellyfin";
    })
  ];

  networking.firewall = {
    allowedTCPPorts = [
      8000
      9000
    ];
  };

  microvm.vms = {
    woodpecker-server = microVMService {
      name = "woodpecker-server";
      configuration = ./woodpecker-server.nix;
      forwardPorts = [
        {
          host.port = 8000;
          guest.port = 8000;
        }
        {
          host.port = 9000;
          guest.port = 9000;
        }
      ];
      vsockCid = 4241;
      # shares = [
      #   {
      #     tag = "woodpecker-server-data";
      #     source = "/mnt/configs/woodpecker-server";
      #     mountPoint = "/mnt/woodpecker-server";
      #     securityModel = "passthrough";
      #   }
      # ];
    };

    woodpecker-agents = microVMService {
      name = "woodpecker-agents";
      configuration = ./woodpecker-agents.nix;
      vsockCid = 4242;
      # shares = [
      #   {
      #     tag = "woodpecker-agent-data";
      #     source = "/mnt/configs/woodpecker-agent";
      #     mountPoint = "/etc/woodpecker";
      #     proto = "virtiofs";
      #   }
      # ];
      volumes = [
        {
          label = "var";
          mountPoint = "/var";
          size = 32 * 1024;
        }
      ];
    };

    # forgejo = microVMService {
    #   name = "forgejo";
    #   configuration = ./forgejo.nix;
    #   forwardPorts = [
    #     {
    #       host.port = 22222;
    #       guest.port = 22;
    #     }
    #     {
    #       host.port = 3000;
    #       guest.port = 3000;
    #     }
    #   ];
    #   vsockCid = 4243;
    #   shares = [
    #     {
    #       tag = "forgejo-data";
    #       source = "/mnt/configs/forgejo";
    #       mountPoint = config.services.forgejo.stateDir;
    #       proto = "virtiofs";
    #     }
    #     # {
    #     #   tag = "forgejo-git-ssh";
    #     #   source = "/mnt/home/git/.ssh";
    #     #   mountPoint = "${config.services.forgejo.stateDir}/git/.ssh";
    #     #   proto = "virtiofs";
    #     # }
    #   ];
    # };
  };
}
