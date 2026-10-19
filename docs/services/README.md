# Services

## 1 Scope

This document specifies the general architecture that applies to all services of the network.

## 2 Normative references

The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document.

- [NVMe over Fabrics](../nvme-of.md)

## 3 Terms and definitions

### 3.1

**runtime state**

data that a service creates while it runs and that is not derived from its configuration

## 4 Isolation

For reproducibility, security and portability, services should run as micro VMs.

## 5 Configuration

A service shall be configured in this NixOS configuration as far as possible.

## 6 Secrets

Secrets are managed with sops.
The hypervisor injects the decryption keys into the service.

## 7 Runtime state

Runtime state is stored on network NVMe drives that are served via NVMe-oF.
The storage chain shall be ordered as specified in [NVMe over Fabrics](../nvme-of.md), Clause 5:

1. `network-online.target`
1. `${config.nvme-of.targets.<service>.serviceName}.service`
1. filesystem mount
1. application service

NOTE `remote-fs.target` collects remote mounts as an aggregate target and is not the direct prerequisite of the mount.
