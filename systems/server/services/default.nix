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
  };
}
