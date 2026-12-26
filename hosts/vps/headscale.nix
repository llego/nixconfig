{
  config,
  pkgs,
  ...
}: let
  net = config.networkVars;
  headscalePort = 8085;
  headplanePort = 8086;
in {
  security.nix-secrets.secrets = {
    headplane-cookie-secret = {
      recipients = ["vps"];
      owner = "headscale";
      group = "headscale";
      trimTrailingNewline = false;
      isSymlink = false;
    };

    headscale-api-key = {
      recipients = ["vps"];
      owner = "headscale";
      group = "headscale";
      trimTrailingNewline = false;
      isSymlink = false;
    };

    headscale-oidc-client-secret = {
      recipients = ["vps"];
      owner = "headscale";
      group = "headscale";
      trimTrailingNewline = false;
      isSymlink = false;
    };

    pocket-id-headscale-client-secret = {
      recipients = ["vps"];
      owner = "headscale";
      group = "headscale";
      trimTrailingNewline = false;
      isSymlink = false;
    };
  };

  services.headscale = {
    enable = true;
    address = "0.0.0.0";
    port = headscalePort;

    settings = {
      server_url = "https://headscale.cri.su";
      listen_addr = "127.0.0.1:${toString headscalePort}";
      trusted_proxies = ["127.0.0.1/32" "::1/128"];
      tls_cert_path = null;
      tls_key_path = null;

      dns = {
        magic_dns = true;
        base_domain = "tailnet.cri.su";
        # Keep each network's resolver for public DNS while retaining split DNS.
        override_local_dns = false;
        search_domains = ["tailnet.cri.su"];
        nameservers = {
          global = [
            "https://dns.quad9.net/dns-query"
          ];
          split = {
            # Headscale extra_records do not wildcard-match. Route the private
            # service namespace to dnsmasq, which answers *.vpn.cri.su with the
            # VPS tailnet IP while keeping the public cri.su zone untouched.
            "vpn.cri.su." = [net.tailnetIPs.vps];
            "home." = ["192.168.1.1"];
            "iot." = ["192.168.3.1"];
          };
        };
      };
      prefixes = {
        v4 = "100.64.0.0/10";
        v6 = "fd7a:115c:a1e0::/48";
        allocation = "sequential";
      };
      policy = {
        mode = "file";
        path = pkgs.writeText "headscale-policy.hujson" ''
          {
            // Keep the existing tailnet behavior: all nodes may talk to all other
            // nodes. Adding any policy file replaces Headscale's implicit defaults.
            "acls": [
              {
                "action": "accept",
                "src": ["*"],
                "dst": ["*:*"]
              }
            ],

            // Browser SSH/Tailscale SSH requires an explicit SSH rule. Limit it to
            // same-owner devices and the local non-root account used on NixOS hosts.
            "ssh": [
              {
                "action": "accept",
                "src": ["autogroup:member"],
                "dst": ["autogroup:self"],
                "users": ["llego"]
              }
            ]
          }
        '';
      };
      oidc = {
        # Pocket ID client ID is intentionally shared with Headplane so both
        # services resolve the same OIDC subject for each user.
        issuer = "https://id.cri.su";
        client_id = "5fc8cf12-7a93-4d30-ae98-b20eddb9d9f3";
        client_secret_path = config.security.nix-secrets.secrets.pocket-id-headscale-client-secret.path;
        scope = ["openid" "profile" "email" "groups"];
        pkce = {
          enabled = true;
          method = "S256";
        };
      };
    };
  };

  systemd.services.headscale = {
    after = ["pocket-id.service" "traefik.service"];
    wants = ["pocket-id.service" "traefik.service"];

    preStart = ''
      for _ in $(seq 1 20); do
        if ${pkgs.curl}/bin/curl --fail --silent --max-time 2 \
          --cacert /etc/ssl/certs/ca-certificates.crt \
          https://id.cri.su/.well-known/openid-configuration > /dev/null 2>&1; then
          exit 0
        fi
        sleep 1
      done
      echo "Timed out waiting for Pocket ID OIDC discovery" >&2
      exit 1
    '';
  };

  systemd.services.headplane = {
    after = ["headscale.service"];
    wants = ["headscale.service"];
  };

  services.dnsmasq = {
    enable = true;
    resolveLocalQueries = false;
    settings = {
      # Serve split DNS only on the tailnet; public DNS for cri.su remains with
      # Hetzner. This lets Docker services use *.vpn.cri.su labels without
      # adding one Headscale DNS record per service.
      interface = "tailscale0";
      bind-interfaces = true;
      listen-address = net.tailnetIPs.vps;
      address = ["/vpn.cri.su/${net.tailnetIPs.vps}"];
      # Keep other query types for private names from leaking to public DNS.
      local = ["/vpn.cri.su/"];

      # Do not use system resolvers or forward unrelated queries.
      no-resolv = true;
    };
  };

  networking.firewall.interfaces.tailscale0 = {
    allowedTCPPorts = [53];
    allowedUDPPorts = [53];
  };

  systemd.services.dnsmasq = {
    after = ["tailscaled.service"];
    wants = ["tailscaled.service"];
    preStart = ''
      for _ in $(seq 1 60); do
        if ${pkgs.iproute2}/bin/ip addr show tailscale0 | ${pkgs.gnugrep}/bin/grep -q ${net.tailnetIPs.vps}; then
          exit 0
        fi
        sleep 1
      done
      echo "Timed out waiting for ${net.tailnetIPs.vps} on tailscale0" >&2
      exit 1
    '';
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  services.headplane = {
    enable = true;
    settings = {
      server = {
        host = "127.0.0.1";
        port = headplanePort;
        base_url = "https://headplane.vpn.cri.su";
        cookie_secure = true;
        cookie_secret_path = config.security.nix-secrets.secrets.headplane-cookie-secret.path;
      };
      headscale = {
        url = "https://headscale.cri.su";
        public_url = "https://headscale.cri.su";
        config_path = config.services.headscale.configFile;
        api_key_path = config.security.nix-secrets.secrets.headscale-api-key.path;
      };
      oidc = {
        # Explicitly enable Pocket ID SSO; the module defaults this to false.
        enabled = true;
        # SSO is confirmed, so remove the API-key login recovery fallback.
        disable_api_key_login = true;
        issuer = "https://id.cri.su";
        client_id = "5fc8cf12-7a93-4d30-ae98-b20eddb9d9f3";
        client_secret_path = config.security.nix-secrets.secrets.pocket-id-headscale-client-secret.path;
        use_pkce = true;
        token_endpoint_auth_method = "client_secret_basic";
      };
      integration.agent = {
        enabled = true;
      };
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/headplane/agent 0700 headscale headscale - -"
  ];

  services.traefik.dynamicConfigOptions.http = {
    routers = {
      headscale = {
        rule = "Host(`headscale.cri.su`)";
        entryPoints = ["websecure"];
        service = "headscale";
        tls.certResolver = "hetzner";
        # Browser SSH runs from headplane.vpn.cri.su but needs direct browser
        # access to Headscale's DERP/WebSocket endpoints on headscale.cri.su.
        middlewares = ["headscale-cors"];
      };
      headplane = {
        rule = "Host(`headplane.vpn.cri.su`)";
        entryPoints = ["websecure"];
        service = "headplane";
        tls.certResolver = "hetzner";
        middlewares = ["tailnet-only"];
      };
    };

    services = {
      headscale.loadBalancer = {
        servers = [
          {
            url = "http://127.0.0.1:${toString headscalePort}";
          }
        ];
        passHostHeader = true;
      };
      headplane.loadBalancer.servers = [
        {
          url = "http://127.0.0.1:${toString headplanePort}";
        }
      ];
    };

    middlewares.headscale-cors.headers = {
      accessControlAllowOriginList = ["https://headplane.vpn.cri.su"];
      accessControlAllowMethods = ["GET" "POST" "OPTIONS"];
      accessControlAllowHeaders = [
        "Content-Type"
        "Upgrade"
        "Sec-WebSocket-Protocol"
      ];
      addVaryHeader = true;
    };
  };
}
