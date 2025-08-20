{ makeDesktopItem }:
{
  name,
  command,
}:
{
  source = "${
    makeDesktopItem {
      name = "${name}-autostart";
      desktopName = "${name}-autostart";
      exec = command;
      noDisplay = true;
    }
  }/share/applications/${name}-autostart.desktop";
}
