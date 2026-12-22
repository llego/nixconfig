# HANDOFF

Last updated: 2026-12-22 11:08 UTC

## Current State

### Networking Port Refactor

Committed the Hermes removal as `8bb179c` (`Remove Hermes configuration`).
The disabled agent module, Signal/Oura services, Crisuflix group membership,
and Signal port option were removed. Existing runtime data on crisuflix was
not deleted.

The networking refactor moves the 17 remaining host-local port
options into their respective host or module configs. It retains only four
cross-host service ports in `networking-variables.nix`: ESPHome, OpenCode, Yle
Podcast, and Home Assistant. Same-host consumers use canonical NixOS service
options where available. Hostnames and IP literals are separated into `hosts`
and `tailnetIPs`, and the rpi5 kiosk uses both shared values for its Home
Assistant URL. All four host toplevels evaluated independently during the
refactor; VPS and laptop dry-runs passed, and value checks confirmed the ports.

Deployed VPS generation `kyx58x7…` with `nixos-rebuild switch`. Verified the
active generation, service units (Gotify via `gotify-server.service`), expected
listeners, Redis firewall rule and connectivity, generated Traefik backend URLs,
local HTTP backends, and public/tailnet routes. No units are failed.

Rebuilt crisuflix for the port refactor; the generation initially remained
`iwyax45…`, with no Docker restart. After confirming that Home Assistant and
`upsmon` consume NUT only over loopback, removed the global TCP/3493 firewall
opening and deployed generation `9jff8ax…`; only `firewall.service` reloaded.
Verified `upsc` returns `OL`, Home Assistant's NUT entities are live (`Online`,
battery `100`, load `17`), the `upsmon` connection remains established, and no
IPv4/IPv6 global NUT rule remains. All 57 containers are running with none
unhealthy or starting, the ZFS Docker mount and old copy are preserved, and no
units are failed. The ZFS soak continues. Rpi5 and laptop have not been deployed
with this refactor. No secrets were added to tracked files.

#### Top 3 Next Actions

- After approval, deploy and verify rpi5 and laptop when convenient.
- Decide whether to remove any existing Hermes runtime state, user, and group
  from crisuflix; the repository commit did not delete live data.
- Monitor the ZFS soak through 2026-12-24 09:47 UTC; remove the old ext4 copy
  only afterward and with separate approval.

Blockers: The ZFS soak continues through 2026-12-24 09:47 UTC, and deletion of
the old ext4 copy still requires separate approval. No secrets were added to
tracked files.

### Crisuflix Root Space Cleanup

The ZFS migration and configuration activation completed in the
`crisuflix-docker-engine-zfs` worktree. The checksum dry-run reported no
differences. `illby/transient/docker-engine` is now mounted at `/var/lib/docker`
with lz4, 128K records, atime off, xattr=sa, POSIX ACLs, case-sensitive names,
and dedup off. It has no snapshots. The original data is preserved at
`/var/lib/docker.pre-zfs` (57G); the compressed ZFS copy currently uses 42G.
Root remains at about 125G used and 92G available until the old copy is removed.

All 57 saved containers are running, and the container, volume, and network
inventories match exactly. Docker has the expected `RequiresMountsFor` dependency
and no systemd units are failed. OpenCloud and the podcast feed returned 200;
Jellyfin returned 302. The empty staging mountpoint was removed.

Generation 255 initially failed cold boot because `var-lib-docker.mount` used
`mount(8)` on a non-legacy ZFS dataset. After falling back to the older
`916zjq…` generation, the configuration was corrected with `options = [ "zfsutil" "X-mount.mkdir" ]`. Generation 256 (`iwyax45…`) then passed both
activation and a cold reboot. Its boot log shows `Mounted /var/lib/docker`.

At the latest post-reboot check, all 57 saved containers were running, no
systemd units were failed, and every direct Docker socket inode matched the
host. OpenCloud and the podcast feed returned 200; Jellyfin returned 302.
There were 30 healthy containers and no unhealthy containers. The exact
`immich_db_dumper` health command was also run manually and returned 0, and its
latest database backup succeeded. The dataset's compression ratio is 1.43x.

The 48-hour soak started at 2026-12-22 09:47 UTC and is scheduled to end at
2026-12-24 09:47 UTC, provided no new issues appear. The old ext4 copy remains
preserved throughout the soak.

#### Top 3 Next Actions

- Monitor the soak through 2026-12-24 09:47 UTC, including Sanoid, restic, and Docker performance on ZFS.
- Confirm Docker's own `immich_db_dumper` health status changes from starting to healthy at its next interval.
- After the soak and separate approval, remove `/var/lib/docker.pre-zfs` to release the remaining 57G on root.

Blockers: The soak is in progress. Deletion of the old ext4 copy requires
separate approval. No secrets were added to tracked files.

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
