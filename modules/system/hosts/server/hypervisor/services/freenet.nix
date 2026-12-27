{ inputs, self, ... }: {
  flake = {
    # https://freenet.org/nix/
    # One node for every device, with a port forwarded to it: the workstations' own ones fail behind other networks' NAT.
    # The input only seeds the binary: the node then updates itself in /var/lib/freenet/bin,
    # so the running version differs from the locked one.
    nixosModules.freenet = self.lib.sandbox "freenet" (
      { guest, ... }: {
        topology.name = "Freenet";

        vm = {
          vcpu = 2;
          # Below ~2.8 GiB the node skips checking contracts in an isolated process (--compile-isolation).
          memorySize = 3072;
        };

        # The dashboard, the apps and the API they use. It has no login: whoever reaches it controls the node, its identities and keys.
        # So private, and never public without --hosted-mode.
        expose.freenet = {
          port = 7509;
          websockets = true;
          # The apps keep a websocket open; nginx's default read timeout cuts it after 60s without traffic.
          vhost.locations."/".extraConfig = "proxy_read_timeout 1h;";
        };

        # UDP. Peers find it by address, so it needs no name of its own.
        forwarded.peer = {
          name = "@";
          port = 31337;
        };

        persist.hostNqn = "nqn.2014-08.org.nvmexpress:uuid:1bc81124-a330-427c-aa84-ae7783a06b5c";
        persist.volume = {
          uuid = "dd65564f-0c5b-4002-824e-ad9dd478bf3e";
          mountPoint = guest.users.users.freenet.home;
          services = [ "freenet-node" ];
        };

        nixos =
          {
            lib,
            pkgs,
            sandbox,
            ...
          }:
          let
            dashboard = sandbox.expose.freenet;
            inherit (sandbox.forwarded) peer;

            inherit (inputs.freenet.packages.${pkgs.stdenv.hostPlatform.system}) freenet freenet-node;

            # Upstream provides the system's libraries, or opts out of them itself.
            fixedUpstream =
              freenet.dontCargoUseSystemLibs or false
              || lib.any (input: lib.hasPrefix "pkg-config" (lib.getName input)) freenet.nativeBuildInputs;
          in
          {
            imports = [ inputs.freenet.nixosModules.default ];

            services.freenet-node = {
              enable = true;

              # nixpkgs 26.11 makes Rust builds link the system's libraries, which upstream's package doesn't provide;
              # build the bundled ones instead, like upstream does.
              package = freenet-node.override {
                freenet = freenet.overrideAttrs { dontCargoUseSystemLibs = true; };
              };

              extraArgs = [
                "--network-port"
                (toString peer.port)
                # Only on loopback, see freenet-api-proxy below.
                "--ws-api-address"
                "127.0.0.1"
                "--ws-api-port"
                (toString dashboard.port)
                "--allowed-host"
                dashboard.fqdn
                # 10 GiB of hosted contracts instead of 5. The node uses at most half of the volume's available space,
                # so the volume needs more than twice this.
                "--max-hosting-disk"
                (toString (10 * 1024 * 1024 * 1024))
                # Compiled contracts kept in memory. The default of 64 MiB is too small for what the node hosts,
                # so it kept recompiling them, 1-2 s each.
                "--module-cache-budget-bytes"
                (toString (256 * 1024 * 1024))
              ];
            };

            # The node tells a delegate which app is calling only if the connection comes from loopback.
            # Without that, apps can't store anything.
            # So homebase's connections are passed on from here. Whoever gets through its reverse proxy thereby counts as local to the node.
            systemd.sockets.freenet-api-proxy = {
              wantedBy = [ "sockets.target" ];
              # Not 0.0.0.0, which would clash with the node's own socket on the same port.
              listenStreams = [ "${sandbox.address}:${toString dashboard.port}" ];
              # The address comes from networkd, possibly after the socket.
              socketConfig.FreeBind = true;
            };
            systemd.services.freenet-api-proxy = {
              description = "Pass the reverse proxy's connections to the Freenet node over loopback";
              requires = [ "freenet-api-proxy.socket" ];
              after = [ "freenet-api-proxy.socket" ];
              serviceConfig = {
                ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd 127.0.0.1:${toString dashboard.port}";
                DynamicUser = true;
              };
            };

            warnings = lib.optional fixedUpstream "freenet: upstream's package seems to support nixpkgs' system libraries now, try removing the package override in services/freenet.nix.";

            networking.firewall.allowedUDPPorts = [ peer.port ];
          };
      }
    );
  };
}
