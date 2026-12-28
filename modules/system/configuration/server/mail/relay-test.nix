{ self, ... }: {
  # The relay loses no mail (nixosModules.mail-relay), in VMs: `nix build path:.#checks.x86_64-linux.mail-relay`.
  perSystem =
    {
      lib,
      pkgs,
      system,
      ...
    }:
    {
      checks = lib.optionalAttrs (system == "x86_64-linux") {
        mail-relay = pkgs.testers.runNixOSTest {
          name = "mail-relay";

          nodes = {
            # A mailserver that takes everything, or refuses it when /var/refuse says so.
            home = {
              networking.firewall.allowedTCPPorts = [ 25 ];
              environment.systemPackages = [ pkgs.swaks ];
              systemd.tmpfiles.settings.test."/var/refuse".f.argument = "krsnik.at REJECT";
              services.postfix = {
                enable = true;
                settings.main = {
                  myhostname = "mail.krsnik.at";
                  mydestination = [
                    "krsnik.at"
                    "$myhostname"
                  ];
                  local_recipient_maps = "";
                  luser_relay = "root";
                  smtpd_recipient_restrictions = [
                    "check_recipient_access texthash:/var/refuse"
                    "reject_unauth_destination"
                  ];
                };
              };
            };

            relay = { config, nodes, ... }: {
              imports = [
                self.nixosModules.mail-relay
                self.nixosModules.topology
              ];
              networking.hostName = "vps";
              mail-relay.homeAddress = nodes.home.networking.primaryIPAddress;
              mailserver-dane = {
                inherit (self.nixosConfigurations.vps.config.mailserver-dane) tlsKey csrDir;
              };
              services.postfix.settings.main.inet_protocols = "ipv4";

              # No Let's Encrypt, sops or persistent disk in here.
              sops.secrets = lib.mkForce { };
              security.acme.certs = lib.mkForce { };
              services.nginx.enable = lib.mkForce false;
              preservation.enable = lib.mkForce false;
              boot.initrd.systemd.services.impermanence-btrfs-rolling-root.enable = false;
              services.postfix.settings.main.smtpd_tls_chain_files = lib.mkForce [ ];
              services.postfix.settings.main.smtpd_tls_security_level = lib.mkForce "none";
            };

            outside.environment.systemPackages = [ pkgs.swaks ];
          };

          testScript = { nodes, ... }: ''
            start_all()
            home.wait_for_unit("postfix.service")
            relay.wait_for_unit("postfix.service")
            relay.wait_for_open_port(25)
            outside.wait_for_unit("multi-user.target")

            def swaks(node, to, port=25, expect=True):
                command = f"swaks --server ${nodes.relay.networking.primaryIPAddress} --port {port} --helo test.example --from a@test.example --to {to} --timeout 10 2>&1"
                return node.succeed(command) if expect else node.fail(command)

            def queued(text):
                return text in relay.succeed("postqueue -p")

            with subtest("Port 25 relays only to home, and only home may send out"):
                assert "Relay access denied" in swaks(outside, "someone@elsewhere.example", expect=False)
                assert "Relay access denied" in swaks(home, "someone@elsewhere.example", expect=False)
                assert "Error connecting" in swaks(outside, "someone@elsewhere.example", port=2525, expect=False)
                swaks(home, "someone@elsewhere.example", port=2525)
                assert queued("someone@elsewhere.example")

            with subtest("Home down: the mail waits"):
                home.succeed("systemctl stop postfix")
                swaks(outside, "kristian@krsnik.at")
                relay.wait_until_succeeds("postqueue -p | grep -i 'refused'")
                assert queued("kristian@krsnik.at")

            with subtest("Home refuses it: the mail still waits"):
                home.succeed("systemctl start postfix")
                relay.wait_until_succeeds("postqueue -p | grep -i 'access denied'")
                assert queued("kristian@krsnik.at")

            with subtest("Home takes it: delivered, the queue is empty of it"):
                home.succeed(": > /var/refuse; systemctl restart postfix")
                relay.succeed("postqueue -f")
                home.wait_until_succeeds("grep -rq 'a@test.example' /var/spool/mail")
                assert not queued("kristian@krsnik.at")

            # Nobody flushes by hand from here on (mail-home-flush); the retries alone would take 5 minutes.
            def tries(address):
                return int(relay.succeed(f"journalctl -u postfix -o cat | grep -c 'to=<{address}>.*status='"))

            # The first attempt ends with a DNS timeout.
            relay.wait_until_succeeds("journalctl -u postfix -o cat | grep 'to=<someone@elsewhere.example>.*status=deferred'", timeout=60)
            elsewhere = tries("someone@elsewhere.example")

            with subtest("The mailserver was down: delivered as soon as it is back"):
                home.succeed("systemctl stop postfix")
                swaks(outside, "restart@krsnik.at")
                relay.wait_until_succeeds("postqueue -j | grep restart@ | grep -i refused", timeout=30)
                home.succeed("systemctl start postfix")
                relay.wait_until_succeeds("journalctl -u postfix -o cat | grep 'to=<restart@krsnik.at>.*status=sent'", timeout=60)

            with subtest("Home was offline: delivered as soon as it is back"):
                home.block()
                swaks(outside, "offline@krsnik.at")
                relay.wait_until_succeeds("postqueue -j | grep offline@ | grep -iE 'timed out|unreachable|no route'", timeout=90)
                home.unblock()
                relay.wait_until_succeeds("journalctl -u postfix -o cat | grep 'to=<offline@krsnik.at>.*status=sent'", timeout=90)

            with subtest("Mail to others isn't retried along with it"):
                assert tries("someone@elsewhere.example") == elsewhere
          '';
        };
      };
    };
}
