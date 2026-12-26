{config, pkgs, ...}: let
  net = config.networkVars;
  data = "/mnt/illby/appstorage/yle-podcast";
  port = net.crisuflix.ylePodcast.port;
  podcast = import ../pkgs/yle-podcast {inherit pkgs;};
  nginxConfig = pkgs.writeText "yle-podcast-nginx.conf" ''
    pid /run/yle-podcast-nginx/nginx.pid;
    error_log stderr;
    events { worker_connections 128; }
    http {
      access_log off;
      default_type application/octet-stream;
      types { application/rss+xml xml; audio/mp4 m4a; }
      client_body_temp_path /run/yle-podcast-nginx/client;
      proxy_temp_path /run/yle-podcast-nginx/proxy;
      fastcgi_temp_path /run/yle-podcast-nginx/fastcgi;
      uwsgi_temp_path /run/yle-podcast-nginx/uwsgi;
      scgi_temp_path /run/yle-podcast-nginx/scgi;
      server {
        listen ${net.tailnetIPs.crisuflix}:${toString port};
        root ${data}/public;
        location = /feed.xml { }
        location ~ ^/audio/1-[0-9]+\.m4a$ { }
        location / { return 404; }
      }
    }
  '';
in {
  systemd.services.yle-podcast-sync = {
    description = "Download Sällskapet and update the private podcast feed";
    after = ["network-online.target" "zfs-mount.service"];
    wants = ["network-online.target"];
    unitConfig.RequiresMountsFor = data;
    unitConfig.OnFailure = "yle-podcast-notify.service";
    preStart = ''${pkgs.util-linux}/bin/mountpoint -q ${data}'';
    serviceConfig = {
      Type = "oneshot";
      User = "apps";
      Group = "apps";
      UMask = "0022";
      ExecStart = "${podcast}/bin/yle-podcast --data ${data} --series https://arenan.yle.fi/1-78568756 --base-url https://podcast.vpn.cri.su";
      TimeoutStartSec = "12h";
      ProtectSystem = "strict";
      ReadWritePaths = [data];
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
  security.nix-secrets.secrets.yle-podcast-gotify-token = {
    recipients = ["crisuflix"];
    trimTrailingNewline = false;
    isSymlink = false;
  };

  systemd.services.yle-podcast-notify = {
    description = "Notify Gotify of a Yle podcast sync failure";
    after = ["network-online.target"];
    wants = ["network-online.target"];
    serviceConfig = {
      Type = "oneshot";
      DynamicUser = true;
      LoadCredential = "gotify-token:${config.security.nix-secrets.secrets.yle-podcast-gotify-token.path}";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
    };
    script = ''
      ${pkgs.python3}/bin/python3 - <<'PY'
      import json, os, pathlib, urllib.request
      token = pathlib.Path(os.environ["CREDENTIALS_DIRECTORY"], "gotify-token").read_text().strip()
      request = urllib.request.Request(
          "https://gotify.vpn.cri.su/message",
          data=json.dumps({"title": "Yle podcast sync failed", "message": "Check journalctl -u yle-podcast-sync on crisuflix.", "priority": 5}).encode(),
          headers={"X-Gotify-Key": token, "Content-Type": "application/json"}, method="POST")
      with urllib.request.urlopen(request, timeout=20) as response:
          print("Gotify notification sent:", response.status)
      PY
    '';
  };
  systemd.timers.yle-podcast-sync = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2min";
      OnUnitInactiveSec = "6h";
    };
  };

  systemd.services.yle-podcast-http = {
    description = "Serve the private Yle podcast feed";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "tailscaled.service" "tailscaled-set.service" "zfs-mount.service"];
    wants = ["network-online.target" "tailscaled.service" "tailscaled-set.service"];
    unitConfig.RequiresMountsFor = data;
    preStart = ''
      ${pkgs.util-linux}/bin/mountpoint -q ${data}
      for _ in $(seq 1 120); do
        if [ "$(${pkgs.tailscale}/bin/tailscale ip -4 2>/dev/null)" = "${net.tailnetIPs.crisuflix}" ]; then exit 0; fi
        sleep 1
      done
      echo "Timed out waiting for Tailscale IPv4"
      exit 1
    '';
    serviceConfig = {
      User = "apps";
      Group = "apps";
      RuntimeDirectory = "yle-podcast-nginx";
      ExecStart = "${pkgs.nginx}/bin/nginx -e stderr -c ${nginxConfig} -g 'daemon off;'";
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStartSec = "150s";
      ProtectSystem = "strict";
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [port];
}
