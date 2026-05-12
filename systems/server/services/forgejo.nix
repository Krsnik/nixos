{ ... }:
{
  networking.firewall.allowedTCPPorts = [
    22
    3000
  ];

  users = {
    groups.forgejo = {
      gid = 3001;
    };

    users.forgejo = {
      uid = 3001;
    };
  };

  services.forgejo = rec {
    enable = true;

    stateDir = "/var/lib/forgejo";
    customDir = "${stateDir}/gitea";
    repositoryRoot = "${stateDir}/git/repositories";
    database.path = "${customDir}/gitea.db";
    lfs.contentDir = "${stateDir}/git/lfs";

    settings = {
      server = {
        DOMAIN = "git.krsnik.at";
        SSH_DOMAIN = "krsnik.at";
        ROOT_URL = "https://git.krsnik.at";
      };

      mailer = {
        ENABLED = true;
        FROM = "forgejo@krsnik.at";
        PROTOCOL = "smtps";
        SMTP_ADDR = "mail.krsnik.at";
        SMTP_PORT = 465;
        USER = "forgejo@krsnik.at";
        PASSWD = "WvFX3BihBLHAXPRqkUYnXNXb3mpTzSQN";
      };

      service = {
        REGISTER_EMAIL_CONFIRM = true;
        ENABLE_NOTIFY_MAIL = true;
      };
    };
  };
}
