# HANDOFF

Last updated: 2026-12-21 14:57 UTC

## Current State

### Headplane Pocket ID SSO

Implemented and deployed from the `headplane-pocket-id-sso` worktree in commit
`734234e`. Explicitly enabled `services.headplane.settings.oidc.enabled` so
Headplane uses Pocket ID SSO instead of falling back to API-key login after the
NixOS module changed its default. Also removed the redundant Headscale 0.29.8
package override; pinned nixpkgs provides the identical package derivation.
API-key login remains enabled temporarily as a recovery fallback.

Dry activation showed only a `headplane.service` restart, and the closure
comparison reported no package version or significant size changes. Headscale
and Headplane are active, the Headscale health endpoint returns 200, and
Headplane connected to Headscale 0.29.8 and synced seven nodes, confirming the
existing backend API key is valid.

The login page now links to `/admin/oidc/start`. It redirects to Pocket ID's
`/authorize` endpoint with the expected client ID, Headplane callback and S256
PKCE; Pocket ID accepted the request and returned its interaction/login page
with HTTP 200. The complete authenticated browser login remains unverified. No
secrets were added to tracked files.

#### Top 3 Next Actions

- Complete Pocket ID login through `https://headplane.vpn.cri.su` and confirm
  the Headplane node list loads.
- After SSO works, decide whether to disable API-key login with
  `disable_api_key_login = true`.
- Merge the `headplane-pocket-id-sso` branch and remove the worktree when it is
  no longer needed.

Blockers: Only the interactive browser login confirmation is pending. No
secrets were added to tracked files.

### VPS SSH Tailnet Only

Restricted `vps` SSH to the tailnet: removed blanket TCP/22 from
`hosts/vps/ddns.nix`, disabled `services.openssh.openFirewall`, and allowed
port 22 only on `tailscale0`. Deployed to the VPS over
`vps.tailnet.cri.su`; verified that public SSH times out while tailnet SSH and
HTTPS work. Updated the VPS deploy targets in `AGENTS.md`, the laptop SSH
shortcut to `llego@vps.tailnet.cri.su`, and documented the tailnet-only SSH
rule in `README.md`.

#### Top 3 Next Actions

- Rebuild `laptop` to apply the updated SSH shortcut.
- Optionally block inbound TCP/22 in the VPS provider firewall for extra
  defense-in-depth (keep TCP/80, TCP/443, and UDP/41641 open).
- Consider rotating the VPS SSH host/auth keys to post-quantum
  `mldsa44-ed25519` keys.

Blockers: Laptop rebuild not run per user request; public SSH from outside the
tailnet is now blocked. No secrets were added to tracked files.

### Public Book Analysis Demo

Released Book Analysis `v0.3.0` and deployed a separate demo stack on
`crisuflix` at `/mnt/illby/docker/stacks/grimmory-demo`, with data under
`/mnt/illby/docker/data/grimmory-demo`. The stack runs its own MariaDB 11.4.5,
Grimmory `v3.5.1`, and analysis image `0.3.0`. Grimmory is tailnet-only at
`100.64.10.1:6061`; the analysis backend is `100.64.10.1:8457`.

The demo library has 20 Project Gutenberg EPUBs (7 English, 7 Swedish, 6
Finnish). All 20 analyzed successfully with no failures. The public route is
`https://book-analysis-demo.cri.su`, published through traefik-kop and protected
by a Cloudflare Turnstile challenge using the `captcha-protect` Traefik plugin
`v1.16.0`. The Turnstile secret is an agenix secret on the VPS; no plaintext
secret was added to tracked files.

Production Book Analysis was not deployed or changed. It remains on `latest`,
so Watchtower may upgrade it to `0.3.0` on the next weekly run.

#### Top 3 Next Actions

- Confirm the Turnstile challenge and demo UI in a regular browser.
- Decide whether the public demo should stay unauthenticated behind Turnstile
  or receive additional access restrictions.
- Monitor the production analysis upgrade if Watchtower applies it.

Blockers: None for the demo.

### OpenCloud Appstorage Move

Moved OpenCloud app data (37.3G, 6129 files) from `illby/appstorage/opencloud`
to the new `veckjarvi/opencloud` dataset to relieve the smaller SSD pool. The
new dataset inherits xattr=sa, acltype=posix, lz4 and 128K recordsize, and is
covered by Sanoid's recursive `veckjarvi` policy. The service was already
stopped; data was replicated with a fresh ZFS snapshot plus send/recv, verified
by an rsync checksum dry-run with no differences, then the old dataset was
destroyed. Compose bind sources now point at `/mnt/veckjarvi/opencloud` while
container-internal paths remain unchanged, so the app environment needed no
edits. The restic `opencloud-hetzner` path was updated and crisuflix rebuilt.
`status.php` is healthy, local port 9200 and `https://cloud.cri.su` return 200,
and a container read/write check passed. The first restic run against the new
path completed successfully, creating snapshot `6a117532` (37.353 GiB) after a
full read; no parent snapshot was expected because the source path changed. No
secrets were added to tracked files.

#### Top 3 Next Actions

- Confirm the next scheduled opencloud-hetzner run uses the new snapshot as
  parent and is incremental.
- Exercise OpenCloud login, uploads and thumbnails to sanity-check HDD latency.
- Decide whether to forget the 37 pre-move restic snapshots recorded under the
  old path or keep them as history.

Blockers: None for OpenCloud.

### Private Tailnet Connectivity

Deployed Headscale 0.29.8 on the VPS to fix the mixed-client capability-version
bug: Pixel 10 uses Tailscale 1.106.3, while the VPS, laptop, and crisuflix use
1.104.6. With Headscale 0.29.7, discovery pings worked but encrypted TSMP/ICMP
and direct HTTPS timed out; public DNS fallback produced the intended 403.
After the upgrade, TSMP and ICMP to the Pixel work, and the user confirmed
Gotify in the browser and Radarr in nzb360 both work. Headscale and dependent
services are active, the public health endpoint returns 200, private DNS and
HTTPS work, and public access remains 403. No Headscale warnings after restart.

Temporarily pinned `services.headscale.package` to 0.29.8 in
`hosts/vps/headscale.nix` without updating the full nixpkgs input. The package
build and its packaged tests passed, the VPS system build and config test
passed, and the deployed closure differs only in Headscale. A consistent,
integrity-checked SQLite backup is at
`/var/lib/headscale/db.sqlite.pre-0.29.8-20261205T145020Z.bak` on the VPS,
mode 0600, owned by headscale. No secrets were added to tracked files.

#### Top 3 Next Actions

- Monitor the Pixel's private-service access across Wi-Fi and mobile transitions.
- Merge the `headplane-pocket-id-sso` branch to retain the deployed override
  removal.
- Continue the Yle podcast monitoring and recovery checks noted below.

Blockers: None for private tailnet connectivity.

### Private Yle Podcast

Deployed incremental state/feed publication after each episode, and validate new
or untracked audio with full FFmpeg decode plus a duration check (1% or five
seconds tolerance) before publishing. Existing tracked audio is not revalidated
or downloaded again. Added systemd OnFailure Gotify notification with a dedicated
`yle-podcast` application and agenix-encrypted token for crisuflix and user. A
manual notifier test returned HTTP 200 (the resulting failure-titled message was
intentional); the deployed manual sync succeeded and the feed returned 200.
Eight unit tests passed, including interrupted sync and invalid audio; one real
episode passed full decode and duration validation. The actual OnFailure trigger
and next newly downloaded episode remain untested end-to-end. No plaintext
secrets were added to tracked files.

Initial sync completed successfully with eight episodes. AntennaPod initially
received 403 for the HTTPS hostname; reconnecting Tailscale on Android resolved
the issue and the user confirmed it worked. Added the Yle series cover and
episode thumbnails to the RSS and iTunes image elements; the deployed manual sync
completed successfully without redownloading audio. HTTPS feed has eight episodes
with eight image tags, and the series and a representative episode image returned
HTTP 200 from Yle. Artwork is referenced from Yle's public CDN, not stored locally;
the user's AntennaPod artwork display remains to be confirmed. Five unit tests
passed. No secrets added to tracked files.

Created ZFS dataset `illby/appstorage/yle-podcast` owned by apps and deployed
`pkgs/yle-podcast` with a six-hour sync timer and a dedicated tailnet-bound nginx
on crisuflix; VPS Traefik route is `https://podcast.vpn.cri.su/feed.xml`. Yle
metadata discovery returned eight Sällskapet episodes. A real 10-second test
download was successfully extracted as AAC/M4A. Feed and state are atomic,
published audio is removed two calendar months after publication, and undated
items are retained. Nginx is active, the private route returns 200, and public
IPv6 returned 403.
FFmpeg logged packet corruption at stream startup; one affected extracted episode
decoded end-to-end with `-xerror` and its 3481.664-second duration matched Yle's
3482-second metadata. Other episodes have not been individually decoded.
HTTP startup's default-log permission alert was fixed by starting nginx with
`-e stderr` and redeployed; its fresh startup was clean and a tailnet audio byte
range returned 206. Initial full-quality download was stopped and the temporary file removed;
subsequent downloads use 288p intermediates. Sanoid snapshots may retain old
audio after deletion. No secrets were added to tracked files.

#### Top 3 Next Actions

- Confirm the test Gotify notification arrived and monitor the next real sync.
- Verify validation and incremental publication on the next new episode; test a real failure-to-notification path when practical.
- Verify recovery after reboot and check storage usage/snapshot retention.

Blockers: Actual OnFailure delivery and validation of a newly downloaded episode remain unverified end-to-end.
