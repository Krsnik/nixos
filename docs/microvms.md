# Micro VMs

## 1 Scope

This document records constraints that apply to micro VMs.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Constraints

### 4.1 Volume size

The hypervisor backend cannot handle volumes that are exactly 2 GiB in size.
A micro VM volume shall therefore not be exactly 2 GiB.
