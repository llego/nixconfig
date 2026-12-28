# HANDOFF

Last updated: 2026-12-28 11:22 UTC

## Current State

### Nix-secrets Migration

Code changes are committed through `9c56f79`; the recipient refactor, rekeyed
ciphertexts, and this handoff update are staged.
Thirty secrets use module-native declarations and encrypted `.enc` files in
`secrets/`. Crisuflix `xyxiz1a…` has 12 and VPS `85vk82dc…` has 18; laptop has 6
and rpi5 has 2. Crisuflix and VPS are verified with default symlinks, and
previous generations remain available for rollback. VPS now uses the simplified
two-entry identityPaths, with all 18 links, content, services, routes, and
read-only restic access verified. Laptop boot generation
`waqv5zby…` (138) is installed as the default, but running generation
`6aq48dik…` (137) and uptime are unchanged pending reboot.

The recipient refactor is staged: `defaultRecipients = [ "user" "allHosts" ]`,
no per-secret lists, and all 30 ciphertexts rekeyed with unchanged plaintext.
Every host and the user key can now decrypt every secret, enlarging the blast
radius of any compromise. Crisuflix host-key checks passed; other hosts await
deployment verification.

All newline and symlink overrides are removed. The locked `nix-secrets` 0.13.1
`decrypt_stream` bug preserves trailing newlines. [Issue #66][issue-66] now has
a maintainer fix, [`dddeff5`][fix-66], which removes the unconditional copy. It
still needs validation against the 27 LF-ending secrets before upgrading.

[issue-66]: https://github.com/unnamed-systems/nix-secrets/issues/66
[fix-66]: https://github.com/unnamed-systems/nix-secrets/commit/dddeff54f106ba6f5be2ae23f2064e397e2a66f4

#### Top 3 Next Actions

- Review and commit the recipient refactor and condensed deployment record.
- Validate the maintainer’s `dddeff5` fix against the 27 LF-ending secrets
  before upgrading `nix-secrets`.
- Reboot laptop into generation 138 (`waqv5zby…`) and verify its six symlinked
  secrets and services, then build and roll out rpi5 with reboot and consumer
  tests, and review any remaining unused consumers.

Blockers: Actual newline trimming awaits validation of the maintainer’s `dddeff5`
fix. Other-host recipient verification awaits deployment. Laptop awaits reboot
into `waqv5zby…`; rpi5 awaits build and deployment. Unused-secret declarations, ciphertext, and
runtime-link cleanup are complete. No plaintext secrets were added to tracked
files; only encrypted `.enc` ciphertext was added.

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
unhealthy or starting, and no units are failed. The ZFS soak continues. Rpi5
and laptop have not been deployed with this refactor. No secrets were added to
tracked files.

#### Top 3 Next Actions

- After approval, deploy and verify rpi5 and laptop when convenient.
- Decide whether to remove any existing Hermes runtime state, user, and group
  from crisuflix; the repository commit did not delete live data.

### Crisuflix Root Space Cleanup

The ZFS migration and configuration activation completed in the
`crisuflix-docker-engine-zfs` worktree. The checksum dry-run reported no
differences. `illby/transient/docker-engine` is mounted at `/var/lib/docker`
with lz4, 128K records, atime off, xattr=sa, POSIX ACLs, case-sensitive names,
and dedup off. It has no snapshots.

Generation 255 initially failed cold boot because `var-lib-docker.mount` used
`mount(8)` on a non-legacy ZFS dataset. The configuration was corrected with
`options = [ "zfsutil" "X-mount.mkdir" ]`. Generation 256 (`iwyax45…`) and
Generation 257 (`9jff8ax…`) subsequently passed activation and cold reboots.
Their logs show `Mounted /var/lib/docker`.

All 57 saved containers are running, no systemd units are failed, and every
direct Docker socket inode matches the host. OpenCloud, the podcast feed, and
Jellyfin return 200, 200, and 302. `immich_db_dumper` initially raced PostgreSQL
and returned 503. Its Compose service now uses
`depends_on.database.condition: service_healthy`; Compose waited for PostgreSQL
to become healthy before starting the dumper. PostgreSQL was also recreated due
to its configuration hash, but the existing data directory was reused and the
new backup succeeded. The dumper is now healthy.

The original 57G ext4 rollback copy at `/var/lib/docker.pre-zfs` was deleted
early with user approval at 2026-12-22 18:40 UTC after seven hours of stable
operation. Root is now about 68G used and 149G available (32%). The active ZFS
dataset uses 42G with a 1.43x compression ratio. No Docker-data rollback copy
remains.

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
