# HANDOFF

Last updated: 2026-12-26 21:41 UTC

## Current State

### Agenix to nix-secrets Migration and Homelable Removal (Unused Secret Removal In Progress; Trimming Bug Pending)

Code changes are committed through `1a5ca9f`; this handoff update is staged.
Thirty remaining secrets use armored `.enc` ciphertext in `nixconfig/secrets`; the agenix input, module,
`secrets.nix`, central registry, and custom `hosts` field are removed.
Declarations now live beside consumers in host/service modules or in focused
shared modules. `modules/core/nix-secrets.nix` defines recipient aliases,
`defaultRecipients = [ "user" ]`, and common ownership and permission defaults.
`modules/cli-apps.nix` owns the MCP declarations and shell environment consumer,
and limits Git signing to `crisuflix` and `laptop`. `modules/downloaders.nix`
owns `bandcamp-cookie` and is imported by both hosts, which also installs the
downloader packages on crisuflix.
`modules/restic-hetzner.nix` owns the shared restic secret declarations and
common backup settings, imported only by `restic-backup.nix` and `pocketid.nix`.

Unused-secret removal is staged after the repository audit and your confirmation
that external/manual consumers are unrelated. Deleting three declarations and
ciphertexts leaves 30 unique secrets: crisuflix 12, VPS 18, laptop 6, and rpi5 2.
Builds passed for crisuflix `xyxiz1a…` and VPS `s9p8hp4…`; deployment and custom
Storj-link cleanup are pending.

Crisuflix active generation `7rci1xn…` matches the tree through `55914c5`.
Previous generation `ffc12l1…` and original generation `9jff8ax…` remain
available for rollback. Its active manifest contains 14 secrets with trimming
and symlinks enabled, the username-based storagePath, and host plus user
identities.

VPS is deployed on generation `lzh8dc0…` from commits through `12ed21f`. The
switch and dependent service restarts completed successfully. Previous
generation `9ppkawvs…` and original generation `kyx58x7…` remain available for
rollback. VPS has not been deployed for the latest user-path commit `55914c5`.

Homelable was removed from the repository: its OpenCode MCP entry, API-key
declaration and ciphertext, shell and systemd credential wiring, and
`br-homelable` firewall rule are gone. The external Docker stack and data under
`/mnt/illby/docker` were intentionally left untouched; no matching containers
or networks are present.

All `trimTrailingNewline` and `isSymlink` overrides are removed and defaults are
true. The locked `nix-secrets` 0.13.1 `decrypt_stream` bug currently preserves
trailing newlines, so deployments remain byte-identical rather than trimmed.
Crisuflix and VPS now use symlinks; laptop and rpi5 still need that rollout.
VPS also needs the latest user-path commit. Ciphertext storage remains in this
repository as requested.

Validation passed:

- Every original agenix plaintext was compared byte-for-byte with its migrated
  ciphertext before the `.age` files were removed.
- Final `crisuflix`/`vps` manifests contain 12 and 18 secrets after the unused
  removals. Laptop and rpi5 remain at 6 and 2, for 30 unique secrets total. All
  remaining names, paths, ownership, modes, recipients, and compatibility settings
  are unchanged.
- Recipient changes remove `vps` and `rpi5` from `ha-mcp-token`,
  `git-signing-key`, and `bandcamp-cookie`. Each was rekeyed and verified
  plaintext-identical. Crisuflix Git configuration is unchanged; VPS Git signing
  configuration was removed with the secret scope.
- OpenCode JSON parses, its only loaded MCP credential is `ha-mcp-token`, shell
  initialization retains only `HA_MCP_TOKEN`, and firewall interfaces are limited
  to `br0` and `tailscale0`.
- All 14 crisuflix secrets are symlinks with valid ramfs targets, expected target
  owner/group/mode, and byte-for-byte ciphertext content. OpenCode returns HTTP 200,
  the Git key matches `allowed_signers`, all six restic timers exist, Tailscale is
  `100.64.10.1`, and UPS status is `OL`.
- No units are failed, 54 containers are running with none unhealthy or starting,
  and IPv4/IPv6 firewall rules contain no Homelable entries. Previous generation
  `ffc12l1…` is available for rollback. Verification was read-only; no services
  were restarted during this check.
- Legacy `/run/agenix` and its `/run/agenix.d` tmpfs mount were removed after
  verification; the active `nix-secrets` runtime is independent and remains healthy.
- All 19 VPS secrets are symlinks with valid ramfs targets, expected target
  owner/group/mode, and byte-for-byte decrypted content. Critical services are
  active, routes return the expected responses, the Pocket ID restic timer exists,
  Tailscale is `100.64.0.4`, and no units are failed. Headscale and Headplane
  start cleanly after the fix.
- Commit `366f804` removed the remaining 27 newline overrides and deployed only
  VPS. All 19 deployed secrets retain their original bytes and metadata; routes
  and services are healthy, and previous generation `0fhsl0h…` remains available.
- Commit `12ed21f` removed all 33 symlink overrides and deployed VPS generation
  `lzh8dc0…`. All 19 links and targets verified with original content; dependent
  services restarted successfully, routes are healthy, and a read-only restic
  repository check passed. Previous generation `9ppkawvs…` remains available.
- Commit `55914c5` added username-based CLI paths and deployed crisuflix generation
  `7rci1xn…`; all 14 links and a read-only restic repository check passed.
- The VPS legacy `/run/agenix` symlink and `/run/agenix.d` tmpfs mount were removed
  after approval; the independent `nix-secrets` runtime and all services remain healthy.
- Full evaluated `services.restic.backups` configurations are byte-for-byte
  unchanged after consolidating common settings in `modules/restic-hetzner.nix`.
- All modified Nix files parse and all 30 ciphertext headers are valid. Builds
  passed for crisuflix `xyxiz1a…` and VPS `s9p8hp4…`. Previous generations
  `7rci1xn…` and `lzh8dc0…` remain active until the removal rollout; laptop and
  rpi5 were not built for this edit.

#### Top 3 Next Actions

- Commit the unused-secret removal, then dry-activate and deploy VPS followed by
  crisuflix from a separate terminal. Verify 18 and 12 secrets respectively.
- After verification and separate approval, remove the stale custom link
  `/var/lib/restic/storj-s3-credentials`; default-path links disappear during
  atomic activation. Keep previous generations for rollback.
- Track the upstream `decrypt_stream` trimming fix, then roll out `55914c5` to
  VPS and default symlinks to laptop and rpi5 with reboot tests.

Blockers: Actual newline trimming is blocked by the locked upstream bug; the
unused-secret deployments and custom Storj-link cleanup are pending. VPS also
awaits `55914c5`, and laptop/rpi5 await the symlink rollout. The external Homelable Docker stack and data remain intentionally
untouched. No plaintext secrets were added to tracked files; only encrypted
`.enc` ciphertext was added.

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
