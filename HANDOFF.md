# HANDOFF

Last updated: 2027-01-02 12:29 UTC

## VPS tailnet TCP

Headscale `peer-mtu-enable` alone failed the Pixel browser test. Reverted
the experiment and replaced the Pixel-only workaround with a VPS-wide
1100 MSS cap on outbound Tailscale SYNs and SYN-ACKs. Verified one rule
per IP family after reload and traffic on both counters. Private DNS uses
IPv4; NZBGet returned 200 and Headplane redirected to login. Forced IPv6
reached Traefik's IPv4-only allowlist (403). No blockers or secrets added.

Next: confirm both sites in a fresh Pixel browser session, compare the
path MTU off roaming, and revisit the cap when Android supports discovery.

## Home Assistant Frigate Notification Reorganization

### Current State

- Completed the single cutover to two event-normalization automations
  (`Frigate – Händelser – Dörrklockan/Terrassen`), three channel functions
  (`Frigate – TV – Aviseringar`, `Frigate – Nest – Aviseringar`, and
  `Frigate – Telefon – Dörrklocka`), and
  `Frigate – Kiosk – Livekamera`. All six are on with logical entity IDs,
  descriptions, and categories; `Google Nest` was added as a category.
- TV delivery now requires `media_player.is_on`; Nest fallback requires
  `media_player.is_off`. Unknown/unavailable TV state therefore suppresses
  both. Phone delivery remains independent.
- The four replaced notification automations and the obsolete shared
  Terrassen cooldown helper were removed on 29 December after reference
  checks. Ten config/registry backups were verified readable before deletion
  and remain readable afterward. The Terrassen GIF blueprint had been
  manually turned off on 20 December; it was enabled after an isolated test
  on 29 December and remains on; its cooldown history was preserved through
  the later GenAI-only change. Existing utility entity IDs were retained to
  avoid consumer breakage; aliases, descriptions, and categories were updated,
  with logic changes documented below.
- Nest retains its independent Terrassen AI cooldown and event-ID helpers;
  the existing 30-minute duration is preserved. The former phone AI helpers
  are retained but unused after the GenAI-only migration. The doorbell
  timestamp helper has one writer and was restored to
  `2026-12-29 09:57:48` after tests.
- Verification passed: 49 template renders, positive/negative custom-event
  trigger tests, normalizer action tests including fresh/expired doorbell
  gates, and blocked-path traces on the enabled routers. No delivery actions
  occurred during blocked-path tests, and no new Frigate errors were found.
- Legacy removal was verified: all four automations and the shared helper
  return not-found, no HA file references remain, all replacements are on
  with valid configs, and the separate object-detection helper is preserved.
- A live Terrassen AI test at 15:09:31 local produced exactly one Nest
  `tts.cloud_say` and one Pixel 10 notification; TV stopped at its TV-on
  condition. Test helper/cooldown state was restored at 15:10:18. The user
  subsequently confirmed hearing Nest and receiving the Pixel 10 notification.
- At 15:21:18, a TV-on Terrassen AI test invoked `tv_assist.notify` on
  `box_r_4k_plus` with a working snapshot, live stream, and spoken test
  message. Nest and phone were blocked, the phone guard was restored, and the
  user confirmed the TV card/TTS and Nest silence.
- At 15:17:18, an isolated temporary automation running the GIF blueprint's
  initial logic sent `TEST GIF: Person detected - Terrassen` to Pixel 10 with
  a verified HTTP 200 `event_preview.gif`. The temporary automation was
  deleted, and the real blueprint was enabled with its config hash and
  `last_triggered` unchanged. The user confirmed receiving the GIF; a real
  `frigate/reviews` delivery still needs verification.
- The Nest router was changed from `single` to `queued` with `max: 3` after a
  real `failed_single` drop; triggers, conditions, and actions are unchanged
  (config hash `11f71ee7e98f6f25`). At 16:29:21, two overlapping test events
  produced TEST 1 followed by TEST 2: the second script started at
  16:29:35.690, immediately after the first finished at 16:29:35.684. Both
  finished without `failed_single`; TV stayed blocked, and the phone router
  and all helper states were restored. The user subsequently confirmed
  receiving both tests in order.
- Terrassen phone delivery is now GenAI-GIF-only. The blueprint uses
  `master_condition` for `genai-event` and `final_update: false` (hash
  `6eebbbf18f6886e6`); an ordinary test was blocked while a GenAI test sent
  `TEST GenAI GIF` with a verified HTTP 200 event GIF at 16:36:23. The user
  confirmed receiving it. The doorbell phone automation is now
  `Frigate – Telefon – Dörrklocka` (`automation.frigate_phone_doorbell`,
  hash `0a431526d7162fe3`): Pixel 10 is unconditional, while Pixel 7 is
  inside the existing both-away `if` and reads `Någon ringer på dörren.`.
  Snapshot URLs remain absolute HTTPS and returned HTTP 200 `image/jpeg`.
  Because the HTTPS dashboard link opened a browser, both phones now use
  `homeassistant://navigate/lovelace-wallmount/default_view#frigate-dorrklockan`;
  the stable Home view and doorbell card anchor were verified. At 16:46:26,
  a test invoked Pixel 10 with the app deep link and no Pixel 7; tap
  confirmation is pending. The automation also accepts `dorrklockan_ai` and
  uses a shared message variable plus tag/group `dorrklockan` and
  `alert_once`, so GenAI text replaces the press notification. Its mode is
  `queued`, `max: 3`, after the first overlapping update was dropped by
  `single`. At 16:49:29 and 16:49:30, press and GenAI actions shared the same
  tag/group; no Pixel 7 action occurred and no new `failed_single` was logged.
  Confirmation that the visible notification was replaced rather than
  duplicated is pending. TV, Nest, and kiosk were restored. Temporary test
  automation was deleted, the real blueprint remains on with unchanged
  cooldown history, and the unused phone AI helpers were retained for
  rollback. A real `frigate/reviews` delivery remains to be verified.
- Doorbell notifications now have three stages: immediate camera-proxy image,
  a `snapshot_ready` update two seconds after the press, and the GenAI update.
  The event normalizer (hash `4162c934a9b35483`) captures
  `/config/www/dorrklockan_latest.jpg` and publishes a cache-busted `/local/`
  URL; the phone automation (hash above) reuses that URL for snapshot and
  GenAI updates. Only the phone listens for `snapshot_ready`, so TV, Nest, and
  kiosk get no duplicate press. The full test took 2047 ms: immediate action at
  17:10:26.125, snapshot action at 17:10:28.140, and GenAI action at
  17:10:28.344, all with the same tag/group and snapshot URL. The file mtime
  was 17:10:28.138. The button timestamp was restored to 16:55:41, routers
  are on, and the snapshot helper points to the latest capture. Physical
  confirmation of the two-second image and replacement behavior is pending.
- Rollback archives: `/tmp/opencode/frigate-cutover-backup.tar`,
  `/tmp/opencode/frigate-legacy-removal-backup.tar`,
  `/tmp/opencode/frigate-genai-only-backup.tar`,
  `/tmp/opencode/frigate-phone-simplify-backup.tar`,
  `/tmp/opencode/frigate-doorbell-presence-backup.tar`,
  `/tmp/opencode/frigate-doorbell-media-backup.tar`,
  `/tmp/opencode/frigate-doorbell-app-link-backup.tar`,
  `/tmp/opencode/frigate-doorbell-genai-update-backup.tar`, and
  `/tmp/opencode/frigate-doorbell-snapshot2s-backup.tar` (outside the git
  repository), plus verified per-entity config/registry backups.
- Flow documentation: `docs/frigate-notification-flow.md` in `~/nixconfig`.
  It covers the automations, scripts, notification stages, and helper variables
  without credentials.

#### Top 3 Next Actions

- Check the next real `frigate/reviews` delivery for one GenAI GIF with no
  ordinary GIF or separate AI text; the isolated TEST GenAI GIF was confirmed
  received by the user.
- On the next real press, confirm the two-second snapshot and that GenAI text
  replaces the same notification without a duplicate; check Pixel 7’s
  corrected text on its next away notification and review all channels.
- After real review verification, review retention of rollback archives and
  the unused phone AI helpers.

Blockers: A real `frigate/reviews` delivery, tapping the app deep link,
physical confirmation of the two-second snapshot and GenAI replacement, and
Pixel 7’s corrected text on an away notification remain unverified. The TV
entity still reports `assumed_state: true`. No plaintext secrets were added to
tracked files; this handoff contains no credentials.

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

[fix-66]: https://github.com/unnamed-systems/nix-secrets/commit/dddeff54f106ba6f5be2ae23f2064e397e2a66f4
[issue-66]: https://github.com/unnamed-systems/nix-secrets/issues/66
