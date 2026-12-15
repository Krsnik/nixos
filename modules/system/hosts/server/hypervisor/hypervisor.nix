{
  flake = {
    nixosModules.hypervisor = { config, ... }: {
      # The microVMs' NIC, on the NAS' bridge like ens2 (truenas-vm-hardware-configuration).
      topology.self.interfaces.vms.physicalConnections = [
        (config.lib.topology.mkConnection "nas" "enp6s0")
      ];

      swapDevices = [
        {
          device = "/var/lib/swapfile";
          size = 16 * 1024;
        }
      ];

      # Two NICs on TrueNAS' bridge: the host's own (ens2, its address and lease)
      # and one only for the microVMs' macvtap links (vms, microvm-services' nicLink).
      # macvtap hides a host and the guests on the same lower device from each other,
      # so the monitoring VM couldn't reach the host; on a separate device their traffic goes out to the bridge and back.
      # Named by MAC: a NIC's kernel name follows its PCI slot, and a new device can move it.
      systemd.network.links = {
        "10-ens2" = {
          matchConfig.MACAddress = "00:a0:98:3a:a4:da";
          linkConfig.Name = "ens2";
        };
        "10-vms" = {
          matchConfig.MACAddress = "00:a0:98:67:2d:8e";
          linkConfig.Name = "vms";
        };
      };

      # Up, but without an address of its own: with two in the same subnet, replies could leave through either NIC.
      networking.interfaces.vms.useDHCP = false;
      networking.dhcpcd.denyInterfaces = [ "vms" ];
      boot.kernel.sysctl."net.ipv6.conf.vms.disable_ipv6" = 1;
    };
  };
}
