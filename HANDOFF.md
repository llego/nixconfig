# HANDOFF

Last updated: 2026-12-22 09:59 UTC

## Current State

### RPi5 Lean Core Profile

Implemented and built a plain-import minimal core profile. `rpi5` uses
`modules/core`; laptop, VPS, and crisuflix directly import that
baseline, `modules/hjem.nix`, and `modules/cli-basic.nix`. The redundant
`full.nix` wrapper was removed, and `hjem.nix` moved from `modules/core/` to
`modules/` without breaking its flake-input or absolute `dots` paths. Git,
GnuPG, `nh`, and FLAKE settings live in `cli-basic.nix`, which `rpi5` does not
import. The kiosk drops workstation-oriented configuration and ModemManager,
and removes redundant `cage` from system packages. Beszel, cron, serial recovery,
SD-image support, Tailscale SSH, boot settings, locale, binary caches, and the
secrets registry remain unchanged. Automatic `nh-clean` is removed, so kiosk
garbage collection is manual unless native `nix.gc` is added later.

Full-profile snapshots, package sets, and unit-name sets match on laptop, VPS,
and crisuflix, whose top-level out-paths match their original pre-refactor
values. Deployed the lean `rpi5` build as generation 16 on December 22:
`/nix/store/clj1js0jqfg22iyxv80b7iz3jsfdwsw5-nixos-system-rpi5-26.05.20261218.048a61b`.
The active closure is 6,513,954,320 bytes across 1062 paths, saving 129,078,752
bytes (123.10 MiB, 1.94%) and 53 store paths. Cage, Beszel, cron, serial recovery,
OpenSSH, and Tailscale SSH are active; ModemManager, Hjem, `nh-clean`, and GnuPG
agent units are absent, and no units are failed. Rollback generation 15 remains
intact. The user confirmed the cursor was gone and touch worked after both the
reboot and a manual display off/on cycle. Rebasing and merging into `main`
completed on December 22, preserving the Crisuflix ZFS migration and soak notes.

#### Top 3 Next Actions

- Keep generation 15 available until the lean generation is stable across several
  scheduled reboots.
- Monitor the next scheduled display cycle, nightly reboot, and closure size.
- Evaluate any further footprint reduction separately with compatibility and
  rollback tests.

Blockers: Longer-term monitoring is pending. No secrets were added to tracked files.

### Crisuflix Root Space Cleanup

Emptied `/home/llego/.local/share/Trash`, reclaiming about 21G. After confirming
all 57 containers were running, ran `sudo docker system prune -a -f` without
`--volumes`. Docker reported 62.47GB reclaimed: images dropped from 106 to 58,
and all 409 build-cache objects were removed. All 57 containers, 47 volumes,
and 34 networks remain. `/var/lib/docker` settled from 116G to 58G after
containerd cleanup completed.

Immediately before the prune, root had 175G used and 41G available (82%).
It currently has about 125G used and 92G available (58%). The Nix store grew
by roughly 8G during this session, offsetting some of the savings.
`immich_db_dumper` was unhealthy before migration; its post-restart health is
still being observed.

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
`916zjq…` generation, the configuration was corrected with `options = [
"zfsutil" "X-mount.mkdir" ]`. Generation 256 (`iwyax45…`) then passed both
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

### RPi5 Touch Kiosk Cursor

Implemented and deployed targeted udev rules in `hosts/rpi5/default.nix` to
remove Cage's phantom pointer capabilities while preserving touch and HDMI-CEC
keyboard input. The rules cover both parent input nodes and child event nodes,
clear pointer tags on `vc4-hdmi-*`, and ignore only the `wch.cn TouchScreen`
interface explicitly tagged as a mouse. Nix build/evaluation, `udevadm verify`,
and simulated tests against the real device nodes passed.

Rebooted into `26.05.20261218.048a61b`, which also applied the approved routine
stable updates. After reboot, `libinput list-devices` showed event1 as touch,
the power button and both HDMI devices as keyboards only, no pointer-capable
devices, and no failed systemd units. The user confirmed the cursor was gone
and touch worked both after reboot and after a manual HDMI off/on cycle.
Physical CEC remote input was not separately tested.

#### Top 3 Next Actions

- Optionally confirm a physical CEC remote if that input is used.
- Monitor the next scheduled display cycle and nightly reboot for regressions.
- Revalidate pointer capabilities if the touchscreen or HDMI hardware changes.

Blockers: None for the requested cursor/touch fix. Physical CEC remote input
was not separately tested. No secrets were added to tracked files.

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
full read; no parent snapshot was expected because the source path changed.

The December 21 scheduled run confirmed the new backup chain: it used parent
`1f3d8548`, created incremental snapshot `a4d3d8a2`, and added 15.915 MiB. After
user approval, all 37 snapshots under the old path were forgotten using
explicit IDs and the repository was pruned. Prune removed 102.472 MiB and left
146.181 MiB unused (4.68%, within the default 5% tolerance). All 13 new-path
snapshots were preserved, no old-path snapshots remain, and `restic check`
reported no errors. No secrets were added to tracked files.

#### Top 3 Next Actions

- Exercise OpenCloud login, uploads and thumbnails to sanity-check HDD latency.
- Monitor the next scheduled opencloud-hetzner run and confirm retention applies
  only to new-path snapshots.
- Review Hetzner Object Storage metrics to confirm the reported reclamation.

Blockers: None for OpenCloud. Pre-move restic history was intentionally removed
with user approval.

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
- Verify private DNS and HTTPS after future Headscale updates.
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
