{ inputs, self, ... }: {
  flake = {
    # https://nixos.wiki/wiki/Syncthing
    # Each workstation registers itself and its folders; syncthing-mesh shares each folder with every other device that registered it (the other workstations, the always-on server).
    nixosModules.syncthing =
      { config, lib, ... }:
      let
        inherit (config.networking) hostName;
        inherit (config.syncthing-mesh) user;
        inherit (config.users.users.${user}) home;
      in
      {
        imports = [ self.nixosModules.syncthing-mesh ];

        # The device identity, from this host's own secrets file (just new-syncthing-key <host>): decrypted with the host
        # key at boot, readable by the user whose home-manager service copies it in at start.
        sops.secrets = lib.genAttrs [ "syncthing/cert" "syncthing/key" ] (_: {
          sopsFile = self.lib.rootPath "secrets/hosts/${hostName}.sops.yaml";
          owner = user;
        });

        home-manager.users.${user}.services.syncthing = {
          cert = config.sops.secrets."syncthing/cert".path;
          key = config.sops.secrets."syncthing/key".path;
        };

        syncthing-mesh = {
          enable = true;
          # The user's own service, confined to their rights; syncs while they are logged in (also with the screen locked).
          user = "kristian";

          # Versioning (kept on the server only, keepVersions) catches only changes made on another device, never local ones.
          folders = {
            # Documents, edited now and then: staggered keeps dense versions of recent edits and thins them out to one a week, for a year.
            "Sync" = {
              id = "l3rel-ouprr";
              versioning = {
                type = "staggered";
                params.maxAge = toString (365 * 24 * 60 * 60); # 1 year
              };
            };
            # Claude Code's memory and session transcripts; a project's slug is its absolute path, so a project only lines up between machines if it is checked out at the same path.
            # Transcripts are append-only and change on every message, so any versioning keeping several copies multiplies their size;
            # the trash can keeps only the last replaced or deleted copy, for two weeks.
            "Claude" = {
              id = "djpsi-l0e2i";
              versioning = {
                type = "trashcan";
                params.cleanoutDays = "14";
              };
            };
          };

          devices.${hostName} = {
            id = self.inventory.${hostName}.syncthingId;
            # Local discovery finds it on the LAN; on the tailnet (laptops) its MagicDNS name, at home or away (needs its Headscale node named after the host). The server is the fallback when neither reaches.
            addresses =
              let
                tailnet = self.nixosConfigurations.homebase.config.services.headscale.settings.dns.base_domain;
              in
              lib.optionals config.services.tailscale.enable [
                "tcp://${hostName}.${tailnet}:22000"
                "quic://${hostName}.${tailnet}:22000"
              ]
              ++ [ "dynamic" ];
            folders = {
              "Sync".links = [ "${home}/Sync" ];
              # Only where the user runs Claude Code.
              "Claude" = lib.mkIf (config.home-manager.users.${user}.programs.claude-code.enable or false) {
                links = [ "${home}/.claude/projects" ];
              };
            };
          };
        };
      };

    # Persists Syncthing's config and database and this machine's copy of its folders.
    nixosModules.impermanence =
      { config, lib, ... }:
      let
        inherit (config.syncthing-mesh) user dataDir stateDir;
        inherit (config.users.users.${user}) home;
      in
      {
        imports = [
          inputs.preservation.nixosModules.default
        ];

        preservation.preserveAt."/persist".users.${user} = {
          # The folders, and the database so a reboot doesn't rescan them; config.xml is regenerated on every start.
          directories = map (lib.removePrefix "${home}/") [
            stateDir
            dataDir
          ];
        };
      };
  };
}
