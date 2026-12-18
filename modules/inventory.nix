{
  flake = {
    # stateVersion: the NixOS release a machine's state (data dirs, database majors, ...) was created with;
    # set as `system.stateVersion` for hosts (nixosConfigurations.nix) and microvms (microvm-services.nix).
    # Never follow the running release: on 26.11 that moved PostgreSQL 17 -> 18 under attic, forgejo and keycloak.
    # homeStateVersion: the Home Manager release a workstation's home was created with; set as `home.stateVersion`
    # mac: the microvms' NIC (microvm-services.nix); the router's static DHCP lease maps it to ip.
    # syncthingId: the machine's Syncthing device ID (syncthing-mesh).
    # vpnGateway: the VPN gateway microvm whose tunnel carries the machine's internet traffic (vpn-gateway).
    # tailnetIp: the address headscale gave the machine, where only the tailnet reaches it (monitoring of the vps).
    # sshHostKey: the machine's public ssh host key, for those who pin it (backup-source).
    inventory = {
      # Fixed IDs: the microvms' roots are wiped on every restart, so these keep the owners of their persistent state stable.
      # The media apps that write to the NAS have the same UIDs there (docs/services/media.md).
      ids = {
        # TrueNAS' `apps` group, which already owns the existing media.
        media.gid = 568;
        qbittorrent.uid = 3001;
        radarr.uid = 3002;
        sonarr.uid = 3003;
        prowlarr.uid = 3004;
        cleanuparr.uid = 3005;
        # The backups keep owners as numbers (backup-source), so a restore onto a new machine needs the same IDs there.
        # NixOS fixes most service users' IDs itself (postgres, rspamd; the mailserver's virtualMail is 5000), not radicale's.
        # These are the IDs the vps allocated, so nothing on it changes owner.
        radicale = {
          uid = 992;
          gid = 991;
        };
      };
      # Shared data, mounted with shared-volumes like a docker volume: consumers name the volume, not the server.
      volumes = {
        # The media dataset: the hand-curated parts (Music, ...).
        media = {
          node = "nas";
          export = "/mnt/TITAN/Media";
        };
        # The part of it the media apps manage: the downloads and the library they import them into.
        # One folder of one dataset, so imports can hardlink, and the apps see nothing else of it.
        managed = {
          node = "nas";
          export = "/mnt/TITAN/Media/Managed";
        };
        # Backups, one dataset per source (backups/<host>), each exported on its own: a consumer mounts the subPath of its source.
        backups = {
          node = "nas";
          export = "/mnt/TITAN/backups";
        };
      };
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
      phone = {
        syncthingId = "OX4266A-MQMAWIC-YPI5XBP-CAQVRWM-ZLYNXZZ-GWLITUB-XMPZVLH-EHSOFQB";
      };
      phone-mother = {
        syncthingId = "37HUK4A-3EITEDK-2QL5ITV-5UFD2N5-VNG3PJX-XJGLAUZ-JFHP4N2-QZFEQAP";
      };
      nas = {
        ip = "10.0.0.101";
      };
      vps = {
        ip = "46.226.105.234";
        tailnetIp = "100.64.0.6";
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILSAPuaD/5CdogaUUqAggkazNT5dzPqDpyMpOBh9qG8n";
        stateVersion = "24.05";
      };
      pc = {
        syncthingId = "GTKFGDU-Y3XMBLL-XSLMJDN-HJI47F6-LSU5FU2-CRVE3GY-RBCQOWW-H2YYKQE";
        stateVersion = "24.11";
        homeStateVersion = "26.05";
      };
      x1 = {
        syncthingId = "FNRY3HZ-UZKLFX3-7ZX3LVL-ZAYCET6-MPSNBGZ-22HABOX-5PZYL3V-IFSHLAN";
        stateVersion = "23.11";
        homeStateVersion = "26.05";
      };
      c13 = {
        syncthingId = "ELQOE4F-MJ7C4FY-466A3TY-KZP5IJO-UL2EPYR-S72PETA-FEHA3M6-4ENK7A3";
        stateVersion = "24.05";
        homeStateVersion = "26.05";
      };
      t490 = {
        syncthingId = "TQ2PNWG-QPYGDQX-UCLMN3G-N2FZ7L2-XX4CMBZ-W5JSXOI-NYWRBVH-KZVIEAO";
        stateVersion = "25.05";
        homeStateVersion = "26.05";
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
      syncthing = {
        ip = "10.0.0.171";
        mac = "02:00:00:00:00:09";
        syncthingId = "YD4PPBU-NAMXK4K-TEOW3NY-BYIIAJC-HYDJO4U-7IJMV2O-4XAESPO-3XUWDQM";
        stateVersion = "26.11";
      };
      vpn-gateway = {
        ip = "10.0.0.172";
        mac = "02:00:00:00:00:0a";
        stateVersion = "26.11";
      };
      qbittorrent = {
        ip = "10.0.0.173";
        mac = "02:00:00:00:00:0b";
        stateVersion = "26.11";
        vpnGateway = "vpn-gateway";
      };
      flaresolverr = {
        ip = "10.0.0.174";
        mac = "02:00:00:00:00:0c";
        stateVersion = "26.11";
        vpnGateway = "vpn-gateway";
      };
      radarr = {
        ip = "10.0.0.175";
        mac = "02:00:00:00:00:0d";
        stateVersion = "26.11";
      };
      sonarr = {
        ip = "10.0.0.176";
        mac = "02:00:00:00:00:0e";
        stateVersion = "26.11";
      };
      prowlarr = {
        ip = "10.0.0.178";
        mac = "02:00:00:00:00:0f";
        stateVersion = "26.11";
        vpnGateway = "vpn-gateway";
      };
      cleanuparr = {
        ip = "10.0.0.179";
        mac = "02:00:00:00:00:10";
        stateVersion = "26.11";
      };
      mail-reports = {
        ip = "10.0.0.180";
        mac = "02:00:00:00:00:11";
        stateVersion = "26.11";
      };
      dawarich = {
        ip = "10.0.0.181";
        mac = "02:00:00:00:00:12";
        stateVersion = "26.11";
      };
      monitoring = {
        ip = "10.0.0.182";
        tailnetIp = "100.64.0.7";
        mac = "02:00:00:00:00:13";
        stateVersion = "26.11";
      };
      backup = {
        ip = "10.0.0.183";
        mac = "02:00:00:00:00:14";
        # Its ssh host key signs it in on the machines it pulls from (backup-source); set from `just new-microvm-host-key backup`.
        sshHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN7hD63FCLawgsQBPYu7njgHWfFaYeIlWkh/xOLM7Mmh";
        stateVersion = "26.11";
      };
    };
  };
}
