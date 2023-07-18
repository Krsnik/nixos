{ enable }:
{
  inherit enable;
  userName = "Kristian Krsnik";
  userEmail = "git@krsnik.at";
  extraConfig = {
    init.defaultBranch = "main";
  };
}
