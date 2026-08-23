# GPG

## Transfer a Key

On the old machine

```sh
gpg --export-secret-keys <KEY> > key.gpg
```

On new machine

```sh
gpg --import key.gpg
```

Set the trust level of the new key

```sh
gpg --edit-key <KEY> trust
  # enter 5<RETURN> (I trust ultimately)
  # enter y<RETURN> (Really set this key to ultimate trust - Yes)
```
