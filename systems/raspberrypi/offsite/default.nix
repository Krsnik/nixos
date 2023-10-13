{...}: {
  imports = [
    ./dyn-gandi.nix
    ./outage-detector.nix
    ./desktop.nix
  ];

  users.users.gabriele = {
    isNormalUser = true;
    password = "1234";
  };
}
