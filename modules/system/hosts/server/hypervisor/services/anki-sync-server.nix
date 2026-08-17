{
  inputs,
  self,
  config,
  ...
}:
{
  flake = {
    nixosModules.anki-sync-server =
      let
        configuration = { config, lib, ... }: {
          imports = [
            inputs.sops-nix.nixosModules.default
          ];

          sops = {
            useSystemdActivation = true;
            gnupg.sshKeyPaths = [ ];
            age = {
              keyFile = "/run/credentials/@system/SOPS_AGE_KEY";
              sshKeyPaths = [ ];
            };
            secrets."services/anki-sync-server/kristian" = {
              sopsFile = "${self}/secrets/hypervisor.sops.yaml";
              owner = config.users.users.anki-sync.name;
            };
          };

          users = {
            users.anki-sync = {
              isSystemUser = true;
              description = "Anki Sync Server user";
              group = config.users.groups.anki-sync.name;
            };

            groups.anki-sync = { };
          };

          # ensure config.services.anki-sync-server.baseDirectory exists and is owned by the user
          system.activationScripts.anki-sync-dir.text = ''
            mkdir -p '${config.services.anki-sync-server.baseDirectory}'
            chown -R '${config.users.users.anki-sync.name}' '${config.services.anki-sync-server.baseDirectory}'
          '';

          # override the unit to run as that user and point base directory to the external path
          systemd.services."anki-sync-server".serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = config.users.users.anki-sync.name;
          };

          services.anki-sync-server = {
            enable = true;

            address = "::";
            port = 27701;
            openFirewall = true;

            baseDirectory = "/var/lib/anki-sync-server";

            users = [
              rec {
                username = "kristian";
                passwordFile = config.sops.secrets."services/anki-sync-server/${username}".path;
              }
            ];
          };
        };
      in
      { config, lib, ... }:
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

              imports = [
                self.nixosModules.remote-deploy
                configuration
              ];
            };
          };

        vms = {
          anki-sync-server = microVMService {
            name = "anki-sync-server";
            configuration = configuration;
            vsockCid = 4242;
            credentialFiles = {
              SOPS_AGE_KEY = "/var/lib/sops-nix/key.txt";
            };
            shares = [
              {
                tag = "anki-sync-server-data";
                source = "/mnt/services/anki-sync-server";
                mountPoint = "/var/lib/anki-sync-server";
                proto = "virtiofs";
              }
            ];
            forwardPorts = [
              {
                host.port = 22000;
                guest.port = 22;
              }
              {
                host.port = 50090;
                guest.port = 27701;
              }
            ];
          };
        };
      in
      {
        imports = [
          inputs.microvm.nixosModules.host
          self.nixosModules.filesystem
        ];

        # Allow the microvm QEMU process to read the sops-nix age key
        # (file is 0640 root:keys; microvm user needs the supplementary group in the unit)
        systemd.services."microvm@anki-sync-server".serviceConfig.SupplementaryGroups = [ "keys" ];

        networking.firewall = {
          # Automatically open the firewall for all microVM port-forwards.
          allowedTCPPorts = builtins.foldl' (
            acc: elem: acc ++ (map (forward: forward.host.port) elem.config.microvm.forwardPorts)
          ) [ ] (builtins.attrValues vms);
        };

        microvm.vms = vms;
      };

    nixosModules.filesystem = {
      imports = [
        self.nixosModules.nvme-of
      ];

      # Ensure network-online.target is not reached until dhcpcd has an IPv4 lease.
      networking.dhcpcd.wait = "ipv4";

      fileSystems = {
        "/mnt/services/anki-sync-server" = {
          device = "/dev/disk/by-uuid/44b64997-1ddc-41a7-addd-dde89f0b85a1";
          fsType = "ext4";
          options = [ "nofail" ];
        };
      };

      nvme-of = {
        enable = true;

        address = config.flake.inventory.nas.ip;
        targets = [
          {
            name = "anki-sync-server";
            nqn = "nqn.2011-06.com.truenas:uuid:279a2cf9-2aa8-4eb1-a87b-098c88f1ae29:anki-sync-server";
          }
        ];
      };
    };
  };
}
