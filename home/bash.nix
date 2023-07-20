{ enable }:
{
  inherit enable;
  shellAliases = {
    ll = "ls -lh";
    la = "ls -lah";
    ".." = "cd ..";
  };
}
