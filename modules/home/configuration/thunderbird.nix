{ inputs, self, ... }:
let
  passwordSecret = "users/kristian/mail-password";
in
{
  imports = [
    inputs.home-manager.flakeModules.home-manager
  ];

  flake = {
    # Accounts, calendars, address book and their password are declared.
    homeModules.thunderbird =
      {
        config,
        lib,
        osConfig,
        pkgs,
        ...
      }:
      let
        mail = self.lib.configOf "mail";
        inherit (mail.mailserver) fqdn listeners;

        # This user's account on the mailserver; `name` makes the build fail if there is none.
        address = mail.mailserver.accounts."${config.home.username}@${mail.mailserver.systemDomain}".name;
        # As Thunderbird writes it in URIs.
        escapedAddress = lib.escapeURL address;

        # A collection on Radicale, by its ID there.
        dav = type: id: {
          inherit type;
          url = "https://${mail.sandbox.expose.cal.fqdn}/${escapedAddress}/${id}/";
          userName = address;
        };
        calendar = color: id: {
          remote = dav "caldav" id;
          thunderbird = {
            enable = true;
            inherit color;
          };
        };

        # Thunderbird has no setting for passwords: at every start this saves the one from sops as the login for mail,
        # calendars and contacts, or updates it. Runs before the main window opens, so nothing asks for it first.
        savePassword = pkgs.writeText "thunderbird-save-password.js" ''
          {
            const username = ${builtins.toJSON address};
            const passwordFile = ${builtins.toJSON osConfig.sops.secrets.${passwordSecret}.path};
            // Origin and realm, as Thunderbird looks them up.
            const servers = ${
              builtins.toJSON [
                [
                  "imap://${fqdn}"
                  "imap://${fqdn}"
                ]
                [
                  "smtp://${fqdn}"
                  "smtp://${fqdn}"
                ]
                [
                  "https://${mail.sandbox.expose.cal.fqdn}"
                  "Radicale - Password Required"
                ]
              ]
            };

            const save = async () => {
              const { IOUtils } = Cu.getGlobalForObject(Services);
              const password = (await IOUtils.readUTF8(passwordFile)).trimEnd();
              await Services.logins.initializationPromise;
              for (const [origin, realm] of servers) {
                const login = Cc["@mozilla.org/login-manager/loginInfo;1"].createInstance(Ci.nsILoginInfo);
                login.init(origin, null, realm, username, password, "", "");
                const saved = (await Services.logins.searchLoginsAsync({ origin, httpRealm: realm }))
                  .find(other => other.username == username);
                if (!saved) {
                  await Services.logins.addLoginAsync(login);
                } else if (saved.password != password) {
                  await Services.logins.modifyLoginAsync(saved, login);
                }
              }
            };

            const topic = "final-ui-startup";
            const observer = {
              observe() {
                Services.obs.removeObserver(observer, topic);
                let done = false;
                save()
                  .catch(error => Cu.reportError(error))
                  .finally(() => { done = true; });
                Services.tm.spinEventLoopUntil("save password", () => done);
              },
            };
            Services.obs.addObserver(observer, topic);
          }
        '';
      in
      {
        programs.thunderbird = {
          enable = true;

          package = pkgs.thunderbird.override {
            # Lets the script use more than preferences.
            extraAutoConfig = ''pref("general.config.sandbox_enabled", false);'';
            extraPrefsFiles = [ savePassword ];
          };

          profiles."kristian" = {
            isDefault = true;
            withExternalGnupg = true;

            calendarAccountsOrder = [
              "Personal"
              "Work"
              "Austrian Holidays"
              "Uni"
            ];

            settings = {
              # Don't ask to become the default app at every start: homeModules.default sets the defaults (xdg.mimeApps).
              "mail.shell.checkDefaultClient" = false;

              # English is built in.
              "spellchecker.dictionary_path" = "${pkgs.hunspellDicts.de_DE}/share/hunspell";
              "spellchecker.dictionary" = "en-US,de-DE";
              "mail.spellcheck.inline" = true;

              "calendar.item.promptDelete" = false;
              "calendar.timezone.useSystemTimezone" = true;
              "mail.purge.ask" = false;
              # Newest mail on top: by date (18), descending (2). Holds for folders that have no order of their own yet.
              "mailnews.default_sort_type" = 18;
              "mailnews.default_sort_order" = 2;
            };
          };
        };

        xdg.autostart.entries = [
          "${config.programs.thunderbird.finalPackage}/share/applications/thunderbird.desktop"
        ];

        accounts.email.accounts.${address} = {
          primary = true;
          inherit address;
          realName = "Kristian Krsnik, BSc";
          userName = address;
          imap = {
            host = fqdn;
            inherit (listeners.imaps) port;
          };
          smtp = {
            host = fqdn;
            inherit (listeners.submissions) port;
          };

          # More identities to send as. The mailserver has to know them as aliases of the account.
          aliases = [
            {
              address = "gabriele@krsnik.at";
              realName = "Gabriele Krsnik";
            }
            {
              address = "contact@krezzlu.com";
              realName = "Krezzlu";
            }
          ];

          thunderbird = {
            enable = true;
            perIdentitySettings = id: {
              "mail.identity.id_${id}.reply_on_top" = 1;

              # No subfolder per year.
              "mail.identity.id_${id}.archive_granularity" = 0;
            };
          };
        };

        accounts.calendar.accounts = {
          Personal = calendar "#1a5fb4" "c6c790ba-6212-0690-2acb-8b9a474c4711" // {
            primary = true;
          };
          Work = calendar "#f8e45c" "525e247c-fbdb-33e1-e910-74d02a2f5a8b";
          # Kept to look things up: hidden until ticked in the list, and read-only.
          Uni = lib.recursiveUpdate (calendar "#e01b24" "440be05d-8aa8-20d6-d0a3-cea76fda8383") {
            thunderbird = {
              readOnly = true;
              settings = id: { "calendar.registry.calendar_${id}.calendar-main-in-composite" = false; };
            };
          };
        };

        # Kept up to date by Thunderbird; regional holidays name their state.
        accounts.calendar.accounts."Austrian Holidays" = {
          remote = {
            type = "http";
            url = "https://www.thunderbird.net/media/caldata/autogen/AustrianHolidays.ics";
            userName = ""; # null would end up in user.js, which only takes strings, numbers and booleans
          };
          thunderbird = {
            enable = true;
            readOnly = true;
            color = "#2ec27e";
          };
        };

        accounts.contact.accounts.Contacts = {
          remote = dav "carddav" "89ef1fa9-2c19-c5c4-7b3d-b9d54efcfcce";
          thunderbird = {
            enable = true;
            # The default for new contacts, instead of the local "Personal Address Book", which -1 removes.
            # "Collected Addresses" stays: suggestions while writing only come from address books, and it has everyone written to.
            settings =
              id:
              let
                uri = "jscarddav://contact_${id}.sqlite";
              in
              {
                "ldap_2.servers.pab.dirType" = -1;
                "mail.addr_book.view.startupURI" = uri;
                "mail.addr_book.add_item_default_uri" = uri;
                # Mail from contacts is never junk.
                "mail.server.default.whiteListAbURI" = uri;
              };
          };
        };
      };

    nixosModules.secrets = {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops.secrets.${passwordSecret} = {
        owner = "kristian";
        sopsFile = self.lib.rootPath "secrets/shared/workstation.sops.yaml";
      };
    };

    nixosModules.impermanence = {
      imports = [
        inputs.preservation.nixosModules.default
      ];

      preservation.preserveAt."/persist".users."kristian" = {
        directories = [
          ".thunderbird"
          ".cache/thunderbird"
        ];
      };
    };
  };
}
