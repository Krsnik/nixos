{ inputs }:
{
  nodes =
    let
      nodeConfiguration =
        {
          hostname,
          system,
          nixosConfiguration,
          # This is the user that the profile will be deployed to (will use sudo if not the same as above).
          user ? "root",
          # This is the user that deploy-rs will use when connecting.
          sshUser ? "kristian",
          # Which sudo command to use. Must accept at least two arguments:
          # the user name to execute commands as and the rest is the command to execute
          sudo ? "sudo -u",
          # This is an optional list of arguments that will be passed to SSH.
          sshOpts ? [ ],
          # Fast connection to the node. If this is true, copy the whole closure instead of letting the node substitute.
          fastConnection ? false,
          # If the previous profile should be re-activated if activation fails.
          autoRollback ? true,
          # See the earlier section about Magic Rollback for more information.
          magicRollback ? true,
          # The path which deploy-rs will use for temporary files, this is currently only used by `magicRollback` to create an inotify watcher in for confirmations
          # (if `magicRollback` is in use, this _must_ be writable by `user`)
          tempPath ? "/tmp",
          # Build the derivation on the target system.
          # Will also fetch all external dependencies from the target system's substituters.
          remoteBuild ? false,
          # Timeout for profile activation.
          activationTimeout ? 300,
          # Timeout for profile activation confirmation.
          confirmTimeout ? 300,
        }:
        {
          inherit hostname;
          profiles.system = {
            inherit
              user
              sshUser
              sudo
              sshOpts
              fastConnection
              autoRollback
              magicRollback
              tempPath
              remoteBuild
              activationTimeout
              confirmTimeout
              ;
            path = inputs.deploy-rs.lib.${system}.activate.nixos nixosConfiguration;
          };
        };
    in
    {
      mailserver = nodeConfiguration {
        hostname = "46.226.105.234";
        system = "x86_64-linux";
        nixosConfiguration = inputs.self.nixosConfigurations.mailserver;
      };

      testdata = nodeConfiguration {
        hostname = "46.226.104.114";
        system = "x86_64-linux";
        nixosConfiguration = inputs.self.nixosConfigurations.testdata;
      };

      homebase = nodeConfiguration {
        hostname = "10.0.0.100";
        system = "aarch64-linux";
        nixosConfiguration = inputs.self.nixosConfigurations.homebase-full;
      };

      offsite = nodeConfiguration {
        hostname = "10.0.0.181";
        system = "aarch64-linux";
        nixosConfiguration = inputs.self.nixosConfigurations.offsite-full;
      };
    };
}
