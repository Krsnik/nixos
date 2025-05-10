{ ... }:
{
  programs.thunderbird = {
    enable = true;

    profiles."kristian" = {
      isDefault = true;
      withExternalGnupg = true;
    };
  };
}
