{
  lib,
  inputs,
  ...
}:
let
  microVMService =
    {
      name,
      configuration ? { },
      shares ? [ ],
      forwardPorts ? [ ],
      vsockCid ? null,
      volumes ? [ ], # { label, mountPoint, size (MiB) } volumes are impermanent
      devices ? [ ],
      credentialFiles ? { },
    }:
    let
      volumesDirectory = "/var/lib/microvms/${name}/volumes";
    in
    {
      extraModules = [
        inputs.sops-nix.nixosModules.default
      ];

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

          inherit forwardPorts devices credentialFiles;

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
          extraGroups = [
            "wheel"
            "keys"
          ];
        };

        sops = {
          defaultSopsFile = ../../../secrets/server.sops.yaml;

          age = {
            # sshKeyPaths = [ "/run/ssh/ssh_host_ed25519_key" ];
            keyFile = "/var/lib/sops-nix/key.txt";
            generateKey = false;
          };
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
      configPath = "/mnt/services/jellyfin";
    })
  ];

  networking.firewall = {
    allowedTCPPorts = [
      8000
      9000
      50090
    ];
  };

  microvm.vms = {
    anki-sync-server = microVMService {
      name = "anki-sync-server";
      configuration = import ./anki-sync-server.nix {
        passwordFiles = {
          kristian = "/run/secrets/anki-sync-server/kristian";
        };
      };
      vsockCid = 4242;
      credentialFiles = {
        sops_key = "/var/lib/sops-nix/key.txt";
      };
      shares = [
        {
          tag = "anki-sync-server-data";
          source = "/mnt/services/anki-sync-server";
          mountPoint = "/var/lib/anki-sync-server";
          proto = "virtiofs";
        }
        {
          tag = "anki-sync-server-sops";
          source = "/var/lib/sops-nix";
          mountPoint = "/var/lib/sops-nix";
          proto = "virtiofs";
          readOnly = true;
        }
      ];
      forwardPorts = [
        {
          host.port = 50090;
          guest.port = 27701;
        }
      ];
    };

    # jellyfin = microVMService {
    #   name = "jellyfin";
    #   configuration = ./jellyfin.nix;
    #   forwardPorts = [
    #     {
    #       host.port = 8096;
    #       guest.port = 8096;
    #     }
    #   ];
    #   vsockCid = 4241;
    #   volumes = [
    #     {
    #       label = "cache";
    #       mountPoint = "/cache";
    #       size = 5 * 1024;
    #     }
    #   ];
    #   shares = [
    #     {
    #       tag = "jellyfin-data";
    #       source = "/mnt/services/jellyfin";
    #       mountPoint = "/var/lib/jellyfin";
    #       proto = "virtiofs";
    #     }
    #     {
    #       tag = "jellyfin-media-Anime";
    #       source = "/mnt/media/Anime";
    #       mountPoint = "/media/Anime";
    #       readOnly = true;
    #     }
    #     {
    #       tag = "jellyfin-media-Movies";
    #       source = "/mnt/media/Movies";
    #       mountPoint = "/media/Movies";
    #       readOnly = true;

    #     }
    #     {
    #       tag = "jellyfin-media-Music";
    #       source = "/mnt/media/Music";
    #       mountPoint = "/media/Music";
    #       readOnly = true;
    #     }
    #     {
    #       tag = "jellyfin-media-Shows";
    #       source = "/mnt/media/Shows";
    #       mountPoint = "/media/Shows";
    #       readOnly = true;
    #     }
    #     {
    #       tag = "jellyfin-media-YouTube";
    #       source = "/mnt/media/YouTube";
    #       mountPoint = "/media/YouTube";
    #       readOnly = true;
    #     }
    #   ];
    #   devices = [
    #     {
    #       bus = "pci";
    #       path = "0000:00:05.0"; # Audio device [0403]: NVIDIA Corporation GP106 High Definition Audio Controller
    #     }
    #     {
    #       bus = "pci";
    #       path = "0000:00:06.0"; # VGA compatible controller [0300]: NVIDIA Corporation GP106 [GeForce GTX 1060 3GB]
    #     }
    #   ];
    # };
    #   woodpecker-server = microVMService {
    #     name = "woodpecker-server";
    #     configuration = ./woodpecker-server.nix;
    #     forwardPorts = [
    #       {
    #         host.port = 8000;
    #         guest.port = 8000;
    #       }
    #       {
    #         host.port = 9000;
    #         guest.port = 9000;
    #       }
    #     ];
    #     vsockCid = 4241;
    #     # shares = [
    #     #   {
    #     #     tag = "woodpecker-server-data";
    #     #     source = "/mnt/configs/woodpecker-server";
    #     #     mountPoint = "/mnt/woodpecker-server";
    #     #     securityModel = "passthrough";
    #     #   }
    #     # ];
    #   };

    #   woodpecker-agents = microVMService {
    #     name = "woodpecker-agents";
    #     configuration = ./woodpecker-agents.nix;
    #     vsockCid = 4242;
    #     # shares = [
    #     #   {
    #     #     tag = "woodpecker-agent-data";
    #     #     source = "/mnt/configs/woodpecker-agent";
    #     #     mountPoint = "/etc/woodpecker";
    #     #     proto = "virtiofs";
    #     #   }
    #     # ];
    #     volumes = [
    #       {
    #         label = "var";
    #         mountPoint = "/var";
    #         size = 32 * 1024;
    #       }
    #     ];
    #   };

    #   # forgejo = microVMService {
    #   #   name = "forgejo";
    #   #   configuration = ./forgejo.nix;
    #   #   forwardPorts = [
    #   #     {
    #   #       host.port = 22222;
    #   #       guest.port = 22;
    #   #     }
    #   #     {
    #   #       host.port = 3000;
    #   #       guest.port = 3000;
    #   #     }
    #   #   ];
    #   #   vsockCid = 4243;
    #   #   shares = [
    #   #     {
    #   #       tag = "forgejo-data";
    #   #       source = "/mnt/configs/forgejo";
    #   #       mountPoint = config.services.forgejo.stateDir;
    #   #       proto = "virtiofs";
    #   #     }
    #   #     # {
    #   #     #   tag = "forgejo-git-ssh";
    #   #     #   source = "/mnt/home/git/.ssh";
    #   #     #   mountPoint = "${config.services.forgejo.stateDir}/git/.ssh";
    #   #     #   proto = "virtiofs";
    #   #     # }
    #   #   ];
    #   # };
  };
}
