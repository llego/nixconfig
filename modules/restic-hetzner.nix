{config, lib, ...}: {
  options.resticHetzner.commonSettings = lib.mkOption {
    type = lib.types.attrs;
    default = {
      pruneOpts = [
        "--keep-daily 30"
        "--keep-monthly 12"
      ];
      timerConfig = {
        OnCalendar = "*-*-* 04:00:00";
        Persistent = true;
        RandomizedDelaySec = "5m";
      };
      passwordFile = config.security.nix-secrets.secrets.restic-hetzner-password.path;
      environmentFile = config.security.nix-secrets.secrets.hetzner-s3-credentials.path;
    };
    description = "Shared settings for restic backups to Hetzner Object Storage";
  };

  config = {
    security.nix-secrets.secrets = {
      restic-hetzner-password = {
        recipients = ["crisuflix" "vps"];
        trimTrailingNewline = false;
        isSymlink = false;
      };

      hetzner-s3-credentials = {
        recipients = ["crisuflix" "vps"];
        path = "/var/lib/restic/hetzner-s3-credentials";
        trimTrailingNewline = false;
        isSymlink = false;
      };
    };
  };
}
