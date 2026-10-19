# GPG

## 1 Scope

This document describes how a GPG secret key is transferred from one machine to another.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Key transfer

1. Export the secret key on the old machine:

   ```sh
   gpg --export-secret-keys <KEY> > key.gpg
   ```

1. Import the key on the new machine:

   ```sh
   gpg --import key.gpg
   ```

1. Set the trust level of the imported key:

   ```sh
   gpg --edit-key <KEY> trust
     # enter 5<RETURN> (I trust ultimately)
     # enter y<RETURN> (Really set this key to ultimate trust - Yes)
   ```

NOTE `key.gpg` contains the secret key and should be deleted from both machines after the import.
