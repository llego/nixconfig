{
  config,
  pkgs,
  ...
}: let
  # Hetzner Object Storage endpoint (Helsinki)
  hetznerS3Endpoint = "https://hel1.your-objectstorage.com";

  # Repository prefix
  repoPrefix = "crisuflix-";

  hetznerCommonSettings =
    config.resticHetzner.commonSettings
    // {
      createWrapper = false;
    };
in {
  imports = [
    ./../../modules/restic-hetzner.nix
  ];

  security.nix-secrets.secrets = {
    restic-storj-password = {
      recipients = ["crisuflix"];
      trimTrailingNewline = false;
      isSymlink = false;
    };

    storj-s3-credentials = {
      recipients = ["crisuflix"];
      path = "/var/lib/restic/storj-s3-credentials";
      trimTrailingNewline = false;
      isSymlink = false;
    };
  };

  # Install restic
  environment.systemPackages = with pkgs; [restic];

  # Restic backup configurations
  services.restic.backups = {
    # Books backup
    bocker-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}bocker";
      paths = ["/mnt/veckjarvi/media/bocker"];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };

    # Home videos backup with exclusions
    hemmavideon-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}hemmavideon";
      paths = ["/mnt/veckjarvi/hemmavideon"];
      exclude = ["**/2018-03 Sydamerika/gopro"];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };

    # Music backup
    musik-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}musik";
      paths = ["/mnt/veckjarvi/media/musik"];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };

    # Photos backup
    fotografier-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}fotografier";
      paths = ["/mnt/veckjarvi/fotografier/library-new"];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };

    # Docker backup with exclusions
    docker-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}docker";
      paths = ["/mnt/illby/docker"];
      exclude = [
        "**/jellyfin/data/metadata"
        "**/MediaCover"
      ];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };

    # OpenCloud data backup
    opencloud-hetzner = {
      repository = "s3:${hetznerS3Endpoint}/${repoPrefix}opencloud";
      paths = ["/mnt/veckjarvi/opencloud"];
      inherit (hetznerCommonSettings) pruneOpts createWrapper timerConfig passwordFile environmentFile;
    };
  };

  # Ensure restic state directory exists
  systemd.tmpfiles.rules = [
    "d /var/lib/restic 0750 root root -"
  ];

  # Optional: Create a script to check backup status
  environment.etc."restic-backup-status.sh" = {
    text = ''
      #!/usr/bin/env bash
      echo "=== Restic Backup Status ==="
      for backup in bocker-hetzner hemmavideon-hetzner musik-hetzner fotografier-hetzner docker-hetzner opencloud-hetzner; do
        echo ""
        echo "Backup: $backup"
        systemctl status "restic-backups-$backup" --no-pager -l | grep -E "(Active:|Loaded:|Main PID:)" || true
        echo "Last run:"
        journalctl -u "restic-backups-$backup" -n 3 --no-pager -o cat | tail -1 || echo "  No logs available"
        echo "Next run:"
        systemctl list-timers "restic-backups-$backup" --no-pager | tail -2 | head -1 || echo "  Timer not active"
      done
    '';
    mode = "0755";
  };
}
