# Frigate notification flow

Last updated: 2026-12-29

## Scope

This document describes the current doorbell notification flow and the separate Terrassen phone path. It contains entity IDs and templates only; no credentials or access tokens.

`snapshot_ready` is a **`content` value** inside the custom event `frigate_notification_candidate`. It is not a separate automation or the event type.

## Doorbell flow

```mermaid
flowchart LR
  B["Reolink visitor binary_sensor"] -->|on| E["Frigate – Händelser – Dörrklockan<br/>automation.frigate_dorrklockan_events"]
  M["MQTT frigate/tracked_object_update"] -->|GenAI description| E

  E -->|set press timestamp| H1["input_datetime.dorrklockan_senaste_tryck"]
  E -->|"doorbell_press — immediate"| BP[("frigate_notification_candidate<br/>content: doorbell_press")]
  E -->|"wait 2 seconds"| C["camera.snapshot<br/>camera.dorrklockan"]
  C -->|"write image"| W["/config/www/dorrklockan_latest.jpg"]
  E -->|"store cache-busted URL"| H2["input_text.dorrklockan_latest_snapshot_url"]
  E -->|"snapshot_ready — phone only"| P["Frigate – Telefon – Dörrklocka<br/>automation.frigate_phone_doorbell"]
  E -->|"ai_description — 0–30 s<br/>include snapshot_url"| BA[("frigate_notification_candidate<br/>content: ai_description")]

  BP --> TV["Frigate – TV – Aviseringar<br/>media_player.is_on"]
  BP --> P
  BP --> K["Frigate – Kiosk – Livekamera"]

  BA --> TV
  BA --> N["Frigate – Nest – Aviseringar<br/>media_player.is_off + 08:00–21:00"]
  BA --> P

  TV --> TA["tv_assist.notify<br/>target: box_r_4k_plus"]
  N --> S["script.announcement_on_nest_via_mass"]
  S --> F["script.flash_kokson"]
  S --> T["tts.cloud_say<br/>media_player.nest_ma"]

  P --> P10["notify.mobile_app_pixel_10<br/>always"]
  P -->|"both not home"| P7["notify.mobile_app_pixel_7"]
  K --> TIMER["timer.dorrklockan_live<br/>60 seconds"]
```

Only `Frigate – Telefon – Dörrklocka` subscribes to `snapshot_ready`. TV, Nest, and kiosk do not subscribe to it, so they do not receive a duplicate press.

## Phone notification stages

All three stages use the same **tag/group `dorrklockan`**, **`alert_once: true`**, snapshot/app link, and queued mode `max: 3`.

| Candidate | `notification_message` | `notification_image` | Pixel 10 | Pixel 7 |
|---|---|---|---|---|
| `doorbell_press` | `Någon ringer på dörren.` | Live camera-proxy image | Always | Only when both are away |
| `snapshot_ready` | `Någon ringer på dörren.` | Captured `/local/dorrklockan_latest.jpg?v=<press_id>` | Always | Only when both are away |
| `ai_description` | Frigate GenAI `description` | Same captured snapshot URL | Always | Only when both are away |

Because the tag and group are unchanged, the snapshot and GenAI stages **replace the existing notification** instead of creating separate notifications.

## Variables computed during each run

These are automation variables, not persistent helper entities.

| Variable | Defined in | Purpose |
|---|---|---|
| `press_id` | Event normalizer | `as_timestamp(now())`; used as event ID and snapshot cache buster |
| `snapshot_url` | Event normalizer | `https://ha.cri.su/local/dorrklockan_latest.jpg?v={{ press_id }}` |
| `notification_message` | Phone automation | Uses `trigger.event.data.description` when defined; otherwise `Någon ringer på dörren.` |
| `notification_image` | Phone automation | Camera proxy for `dorrklockan_press`; otherwise event `snapshot_url`, with the helper as fallback |

Current event-normalizer variables:

```yaml
press_id: "{{ as_timestamp(now()) }}"
snapshot_url: "https://ha.cri.su/local/dorrklockan_latest.jpg?v={{ press_id }}"
```

Current phone variables:

```yaml
notification_message: "{{ trigger.event.data.description if trigger.event.data.description is defined else 'Någon ringer på dörren.' }}"
notification_image: "{{ 'https://ha.cri.su/api/camera_proxy/camera.dorrklockan?token=' ~ state_attr('camera.dorrklockan', 'access_token') if trigger.id == 'dorrklockan_press' else (trigger.event.data.snapshot_url if trigger.event.data.snapshot_url is defined else states('input_text.dorrklockan_latest_snapshot_url')) }}"
```

## Persistent helpers and entities

| Helper/entity | Role |
|---|---|
| `input_datetime.dorrklockan_senaste_tryck` | Stores the last physical press. Its **`timestamp` attribute** enforces the 0–30 second GenAI window |
| `input_text.dorrklockan_latest_snapshot_url` | Stores the latest cache-busted snapshot URL; included in the AI candidate and used as phone fallback |
| `input_text.frigate_nest_dorrklockan_ai_last_event_id` | Prevents duplicate Dörrklockan announcements on Nest |
| `input_text.frigate_nest_terrassen_ai_last_event_id` | Prevents duplicate Terrassen announcements on Nest |
| `input_datetime.frigate_nest_terrassen_ai_latest_announcement` | Enforces the Terrassen Nest cooldown of **1800 seconds** |
| `timer.dorrklockan_live` | Runs the kiosk live-camera timer for 60 seconds |
| `media_player.android_tv_remote` | Routes TV with `is_on` and Nest with `is_off`; currently reports `assumed_state: true` |
| `person.llego` and `person.ona` | Pixel 7 is notified only when **both** are not `home` |

## Nest script flow

`Frigate – Nest – Aviseringar` calls **`script.announcement_on_nest_via_mass`** with:

- `announcement`: the GenAI description; Terrassen adds the `Hälytys. En person är på terrassen.` prefix.
- `priority: HIGH`.
- Router mode: `queued`, `max: 3`.

The script then:

1. Checks that the time is **08:00–21:00**.
2. Runs these in parallel:
   - **`script.flash_kokson`**
     - `scene.create` snapshots `light.koksons_lampor` as `scene.before`.
     - Flashes the lights.
     - Waits 5 seconds.
     - Restores `scene.before`.
   - **Speech sequence**
     - Stops if the Nest is already playing and priority is not `HIGH`.
     - Otherwise sets `media_player.nest_ma` volume to `0.35`.
     - Calls `tts.cloud_say` with `message: "{{ announcement }}"`.

The script itself is `single`; the Nest router’s queue serializes its calls.

## Separate Terrassen phone path

```text
MQTT frigate/reviews
  → Frigate – Telefon – Terrassen – GIF
    → master_condition allows only genai-event
    → final_update: false
    → Pixel 10 receives the GenAI GIF
```

Ordinary `frigate-event` GIFs are blocked, and `Frigate – Telefon – Dörrklocka` has **no Terrassen AI-text trigger**.

`automation.frigate_terrassen_events` separately supplies Terrassen `immediate_detection` and `ai_description` candidates to the TV and Nest routers.

## Related but not active in this flow

- `input_text.frigate_phone_terrassen_ai_last_event_id` and `input_datetime.frigate_phone_terrassen_ai_latest_announcement` are retained for rollback but are unused after the GenAI-only migration.
- `input_text.dorrklockan_person_event_ids` belongs to the separate template-sensor person filter, not this notification flow.
- `camera.snapshot`, `tv_assist.notify`, and `notify.mobile_app_pixel_10` / `notify.mobile_app_pixel_7` are **actions**, not scripts.
