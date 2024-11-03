{...}: {
  # For cross-compilations with other machine architectures
  boot.binfmt.emulatedSystems = ["aarch64-linux"];

  # https://nixos.wiki/wiki/Virt-manager
  virtualisation.libvirtd.enable = true;
  programs.virt-manager.enable = true;
  users.extraGroups."libvirt".members = ["kristian"];

  virtualisation.virtualbox.host.enable = true;
  users.extraGroups."vboxusers".members = ["kristian"];
  # virtualisation.virtualbox.host.enableExtensionPack = true;
}
