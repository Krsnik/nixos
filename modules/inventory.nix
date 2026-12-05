{
  flake = {
    # stateVersion: the NixOS release a machine's state (data dirs, database majors, ...) was created with;
    # set as `system.stateVersion` for hosts (nixosConfigurations.nix) and microvms (microvm-services.nix).
    # Never follow the running release: on 26.11 that moved PostgreSQL 17 -> 18 under attic, forgejo and keycloak.
    # mac: the microvms' NIC (microvm-services.nix); the router's static DHCP lease maps it to ip.
    inventory = {
      authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOOJdNsrWZBhwsDBNUwUlMy+po/TzaKYIGHdYagRajK2"
      ];
      privateSubnets = [
        "10.0.0.0/8"
        "100.64.0.0/10"
      ];
      gateway = {
        ip = "10.0.0.1";
      };
      nas = {
        ip = "10.0.0.101";
      };
      vps = {
        ip = "46.226.105.234";
        stateVersion = "24.05";
      };
      pc = {
        stateVersion = "24.11";
      };
      x1 = {
        stateVersion = "23.11";
      };
      c13 = {
        stateVersion = "24.05";
      };
      t490 = {
        stateVersion = "25.05";
      };
      homebase = {
        ip = "10.0.0.100";
        # Behind the home connection, so its public IPv4 is the dynamic one (dns: dynamic A values).
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor = {
        ip = "10.0.0.113";
        site = "home";
        stateVersion = "26.05";
      };
      hypervisor-gpu = {
        ip = "10.0.0.177";
        site = "home";
        stateVersion = "26.05";
      };

      anki-sync-server = {
        ip = "10.0.0.163";
        mac = "02:00:00:00:00:01";
        stateVersion = "26.05";
      };
      passbolt = {
        ip = "10.0.0.164";
        mac = "02:00:00:00:00:02";
        stateVersion = "26.05";
      };
      logseq = {
        ip = "10.0.0.165";
        mac = "02:00:00:00:00:03";
        stateVersion = "26.05";
      };
      keycloak = {
        ip = "10.0.0.166";
        mac = "02:00:00:00:00:04";
        stateVersion = "26.05";
      };
      forgejo = {
        ip = "10.0.0.167";
        mac = "02:00:00:00:00:05";
        stateVersion = "26.05";
      };
      woodpecker-server = {
        ip = "10.0.0.168";
        mac = "02:00:00:00:00:06";
        stateVersion = "26.05";
      };
      woodpecker-agents = {
        ip = "10.0.0.169";
        mac = "02:00:00:00:00:07";
        stateVersion = "26.05";
      };
      attic = {
        ip = "10.0.0.170";
        mac = "02:00:00:00:00:08";
        stateVersion = "26.05";
      };
    };
  };
}
