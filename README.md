# NixOS Configuration

This is my (perhaps overly complex) nixconfig which covers basically all of my machines. Most of the configuration is AI generated.

My Docker Compose files are not available in this repo.

## Hosts

| Host        | Purpose               |
| ----------- | --------------------- |
| `laptop`    | Daily driver          |
| `vps`       | Public edge           |
| `crisuflix` | NAS and home services |
| `rpi5`      | Home Assistant kiosk  |

Notable pieces of software in my infrastructure that bring me joy (some of these are running as Docker containers and therefore not configured in this repo):

- **NixOS:** [hjem](https://github.com/feel-co/hjem), [hjem-impure](https://github.com/Rexcrazy804/hjem-impure), [disko](https://github.com/nix-community/disko), [nix-secrets](https://github.com/unnamed-systems/nix-secrets), [mcp-nixos](https://github.com/utensils/mcp-nixos)
- **Storage:** [ZFS](https://openzfs.org/), [Sanoid](https://github.com/jimsalterjrs/sanoid), [Restic](https://restic.net/)
- **Media management:** [Jellyfin](https://jellyfin.org/), [SABnzbd](https://sabnzbd.org/), [Servarr](https://wiki.servarr.com/), [Grimmory](https://github.com/gabe565/grimmory), [Immich](https://immich.app/), [Beets](https://beets.io/)
- **Networks:** [Traefik](https://traefik.io/), [traefik-kop](https://github.com/jittering/traefik-kop), [Pocket ID](https://pocket-id.org/), [Tailscale](https://tailscale.com/), [Headscale](https://headscale.net/), [Headplane](https://github.com/tale/headplane)
- **Admin and monitoring:** [Dockge](https://dockge.kuma.pet/), [Gotify](https://gotify.net/), [Homepage](https://gethomepage.dev/), [Uptime Kuma](https://uptime.kuma.pet/), [Beszel](https://beszel.dev/)
- **Desktop environment:** [Niri](https://github.com/YaLTeR/niri), [Noctalia](https://github.com/noctalia-dev/noctalia), [Helix](https://helix-editor.com/), [Yazi](https://yazi-rs.github.io/), [Foot](https://codeberg.org/dnkl/foot), [Zen Browser](https://zen-browser.app/), [OpenCode](https://opencode.ai/)
- **Home automation:** [Home Assistant](https://www.home-assistant.io/), [Music Assistant](https://music-assistant.io/), [Frigate](https://frigate.video/)
- **Tools:** [OpenCloud](https://opencloud.eu/), [Anchor Notes](https://github.com/ZhFahim/anchor), [I Hate Money](https://ihatemoney.org/), [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness)

## Public And Tailnet Routing

SSH on `vps` is restricted to the tailnet by the host firewall; use `vps.tailnet.cri.su` (or `100.64.0.4`) instead of the public hostname.

Traefik on `vps` serves public `*.cri.su` services and tailnet-only `*.vpn.cri.su` services. Docker services on `crisuflix` publish routes through traefik-kop and Redis, with backend traffic carried over Tailscale. Headscale manages the tailnet and private DNS; Pocket ID provides application OIDC sign-in where configured.

Public routers can opt into human verification with the `captcha-protect` Traefik plugin. The plugin is enabled in the VPS static configuration; protected routers reference a `captcha-protect-*@file` middleware. The public book-analysis demo uses Cloudflare Turnstile, with the secret stored in nix-secrets; the application itself remains unauthenticated behind that challenge.

An additional local Traefik on `crisuflix` provides Home IPv4 and ULA IPv6 routes for home assistant and jellyfin. The public VPS routes remain independent. Local Docker routes opt in with `traefik.instance=home_network`; bridge-networked services also join `traefik-home`. Local Traefik selects that network through its Docker provider default, avoiding a per-container network label that would alter traefik-kop's VPS backend selection. Only intended services should join this network because members can reach one another.

Local Traefik's ACME DNS checks use a dedicated DNS-over-TLS forwarder on its proxy bridge, avoiding UniFi ad blocking's port-53 redirection. The forwarder forces recursion for lego's propagation checks; Traefik skips direct authoritative checks and waits before checking the recursive resolver.

### Public users accessing \*.cri.su

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontFamily": "ui-sans-serif, system-ui, sans-serif", "primaryBorderColor": "#64748b", "lineColor": "#64748b"}}}%%
flowchart TB
  classDef public fill:#eff6ff,stroke:#2563eb,color:#172554,stroke-width:2px
  classDef dns fill:#f8fafc,stroke:#64748b,color:#334155,stroke-width:2px
  classDef auth fill:#fff7ed,stroke:#ea580c,color:#7c2d12,stroke-width:2px
  classDef data fill:#f5f3ff,stroke:#7c3aed,color:#2e1065,stroke-width:2px

  subgraph PublicVPS["☁️ <strong>vps</strong> - public edge"]
    direction TB
    EdgeTraefik["🚦 Traefik <br/> public reverse proxy"]
    PocketID["🔐 Pocket ID<br/>OIDC"]
    Redis[("🗄️ Redis<br/>Traefik dynamic config")]
  end

  subgraph PublicCrisuflix["🏠 <strong>crisuflix</strong> - home server"]
    direction TB
    Kop["🔁 traefik-kop<br/>kop.namespace=vps"]
    PublicContainers["📦 Public Docker containers"]
    PublicLocalServices["🧩 Host services<br/>static Traefik routes"]
  end


  PublicUsers["🧑<br/>Public users"] -->|resolve *.cri.su| HetznerDNS["🌐 Hetzner DNS<br/>*.cri.su --> vps public IP"] --> EdgeTraefik
  PublicContainers -->|labels: <code>kop.namespace=vps</code> + <code>traefik.enable=true</code>| Kop
  Kop -->|traefik-kop writes routes to redis| Redis
  EdgeTraefik -->|traefik reads redis provider| Redis
  PublicContainers -.->|application OIDC sign-in, where configured| PocketID
  EdgeTraefik -->|vps traefik proxies to Docker containers on crisuflix| PublicContainers
  EdgeTraefik -->|vps traefik proxies to systemd services on crisuflix| PublicLocalServices

  click Kop "https://github.com/jittering/traefik-kop" "Follow link"

  class PublicUsers,EdgeTraefik,PublicContainers,PublicLocalServices,Kop public
  class HetznerDNS dns
  class PocketID auth
  class Redis data
```

### Tailnet users accessing \*.vpn.cri.su

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontFamily": "ui-sans-serif, system-ui, sans-serif", "primaryBorderColor": "#64748b", "lineColor": "#64748b"}}}%%
flowchart TB
  classDef tailnet fill:#ecfdf5,stroke:#059669,color:#064e3b,stroke-width:2px
  classDef dns fill:#f8fafc,stroke:#64748b,color:#334155,stroke-width:2px
  classDef control fill:#fefce8,stroke:#ca8a04,color:#713f12,stroke-width:2px
  classDef data fill:#f5f3ff,stroke:#7c3aed,color:#2e1065,stroke-width:2px

  subgraph TailnetVPS["☁️ <strong>vps</strong>"]
    direction TB
    Headscale["🧭 Headscale<br/>control plane"]
    Dnsmasq["📛 dnsmasq<br/>*.vpn.cri.su --> 100.64.0.4"]
    EdgeTraefik["🚦 Traefik<br/>edge reverse proxy"]
    Redis[("🗄️ Redis<br/>Traefik dynamic config")]
  end

  subgraph TailnetCrisuflix["🏠 <strong>crisuflix</strong> - home server"]
    direction TB
    Kop["🔁 traefik-kop<br/>kop.namespace=vps"]
    PrivateContainers["🔒📦 Private Docker containers<br/>Host(service.vpn.cri.su)"]
  end

  TailnetUsers["🧑<br/>Tailnet users"] -->|Headscale split DNS for vpn.cri.su| Dnsmasq
  Dnsmasq -->|100.64.0.4| Tailnet["🕸️ Tailscale tailnet"]
  Headscale -. manages DNS and nodes .-> Tailnet
  Tailnet --> EdgeTraefik
  PrivateContainers -->|labels: <code>kop.namespace=vps</code> + private Host rule| Kop
  Kop -->|traefik-kop writes routes to redis| Redis
  EdgeTraefik -->|traefik reads redis provider| Redis
  EdgeTraefik -->|tailnet guard + optional per-router middleware; published backend ports| PrivateContainers

  click Kop "https://github.com/jittering/traefik-kop" "Follow link"

  class TailnetUsers,Tailnet,Dnsmasq,EdgeTraefik,PrivateContainers,Kop tailnet
  class Headscale control
  class Redis data
```

## Layout

| Path         | Purpose                            |
| ------------ | ---------------------------------- |
| `hosts/`     | Per-machine NixOS configs          |
| `modules/`   | Reusable NixOS modules             |
| `dots/`      | Userspace dotfiles                 |
| `pkgs/`      | Custom packages                    |
| `secrets/`   | Encrypted nix-secrets ciphertext   |
| `docs/`      | Long-form notes                    |
| `HANDOFF.md` | Current state, next actions        |

`modules/core/networking-variables.nix` contains only shared host identities and cross-host service contracts. `networkVars.hosts` holds stable hostnames, `networkVars.tailnetIPs` holds IP literals, and host-local service ports stay beside their service configs so each host evaluates independently.

## Secrets

Secrets use [nix-secrets](https://github.com/unnamed-systems/nix-secrets) and are encrypted to SSH host keys plus your user key. `modules/core/nix-secrets.nix` defines recipient aliases, adds the user as a default recipient, and sets common ownership and permission defaults.

Declarations live beside their consumers in host and service modules. Shared declarations and configuration live in focused modules such as `modules/restic-hetzner.nix` and are imported only by the consumers that use them. Each declaration names its host recipients explicitly; there is no central host registry.

Encrypted files are named `secrets/<name>.enc`. Decrypted files default to `/run/nix-secrets/secrets/`; custom paths are set in the declarations. Only encrypted files are copied to the Nix store.

Use the flake configuration for a host that declares the secret. `storagePath` defaults the CLI to `/home/llego/nixconfig/secrets`; pass `--storage` when using another checkout. The `--identity` flag supplies your user key to the CLI only; hosts continue to decrypt with their SSH host keys.

```bash
nix-secrets --flake .#crisuflix --identity ~/.ssh/id_ed25519 edit opencode-server-env
nix-secrets --flake .#crisuflix --identity ~/.ssh/id_ed25519 rekey opencode-server-env
```

After changing recipients, rekey each affected secret through a host configuration that declares it. Shared declarations must use the same recipient set in every importing host.

## Nixpkgs Policy

`nixpkgs` follows `nixos-unstable` by default. Use `pkgs-stable` for explicit stable package or service overrides. `rpi5` is the exception: it is built from `nixpkgs-stable` for safer remote Raspberry Pi updates.

## Custom Packages

Packages in `pkgs/` are standalone flakes with `inputs.nixpkgs.follows = "nixpkgs"`.

`pkgs/album-downloader` exposes both the cheap `album-downloader` shell wrapper and the expensive `bandsnatch` Rust package. `bandsnatch` keeps its own pinned dependency graph so root `nixpkgs` updates do not churn its store path. If that package flake changes, prime `llego.cachix.org` from inside the package flake before rebuilding clean hosts:

```bash
cd pkgs/album-downloader
nix build .#bandsnatch
cachix push llego ./result
```
