# Passbolt

## Register First User

```sh
/usr/share/php/passbolt/bin/cake \
    passbolt register_user \
        --username YOUR_EMAIL \
        --first-name YOUR_NAME \
        --last-name YOUR_LASTNAME \
        --role admin
```

## Troubleshoot Email Notifications

```sh
/usr/share/php/passbolt/bin/cake passbolt send_test_email --recipient=test@example.com
```
