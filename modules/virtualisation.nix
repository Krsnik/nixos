{...}: {
  config = {
    # For cross-compilations with arm64 machines
    boot.binfmt.emulatedSystems = ["aarch64-linux"];

    # https://nixos.wiki/wiki/VirtualBox
    virtualisation.virtualbox.host.enable = true;
    users.extraGroups.vboxusers.members = ["kristian"];
    virtualisation.virtualbox.host.enableExtensionPack = true;
  };
}
