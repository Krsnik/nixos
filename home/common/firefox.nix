{pkgs, ...}: {
  programs.librewolf = {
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
      ];

      settings = {
        "extensions.pocket.enabled" = false;
        "services.sync.engine.addresses.available" = true;
      };
    };
  };
}
