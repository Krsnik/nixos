{...}: {
  config = {
    # https://nixos.wiki/wiki/Syncthing
    services.syncthing = {
      enable = true;
      user = "kristian";
      dataDir = "/home/kristian";
      overrideDevices = true; # overrides any devices added or deleted through the WebUI
      overrideFolders = true; # overrides any folders added or deleted through the WebUI
      folders = {
        Sync = {
          enable = true;
          id = "l3rel-ouprr";
          ignorePerms = false;
          path = "/home/kristian/Sync";
          devices = ["Server" "Phone" "Laptop"];
        };
      };
      devices = {
        Server = {
          id = "JDHNKTX-VMKTMRB-YHN5Y2G-FXHRY5R-GTVGTJK-A2Q3OQB-I4A3KHG-V3UG4A4";
          introducer = true;
          autoAcceptFolders = true;
        };
        Phone = {id = "6YE5XCM-MDEEQKZ-5XIBZX5-ZKLLDH2-B4MCVWG-2ICPJXV-HD5TGD7-SFGKTQN";};
        Laptop = {id = "5F3Q572-TMXEXU6-NO3VUXJ-AJ6466I-ZFSQHKJ-UBB6GLF-T5CDHY7-U7R2VQT";};
      };
    };
  };
}
