{ ... }:
let
  inherit (import ../../../lib) getModulesinDir;
in
{
  imports = getModulesinDir {
    dir = ./.;
    excludeFilePaths = [ ./syncthing.nix ];
  };

  users.users.gabriele = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$8HeSazoMQCyK420y6CxJF.$MYWyCQzQFh..F9kLlGYNlwvXf3MACUohdL6hSZhjhc1";
  };
}
