{ self, ... }: {
  flake = {
    # Every machine's ssh host key from the inventory, at each address it's reached at: the first connection is checked like any later one, so nobody in between can pose as it (no trust on first use).
    # A machine whose key changes is refused until its inventory entry changes too.
    # `ssh <name>` reaches the machine itself, as its sshUser (admin by default). Not a service's domain: that is the reverse proxy (homebase).
    nixosModules.known-hosts =
      { lib, ... }:
      let
        machines = lib.filterAttrs (
          _: machine: machine.sshHostKey or null != null && machine ? ip
        ) self.inventory;
      in
      {
        programs.ssh.knownHosts = lib.mapAttrs (_: machine: {
          hostNames = [ machine.ip ] ++ lib.optional (machine ? tailnetIp) machine.tailnetIp;
          publicKey = machine.sshHostKey;
        }) machines;

        programs.ssh.extraConfig = lib.concatStrings (
          lib.mapAttrsToList (name: machine: ''
            Host ${name}
              HostName ${machine.ip}
              User ${machine.sshUser or "admin"}
          '') machines
        );
      };
  };
}
