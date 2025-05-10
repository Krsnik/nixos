{ config, ... }:
{
  programs.starship = {
    enable = true;

    enableBashIntegration = config.programs.bash.enable;
  };
}
