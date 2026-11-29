# HANDOFF

Last updated: 2026-11-29 18:44 UTC

## Current State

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
