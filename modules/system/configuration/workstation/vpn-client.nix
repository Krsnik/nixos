{ inputs, self, ... }: {
  flake = {
    # Joins the tailnet on its own: given a pre-auth key (services.tailscale.authKeyFile, the decrypted file; where it
    # comes from is up to the machine), NixOS' tailscaled-autoconnect logs in whenever tailscale isn't running (first
    # boot, lost state, and also switched off: every boot switches it back on). Machines already in the tailnet don't
    # use the key, so rotating it (just new-tailnet-keys) disconnects nobody. The phone joins by hand.
    nixosModules.tailnet-client =
      { config, lib, ... }:
      let
        cfg = config.services.tailscale;
        headscale = if config.services.headscale.enable then config else self.lib.configOf "homebase";
      in
      {
        # In the topology's tailnet, linked to homebase, which runs headscale (its own tailscale0 is the hub).
        topology.self.interfaces.tailscale0.physicalConnections =
          lib.mkIf (!config.services.headscale.enable)
            [
              (config.lib.topology.mkConnection "homebase" "tailscale0")
            ];

        assertions = [
          {
            assertion = cfg.authKeyFile != null;
            message = "tailnet-client: set services.tailscale.authKeyFile to the file with this machine's pre-auth key.";
          }
        ];

        # Settings go into extraSetFlags: `tailscale set` applies them on every start, so the config wins over anything
        # changed by hand. Joining repeats them, as `tailscale up` refuses to run while settings it isn't given differ
        # from the defaults.
        services.tailscale = {
          enable = true;
          # The node's MagicDNS name (<hostname>.krsnik.internal), which e.g. Syncthing connects to.
          extraSetFlags = [ "--hostname=${config.networking.hostName}" ];
          extraUpFlags = [
            "--login-server=${headscale.services.headscale.settings.server_url}"
          ]
          ++ cfg.extraSetFlags;
        };

        # NixOS' tailscaled-set is a oneshot that exits inactive, so a deploy that changes extraSetFlags never reruns it.
        # Kept active, a changed unit is restarted on switch; partOf reruns it whenever tailscaled restarts, as before.
        systemd.services.tailscaled-set = {
          partOf = [ "tailscaled.service" ];
          serviceConfig.RemainAfterExit = true;
        };
      };

    nixosModules.vpn-client = { config, ... }: {
      imports = [
        inputs.sops-nix.nixosModules.sops
        self.nixosModules.tailnet-client
      ];

      # The pre-auth key the trusted machines share (just new-tailnet-keys).
      sops.secrets."tailnet/authKey".sopsFile = self.lib.rootPath "secrets/shared/tailnet.sops.yaml";

      services.tailscale = {
        enable = true;

        authKeyFile = config.sops.secrets."tailnet/authKey".path;

        # To enable routing features.
        useRoutingFeatures = "client";

        extraSetFlags = [
          # The LAN behind homebase.
          "--accept-routes"
          # Lets kristian run `tailscale up/down` without sudo (GNOME quick-settings toggle).
          "--operator=${config.users.users.kristian.name}"
        ];
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist" = {
        directories = [
          "/var/lib/tailscale"
        ];
      };
    };
  };
}
