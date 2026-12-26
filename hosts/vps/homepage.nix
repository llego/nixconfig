{config, ...}: let
  net = config.networkVars;
  homepageGroups = {
    Infra = [
      {
        pocket-id = {
          href = "https://id.cri.su";
          icon = "pocket-id";
          description = "cri.su · pocket id";
          siteMonitor = "https://id.cri.su";
        };
      }
      {
        headplane = {
          href = "https://headplane.vpn.cri.su/admin/";
          icon = "headscale";
          description = "vpn.cri.su · tailnet-only";
          siteMonitor = "https://headplane.vpn.cri.su/admin/login";
        };
      }
      {
        unifi = {
          href = "https://192.168.1.1";
          icon = "unifi";
          description = "home lan · app auth";
        };
      }
      {
        traefik = {
          href = "https://traefik.vpn.cri.su";
          icon = "traefik";
          description = "vpn.cri.su · tailnet-only";
        };
      }
      {
        "Traefik Home" = {
          href = "https://traefik-local.cri.su/dashboard/#/http/routers";
          icon = "traefik";
          description = "home lan · local proxy";
        };
      }
    ];

    Monitoring = [
      {
        uptime-kuma = {
          href = "https://uptime.vpn.cri.su";
          icon = "uptime-kuma";
          description = "vpn.cri.su · tailnet-only";
          siteMonitor = "https://uptime.vpn.cri.su";
        };
      }
    ];

    "Home automation" = [
      {
        gotify = {
          href = "https://gotify.vpn.cri.su";
          icon = "gotify";
          description = "vpn.cri.su · tailnet-only";
          siteMonitor = "https://gotify.vpn.cri.su";
          widget = {
            type = "gotify";
            url = "https://gotify.vpn.cri.su";
            key = "{{HOMEPAGE_VAR_GOTIFY_KEY}}";
          };
        };
      }
      {
        esphome = {
          href = "https://esphome.vpn.cri.su";
          icon = "esphome";
          description = "vpn.cri.su · tailnet-only";
          siteMonitor = "http://${net.hosts.crisuflix}:${toString net.crisuflix.esphome.uiPort}";
        };
      }
    ];

    Tools = [
      {
        OpenCode = {
          href = "https://opencode.vpn.cri.su";
          icon = "opencode";
          description = "vpn.cri.su · tailnet-only";
          siteMonitor = "https://opencode.vpn.cri.su";
        };
      }
      {
        "CUPS printing" = {
          href = "http://localhost:631/printers/";
          icon = "cups.png";
        };
      }
    ];
  };
  groupOrder = [
    "Infra"
    "Monitoring"
    "Media"
    "Home automation"
    "Downloads"
    "Tools"
  ];
  mkGroup = name: {${name} = homepageGroups.${name};};
  orderedGroups = builtins.filter (group: builtins.hasAttr group homepageGroups && homepageGroups.${group} != []) groupOrder;
  extraGroups = builtins.filter (group: !(builtins.elem group groupOrder) && homepageGroups.${group} != []) (builtins.attrNames homepageGroups);
in {
  security.nix-secrets.secrets = {
    homepage-unifi-password = {
      recipients = ["vps"];
      trimTrailingNewline = false;
      isSymlink = false;
    };

    homepage-gotify-key = {
      recipients = ["vps"];
      trimTrailingNewline = false;
      isSymlink = false;
    };

    homepage-oidc-env = {
      recipients = ["vps"];
      trimTrailingNewline = false;
      isSymlink = false;
    };
  };

  services.homepage-dashboard = {
    enable = true;
    listenPort = 3000;
    allowedHosts = "cri.su";

    # The secret files contain HOMEPAGE_VAR_* environment variables used below.
    environmentFiles = [
      config.security.nix-secrets.secrets.homepage-unifi-password.path
      config.security.nix-secrets.secrets.homepage-gotify-key.path
      config.security.nix-secrets.secrets.homepage-oidc-env.path
    ];

    docker.crisuflix = {
      host = net.hosts.crisuflix;
      port = 2375;
    };

    settings = {
      title = "cri.su - homepage";
      color = "slate";
      layout = [
        {Infra = {};}
        {Monitoring = {};}
        {Media = {};}
        {"Home automation" = {};}
        {Downloads = {};}
        {Tools = {};}
      ];
    };

    # widgets = [
    #   {
    #     unifi_console = {
    #       url = "https://192.168.1.1";
    #       username = "homepage";
    #       password = "{{HOMEPAGE_VAR_UNIFI_PASSWORD}}";
    #     };
    #   }
    # ];

    services = map mkGroup (orderedGroups ++ extraGroups);

    bookmarks = [
      {
        "Cloud tools" = [
          {
            "Proton Mail" = [
              {
                icon = "si-protonmail";
                href = "https://mail.proton.me";
              }
            ];
          }
          {
            Todoist = [
              {
                icon = "si-todoist";
                href = "https://app.todoist.com";
              }
            ];
          }
          {
            Leakomatic = [
              {
                href = "https://cloud.leakomatic.com";
                icon = "mdi-water";
              }
            ];
          }
          {
            Instapaper = [
              {
                href = "https://www.instapaper.com/u";
                icon = "si-instapaper";
              }
            ];
          }
        ];
      }
      {
        "Cloud infra" = [
          {
            Tailscale = [
              {
                href = "https://login.tailscale.com/admin/machines";
                icon = "si-tailscale";
              }
            ];
          }
          {
            "Hetzner Console" = [
              {
                href = "https://console.hetzner.com/projects";
                icon = "si-hetzner";
              }
            ];
          }
          {
            Zoner = [
              {
                href = "https://home.zoner.fi/my-products";
                icon = "mdi-alpha-z";
              }
            ];
          }
          {
            Bittivirta = [
              {
                href = "https://portal.bittivirta.fi/clientarea.php?action=services";
                icon = "mdi-server";
              }
            ];
          }
          {
            SimpleLogin = [
              {
                href = "https://app.simplelogin.io/dashboard/";
                icon = "si-simplelogin";
              }
            ];
          }
        ];
      }
    ];
  };
}
