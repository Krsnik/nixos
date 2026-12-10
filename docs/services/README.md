# Services

To maximize reproducibility, security and portability services are configured as microvms where possible.

## Configuration

The service is configured in this NixOS configuration as much as possible.

## Secrets

Secrets are managed by sops and the decryption keys are injected into the service by the hypervisor.

## Runtime State

The runtime state is saved on network NVMe drives which are served via NVMe-oF.

Data that several machines share (e.g. the media library) is an NFS volume from `inventory.volumes` instead, mounted with `shared-volumes.mounts`.

The idiomatic storage chain is:

- `network-online.target`
- `${config.nvme-of.targets.jellyfin.serviceName}.service`
- filesystem mount
- application service

`remote-fs.target` remains the umbrella target that collects remote mounts; it should not be the direct prerequisite for the mount itself.
