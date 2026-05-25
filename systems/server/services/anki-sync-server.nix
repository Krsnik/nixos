{
  passwordFiles ? { },
}:
{ config, lib, ... }:
{
  # Secrets #
  sops.secrets = {
    "services/anki-sync-server/kristian" = {
      mode = "0440";
      owner = "anki-sync";
      group = "keys";
    };
  };

  users = {
    users.anki-sync = {
      isSystemUser = true;
      description = "Anki Sync Server user";
      createHome = false;
      group = "anki-sync";
      extraGroups = [ "keys" ];
    };

    groups.anki-sync = { };
  };

  # ensure /var/lib/anki-sync-server exists and is owned by the user
  system.activationScripts.anki-sync-dir.text = ''
    mkdir -p /var/lib/anki-sync-server
    chown -R anki-sync:anki-sync /var/lib/anki-sync-server
  '';

  # Ask systemd to load the injected credential into the expected path
  # Ensure the initrd activation stage can load the injected credential
  # so `sops-install-secrets` (run from initrd) can read the key.
  boot.initrd.systemd.services."initrd-nixos-activation".serviceConfig = {
    LoadCredential = [ "sops_key:/var/lib/sops-nix/key.txt" ];
  };

  # Also set the runtime unit in case activation runs again later.
  systemd.services."sops-install-secrets".serviceConfig = {
    LoadCredential = [ "sops_key:/var/lib/sops-nix/key.txt" ];
  };

  # override the unit to run as that user and point base directory to the external path
  systemd.services."anki-sync-server".serviceConfig = {
    DynamicUser = lib.mkForce false;
    User = "anki-sync";
  };

  services.anki-sync-server = {
    enable = true;

    openFirewall = true;

    baseDirectory = "/var/lib/anki-sync-server";

    users = [
      rec {
        username = "kristian";
        passwordFile = config.sops.secrets."services/anki-sync-server/${username}".path;
      }
    ];
  };
}
