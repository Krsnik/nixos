{...}: {
  config = {
    users.users.gabriele = {
      isNormalUser = true;
    };

    services.xserver.desktopManager.xfce.enable = true;
    services.xserver.layout = "de";

    services.xserver.displayManager = {
      defaultSession = "xfce";
      autoLogin = {
        enable = true;
        user = "gabriele";
      };
    };
  };
}
