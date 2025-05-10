{ ... }:
{
  # https://nixos.wiki/wiki/Syncthing
  config.services.syncthing = {
    enable = true;
    user = "gabriele";
    dataDir = "/home/gabriele";

    overrideDevices = true; # overrides any devices added or deleted through the WebUI
    overrideFolders = true; # overrides any folders added or deleted through the WebUI

    folders = {
      Fotos = {
        enable = true;
        id = "ezcdg-hfxys";
        ignorePerms = false;
        path = "/home/gabriele/Fotos";
        devices = [
          "Server"
          "Phone"
        ];
      };
      WhatApp = {
        enable = true;
        id = "hvv1t-wyatr";
        ignorePerms = false;
        path = "/home/gabriele/WhatsApp";
        devices = [
          "Server"
          "Phone"
        ];
      };
    };

    devices = {
      Server = {
        id = "JDHNKTX-VMKTMRB-YHN5Y2G-FXHRY5R-GTVGTJK-A2Q3OQB-I4A3KHG-V3UG4A4";
        introducer = true;
        autoAcceptFolders = true;
      };
      Phone = {
        id = throw "Please Implement";
      };
    };
  };
}
