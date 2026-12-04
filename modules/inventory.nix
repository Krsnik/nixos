{
  flake = {
    # stateVersion: the NixOS release a machine's state (data dirs, database majors, ...) was created with;
    # set as `system.stateVersion` for hosts (nixosConfigurations.nix) and microvms (microvm-services.nix).
    # Never follow the running release: on 26.11 that moved PostgreSQL 17 -> 18 under attic, forgejo and keycloak.
    inventory = {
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
        stateVersion = "26.05";
      };
      passbolt = {
        ip = "10.0.0.164";
        stateVersion = "26.05";
      };
      logseq = {
        ip = "10.0.0.165";
        stateVersion = "26.05";
      };
      keycloak = {
        ip = "10.0.0.166";
        stateVersion = "26.05";
      };
      forgejo = {
        ip = "10.0.0.167";
        stateVersion = "26.05";
      };
      woodpecker-server = {
        ip = "10.0.0.168";
        stateVersion = "26.05";
      };
      woodpecker-agents = {
        ip = "10.0.0.169";
        stateVersion = "26.05";
      };
      attic = {
        ip = "10.0.0.170";
        stateVersion = "26.05";
      };
    };
  };
}
