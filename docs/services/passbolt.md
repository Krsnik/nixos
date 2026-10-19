# Passbolt

## 1 Scope

This document describes administrative tasks for Passbolt.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Registering the first user

```sh
/usr/share/php/passbolt/bin/cake \
    passbolt register_user \
        --username <email> \
        --first-name <first name> \
        --last-name <last name> \
        --role admin
```

## 5 Testing email notifications

```sh
/usr/share/php/passbolt/bin/cake passbolt send_test_email --recipient=test@example.com
```
