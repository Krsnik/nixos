{ self, ... }:
let
  inherit (self.lib) getModulesInDir;
in
{
  imports =
    (getModulesInDir {
      dir = ./.;
      excludeFilePaths = [ ./syncthing.nix ];
    })
    ++ [ ../common ];

  users.users."gabriele" = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$8HeSazoMQCyK420y6CxJF.$MYWyCQzQFh..F9kLlGYNlwvXf3MACUohdL6hSZhjhc1";
  };
}
