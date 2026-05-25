{ ... }:
{
  sops = {
    defaultSopsFile = ../../secrets/server.sops.yaml;

    age = {
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      keyFile = "/var/lib/sops-nix/key.txt";
      generateKey = true;
    };

    # Permission modes are in octal representation (same as chmod),
    # the digits represent: user|group|others
    # 7 - full (rwx)
    # 6 - read and write (rw-)
    # 5 - read and execute (r-x)
    # 4 - read only (r--)
    # 3 - write and execute (-wx)
    # 2 - write only (-w-)
    # 1 - execute only (--x)
    # 0 - none (---)
    secrets = {
      "services/anki-sync-server/kristian" = {
        mode = "0440";
        group = "keys";
      };
    };
  };
}
