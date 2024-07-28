{inputs}: {
  nodes = {
    mailserver = {
      hostname = "46.226.105.234";

      profiles.system = {
        # This is the user that the profile will be deployed to (will use sudo if not the same as above).
        # If `sshUser` is specified, this will be the default (though it will _not_ default to your own username)
        user = "root";
        # This is the user that deploy-rs will use when connecting.
        sshUser = "kristian";
        # If the previous profile should be re-activated if activation fails.
        autoRollback = true;
        # There is a built-in feature to prevent you making changes that might render your machine unconnectable or unusuable,
        # which works by connecting to the machine after profile activation to confirm the machine is still available,
        # and instructing the target node to automatically roll back if it is not confirmed.
        magicRollback = true;
        # Fast connection to the node. If this is true, copy the whole closure instead of letting the node substitute.
        fastConnection = true;
        # Build the derivation on the target system.
        # Will also fetch all external dependencies from the target system's substituters.
        remoteBuild = false;
        # Timeout for profile activation.
        # This defaults to 240 seconds.
        activationTimeout = 300;
        # Timeout for profile activation confirmation.
        # This defaults to 30 seconds.
        confirmTimeout = 300;

        path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos inputs.self.nixosConfigurations.mailserver;
      };
    };

    homebase = {
      hostname = "10.0.0.100";
      profiles.system = {
        # This is the user that the profile will be deployed to (will use sudo if not the same as above).
        # If `sshUser` is specified, this will be the default (though it will _not_ default to your own username)
        user = "root";

        # This is the user that deploy-rs will use when connecting.
        sshUser = "kristian";

        # If the previous profile should be re-activated if activation fails.
        autoRollback = true;

        # There is a built-in feature to prevent you making changes that might render your machine unconnectable or unusuable,
        # which works by connecting to the machine after profile activation to confirm the machine is still available,
        # and instructing the target node to automatically roll back if it is not confirmed.
        magicRollback = true;

        # Fast connection to the node. If this is true, copy the whole closure instead of letting the node substitute.
        fastConnection = true;

        # Build the derivation on the target system.
        # Will also fetch all external dependencies from the target system's substituters.
        remoteBuild = false;

        # Timeout for profile activation.
        # This defaults to 240 seconds.
        activationTimeout = 300;

        # Timeout for profile activation confirmation.
        # This defaults to 30 seconds.
        confirmTimeout = 300;

        path = inputs.deploy-rs.lib.aarch64-linux.activate.nixos inputs.self.nixosConfigurations.homebase-full;
      };
    };

    testdata = {
      hostname = "46.226.104.114";

      profiles.system = {
        # This is the user that the profile will be deployed to (will use sudo if not the same as above).
        # If `sshUser` is specified, this will be the default (though it will _not_ default to your own username)
        user = "root";
        # This is the user that deploy-rs will use when connecting.
        sshUser = "kristian";
        # If the previous profile should be re-activated if activation fails.
        autoRollback = true;
        # There is a built-in feature to prevent you making changes that might render your machine unconnectable or unusuable,
        # which works by connecting to the machine after profile activation to confirm the machine is still available,
        # and instructing the target node to automatically roll back if it is not confirmed.
        magicRollback = true;
        # Fast connection to the node. If this is true, copy the whole closure instead of letting the node substitute.
        fastConnection = true;
        # Build the derivation on the target system.
        # Will also fetch all external dependencies from the target system's substituters.
        remoteBuild = false;
        # Timeout for profile activation.
        # This defaults to 240 seconds.
        activationTimeout = 300;
        # Timeout for profile activation confirmation.
        # This defaults to 30 seconds.
        confirmTimeout = 300;

        path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos inputs.self.nixosConfigurations.testdata;
      };
    };

    offsite = {
      hostname = "10.0.0.181";
      profiles.system = {
        user = "root";
        sshUser = "kristian";

        autoRollback = true;
        magicRollback = true;

        fastConnection = false;
        remoteBuild = false;

        activationTimeout = 300;
        confirmTimeout = 300;

        path = inputs.deploy-rs.lib.aarch64-linux.activate.nixos inputs.self.nixosConfigurations.offsite-full;
      };
    };
  };
}
