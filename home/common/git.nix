{ ... }:
{
  programs.git =
    let
      userName = "Kristian Krsnik";
      userEmail = "git@krsnik.at";
    in
    {
      enable = true;

      inherit userName userEmail;

      lfs.enable = true;

      signing = {
        key = userEmail;
        signByDefault = true;
      };

      extraConfig = {
        init.defaultBranch = "main";
      };
    };
}
