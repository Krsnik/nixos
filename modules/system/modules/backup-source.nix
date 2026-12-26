{ self, ... }: {
  flake = {
    # State a machine hands to the backup VM, declared where it is known: each service's module names its own paths, like it names its monitoring.
    # The backup VM pulls them (hypervisor/services/backup.nix), so this machine holds no credential for anything at home, and even a compromised one can't reach the backups.
    #
    # The VM signs in as `backup-pull` with its ssh host key: over the tailnet if this machine has a pinned address there (the vps), else over the LAN (homebase, whose backup so doesn't depend on its own headscale). The key may run nothing but rrsync,
    # read-only, below a directory holding read-only bind mounts of the declared paths:
    # the rest of the machine (its own host key, the sops identity, included) stays out of reach, although reading the mail takes more than an ordinary user may.
    nixosModules.backup-source =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.backup-source;
        inventory = self.inventory.${config.networking.hostName} or { };

        root = "/run/backup-source";
        # rrsync takes the client's rsync command from SSH_ORIGINAL_COMMAND and refuses anything but reading below root.
        # It runs as backup-pull and checks the request; only the rsync it then starts may read everything (the wrapper below).
        rrsync = pkgs.rrsync.overrideAttrs {
          postPatch = ''
            substituteInPlace support/rrsync --replace-fail /usr/bin/rsync ${config.security.wrapperDir}/backup-source-rsync
          '';
        };
        serve = "${lib.getExe rrsync} -ro ${root}";
        from =
          if inventory ? tailnetIp then
            (self.lib.configOf "homebase").services.headscale.settings.prefixes.v4
          else
            self.inventory.backup.ip;
      in
      {
        key = "backup-source";

        options.backup-source = {
          paths = lib.mkOption {
            type = with lib.types; attrsOf str;
            default = { };
            example.vmail = "/var/vmail";
            description = "State the backup VM pulls from this machine, by name; it sees each read-only as <name>/, and nothing else.";
          };
        };

        config = lib.mkIf (cfg.paths != { }) {
          assertions = [
            {
              # Where the backup VM reaches this machine, and the host key it pins.
              assertion = (inventory ? tailnetIp || inventory ? ip) && inventory ? sshHostKey;
              message = "backup-source: ${config.networking.hostName} needs inventory.${config.networking.hostName}.sshHostKey and an address (tailnetIp or ip).";
            }
            {
              assertion = self.inventory.backup.sshHostKey != null;
              message = "backup-source: inventory.backup.sshHostKey is unset; run `just new-microvm-host-key backup` and set it to the printed public key.";
            }
          ];

          users.users.backup-pull = {
            isSystemUser = true;
            group = "backup-pull";
            # sshd runs the forced command through the user's shell.
            shell = pkgs.bashInteractive;
            # Only once it's set, so the assertion above reports a missing key.
            openssh.authorizedKeys.keys = lib.optional (
              self.inventory.backup.sshHostKey != null
            ) ''restrict,from="${from}",command="${serve}" ${self.inventory.backup.sshHostKey}'';
          };
          users.groups.backup-pull = { };

          # Reading every mailbox takes more than backup-pull may, but not root (sudo is wheel-only anyway):
          # CAP_DAC_READ_SEARCH reads any file and writes none, so the kernel keeps it read-only too. Only backup-pull may run it.
          security.wrappers.backup-source-rsync = {
            source = lib.getExe pkgs.rsync;
            owner = "root";
            group = "backup-pull";
            permissions = "u+rx,g+x";
            capabilities = "cap_dac_read_search+ep";
          };

          fileSystems = lib.mapAttrs' (
            name: path:
            lib.nameValuePair "${root}/${name}" {
              device = path;
              fsType = "none";
              options = [
                "bind"
                "ro"
              ];
            }
          ) cfg.paths;
        };
      };
  };
}
