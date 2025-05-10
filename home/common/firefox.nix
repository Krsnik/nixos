{ pkgs, ... }:
{
  programs.firefox = {
    enable = true;

    profiles."kristian" = {
      isDefault = true;
      search.default = "DuckDuckGo";
      search.force = true;

      extensions = with pkgs.nur.repos.rycee.firefox-addons; [
        keepassxc-browser
        ublock-origin
        umatrix
        sponsorblock
        dearrow
        yomitan
        user-agent-string-switcher
      ];

      settings = {
        "extensions.pocket.enabled" = false;
        "services.sync.engine.addresses.available" = true;
      };
    };
  };
}
