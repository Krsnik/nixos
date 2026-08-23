# Workstation

After first deployment it suffices to do `nrs` for `sudo nixos-rebuild switch ...` or `nrb` for `sudo nixos-rebuild boot ...`.
This relies on the flake being saved to `/etc/nixos`.

## GPU Fan Control

### Enable

By default, Nvidia GPUs manage the fan speed with the firmware.
To change this setting to allow this script to control your fan speed, use the below command.
Do not forget to revert this command if disabling this fan control script.

```sh
sudo nvidia-settings -a gpufancontrolstate=1
```

### Disable

Pausing or disabling the script will leave the GPU fans spinning at the last set speed.
Automatic fan control will be disabled.
To re-enable fan control after pausing or disabling the service, set:

```sh
sudo nvidia-settings -a gpufancontrolstate=0
```
