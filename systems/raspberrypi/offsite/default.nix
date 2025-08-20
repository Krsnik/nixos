{ ... }:
let
  inherit (import ../../../lib) getModulesInDir;
in
{
  imports = [
    ../common
  ]
  ++ getModulesInDir {
    dir = ./.;
    excludeFilePaths = [ ./syncthing.nix ];
  };

  users.users."gabriele" = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$8HeSazoMQCyK420y6CxJF.$MYWyCQzQFh..F9kLlGYNlwvXf3MACUohdL6hSZhjhc1";
  };
}
