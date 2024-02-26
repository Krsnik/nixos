{...}: {
  imports = [
    ./dyn-gandi.nix
    ./outage-detector.nix
    ./desktop.nix
  ];

  users.users.gabriele = {
    isNormalUser = true;
    hashedPassword = "$y$j9T$8HeSazoMQCyK420y6CxJF.$MYWyCQzQFh..F9kLlGYNlwvXf3MACUohdL6hSZhjhc1";
  };
}
