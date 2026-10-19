# Workstation

## 1 Scope

This document describes the operation of a workstation after its first deployment.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Rebuilding

After the first deployment, the following aliases are available:

- `nrs` for `sudo nixos-rebuild switch ...`;
- `nrb` for `sudo nixos-rebuild boot ...`.

The flake shall be located at `/etc/nixos` for the aliases to work.

## 5 GPU fan control

### 5.1 Enabling

By default, the firmware of Nvidia GPUs controls the fan speed.
For the fan control script to take over, firmware control shall be switched off:

```sh
sudo nvidia-settings -a gpufancontrolstate=1
```

This shall be reverted when the fan control script is disabled.

### 5.2 Disabling

Pausing or disabling the script leaves the fans at the last speed it set.
To return fan control to the firmware:

```sh
sudo nvidia-settings -a gpufancontrolstate=0
```
