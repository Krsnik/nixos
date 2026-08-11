{ inputs, config, ... }:
{
  flake = {
    nixosModules.secrets = {
      imports = [
        inputs.sops-nix.nixosModules.sops
        config.flake.nixosModules.ssh-server
      ];

      sops = {
        useSystemdActivation = true;
        # NOTE (see: https://github.com/Mic92/sops-nix#setting-a-users-password)
        # If you are using Impermanence, the key used for secret decryption must be in a persisted directory, loaded early enough during boot.
        age.sshKeyPaths = [ "/persist/etc/ssh/ssh_host_ed25519_key" ];
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".config/sops"
        ];
      };
    };
  };
}
