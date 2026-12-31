# Provides reverse proxy with Redis for traefik-kop integration
{config, ...}: let
  net = config.networkVars;
  traefikPort = 8080;
  # Full-size segments from the Pixel can disappear on the mobile tunnel path.
  # Advertise a smaller MSS in HTTPS SYN-ACKs so browser TLS handshakes fit.
  pixelMss = "OUTPUT -o tailscale0 -d ${net.tailnetIPs.pixel10} -p tcp --sport 443 --tcp-flags SYN,ACK SYN,ACK -m comment --comment pixel10-https -j TCPMSS --set-mss 1100";
in {
  networking.firewall = {
    extraCommands = ''
      iptables -w -t mangle -C ${pixelMss} 2>/dev/null || iptables -w -t mangle -I ${pixelMss}
    '';
    extraStopCommands = ''
      iptables -w -t mangle -D ${pixelMss} 2>/dev/null || true
    '';
  };

  security.nix-secrets.secrets = {
    traefik-redis-password = {
    };

    desec-dns-token = {
    };

    hetzner-dns-token-env-variable = {
    };

    traefik-redis-env-vps = {
    };

    captcha-protect-turnstile = {
    };
  };

  # Redis for traefik-kop (crisuflix publishes container routes here)
  services.redis.servers.traefik = {
    enable = true;
    bind = null;
    port = 6379;
    requirePassFile = config.security.nix-secrets.secrets.traefik-redis-password.path;
    settings = {
      protected-mode = "no";
    };
  };

  # Redis can start before tailscale0 has its address; the firewall limits remote access to crisuflix.
  systemd.services.redis-traefik = {
    serviceConfig = {
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  systemd.services.traefik = {
    after = ["redis-traefik.service"];
    wants = ["redis-traefik.service"];
    serviceConfig.Environment = [
      "LEGO_DISABLE_CNAME_SUPPORT=true"
    ];
  };

  # Traefik reverse proxy
  services.traefik = {
    enable = true;

    # Inject DNS provider API tokens for ACME DNS-01 challenges
    # Also disable lego CNAME following to prevent zone-detection errors with apex domains
    environmentFiles = [
      config.security.nix-secrets.secrets.desec-dns-token.path
      config.security.nix-secrets.secrets.hetzner-dns-token-env-variable.path
      config.security.nix-secrets.secrets.traefik-redis-env-vps.path
      config.security.nix-secrets.secrets.captcha-protect-turnstile.path
    ];

    staticConfigOptions = {
      api = {
        dashboard = true;
        insecure = true;
      };

      experimental.plugins.captcha-protect = {
        moduleName = "github.com/libops/captcha-protect";
        version = "v1.16.0";
      };

      entryPoints = {
        traefik = {
          address = ":${toString traefikPort}";
        };
        web = {
          address = ":80";
          http.redirections.entryPoint = {
            to = "websecure";
            scheme = "https";
          };
        };
        websecure = {
          address = ":443";
          http.tls = {
            certResolver = "hetzner";
            domains = [
              {
                main = "cri.su";
                sans = ["*.cri.su"];
              }
              {
                main = "vpn.cri.su";
                sans = ["*.vpn.cri.su"];
              }
              {
                main = "christiansandberg.fi";
                sans = ["*.christiansandberg.fi"];
              }
              {
                main = "sandbergs.fi";
                sans = ["*.sandbergs.fi"];
              }
              {
                main = "crisusandberg.fi";
                sans = ["*.crisusandberg.fi"];
              }
              {
                main = "csandberg.fi";
                sans = ["*.csandberg.fi"];
              }
            ];
          };
        };
      };

      certificatesResolvers = {
        # DNS-01 via Hetzner Cloud API — covers all Hetzner-hosted zones
        # Also aliased as "myresolver" for traefik-kop redis routers from crisuflix
        hetzner.acme = {
          email = "hetzner.traefikadmin@cri.su";
          storage = "/var/lib/traefik/acme.json";
          dnsChallenge = {
            provider = "hetzner";
            delayBeforeCheck = 10;
          };
        };
        myresolver.acme = {
          email = "hetzner.traefikadmin@cri.su";
          storage = "/var/lib/traefik/acme.json";
          dnsChallenge = {
            provider = "hetzner";
            delayBeforeCheck = 10;
          };
        };
        # DNS-01 via deSEC — covers csandberg.consulting (on deSEC nameservers)
        desec.acme = {
          email = "hetzner.traefikadmin@cri.su";
          storage = "/var/lib/traefik/acme.json";
          dnsChallenge = {
            provider = "desec";
            delayBeforeCheck = 10;
          };
        };
      };

      providers = {
        redis = {
          endpoints = ["127.0.0.1:${toString config.services.redis.servers.traefik.port}"];
          password = "$TRAEFIK_REDIS_PASSWORD";
          rootKey = "traefik";
        };
      };

      serversTransport.insecureSkipVerify = true;
    };

    # Dynamic configuration for the VPS edge and services hosted on crisuflix.
    # VPS-local service routes live beside their service definitions.
    dynamicConfigOptions = {
      http = {
        routers = {
          # Reserve this priority above service routers, including routes from Redis.
          # Tailnet requests skip this guard and reach their normal service router.
          vpn-block-public = {
            rule = "HostRegexp(`^.+\\.vpn\\.cri\\.su$`) && !ClientIP(`100.64.0.0/10`)";
            entryPoints = ["websecure"];
            priority = 1000000;
            middlewares = ["tailnet-only"];
            service = "noop@internal";
            tls = {};
          };
          esphome = {
            rule = "Host(`esphome.vpn.cri.su`)";
            entryPoints = ["websecure"];
            service = "esphome";
            tls.certResolver = "hetzner";
            middlewares = ["tailnet-only"];
          };
          opencode = {
            rule = "Host(`opencode.vpn.cri.su`)";
            entryPoints = ["websecure"];
            service = "opencode";
            tls.certResolver = "hetzner";
            middlewares = ["tailnet-only"];
          };
          yle-podcast = {
            rule = "Host(`podcast.vpn.cri.su`)";
            entryPoints = ["websecure"];
            service = "yle-podcast";
            tls.certResolver = "hetzner";
            middlewares = ["tailnet-only"];
          };
          homepage = {
            rule = "Host(`cri.su`)";
            entryPoints = ["websecure"];
            service = "homepage";
            tls.certResolver = "hetzner";
          };
          traefik-dashboard = {
            rule = "Host(`traefik.vpn.cri.su`)";
            entryPoints = ["websecure"];
            service = "traefik-api";
            tls.certResolver = "hetzner";
            middlewares = ["tailnet-only"];
          };
        };

        services = {
          homepage.loadBalancer.servers = [
            {
              url = "http://127.0.0.1:${toString config.services.homepage-dashboard.listenPort}";
            }
          ];
          esphome.loadBalancer.servers = [
            {
              url = "http://${net.hosts.crisuflix}:${toString net.crisuflix.esphome.uiPort}";
            }
          ];
          opencode.loadBalancer.servers = [
            {
              url = "http://${net.hosts.crisuflix}:${toString net.crisuflix.opencode.port}";
            }
          ];
          yle-podcast.loadBalancer.servers = [
            {
              url = "http://${net.hosts.crisuflix}:${toString net.crisuflix.ylePodcast.port}";
            }
          ];
          traefik-api.loadBalancer.servers = [
            {
              url = "http://127.0.0.1:${toString traefikPort}";
            }
          ];
        };

        middlewares = {
          tailnet-only.ipAllowList.sourceRange = ["100.64.0.0/10"];

          captcha-protect-demo.plugin.captcha-protect = {
            window = 864000;
            protectRoutes = ["/"];
            captchaProvider = "turnstile";
            siteKey = "0x4AAAAAAGpHO4PNpKXsXUxz";
            secretKey = "{{ env \"TURNSTILE_SECRET_KEY\" }}";
            # Challenge every client, including crawlers and monitoring.
            goodBots = [];
            enableCommonCrawlIPCheck = "false";
            enableGooglebotIPCheck = "false";
            enableUptimeRobotBypass = "false";
            logLevel = "INFO";
          };
        };
      };
    };
  };
}
