# Uploads, cloud archives, and notifications

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

## YouTube uploads

Enable `UPLOAD=true`, provide the uploader credentials under `/config`, and set
`UPLOAD_BOT_NAME`. Choose `YOUTUBE_PRIVACY` for published videos. The complete
upload options, tags, playlists, descriptions, and thumbnails are listed in
[configuration](configuration.md#environment-variables); credential setup is under
[volumes and credentials](configuration.md#volumes-and-credentials).

See [processing behavior](processing.md#processing-behavior) for upload/encoding
order and [continuous segmentation](processing.md#continuous-youtube-segmentation)
for long broadcasts. Upload receipts and shared quota cooldowns are covered in
[retries and recovery](operations.md#retries-and-recovery).

## Cloud archives with rclone

The image includes rclone v1.75.2, built with the pinned Go toolchain and shared
security updates in `docker/dependencies/go-modules.txt`. Set
`RCLONE_REMOTE=b2:my-bucket/archives` and provide
a readable `/config/rclone.conf` in the existing config volume, or use rclone's
environment configuration for S3/B2/Drive and other supported backends. For example:

```yaml
environment:
  - RCLONE_REMOTE=s3:my-bucket/archives
  - RCLONE_BWLIMIT=8M
  - RCLONE_RETRIES=3
```

After verified local publication, media and available thumbnail/chat/chapter
sidecars are copied to `.pending/<sha256>/<channel>/<season>/<filename>` under
the remote, then committed with remote `rclone moveto`. The local archive is
always copied and remains available. Remote rename atomicity depends on the
backend; this is a per-file commit, not a multi-file transaction. `--immutable`
refuses to replace a different existing object, and successful copies receive
durable receipts so retries resume without uploading completed objects again.
Interrupted uploads may leave remote `.pending` objects for later cleanup.

Cloud errors retain the scratch job and its original capture for the normal
retry/quarantine path. Scratch retirement requires remote publication to succeed.
Local `RETENTION_DAYS` pruning does not delete remote objects; configure the
remote provider's lifecycle policy separately. Setting `UPLOAD=false` supports
cloud-only destinations while retaining the normal local archive.

## Notifications

### Discord role mentions and threads

Set `DISCORD_PING_ROLE_ID=123456789` to prepend `<@&123456789>` to go-live
alerts and allow only that role ID in `allowed_mentions`. Upload notices,
operational alerts, and status refreshes do not ping. Discord role permissions
still apply. `DISCORD_THREAD_ID=987654321` routes creates and edits to the
specified thread, preserving other webhook query parameters. Changing the
thread creates a new persistent status message there. Thread and role settings
apply only to the Discord notification provider.


### Notification providers

The durable outbox supports the existing Discord setup and four additional
providers. Select one provider per container. All public live/upload events and
operational alerts use that provider; Discord URLs are unnecessary for other
providers. `NOTIFICATION_ON_ERROR=false` disables operational events.

| Provider | Configuration | Request |
| --- | --- | --- |
| `discord` | Existing `DISCORD_*` variables | Existing rich embeds and persistent status message. |
| `webhook` | `NOTIFICATION_URL`, optional `NOTIFICATION_TOKEN` | JSON with `title`, `message`, `url`, `channel`, and `platform`; optional bearer authentication. |
| `ntfy` | `NOTIFICATION_URL=https://ntfy.example/topic`, optional token | UTF-8 message body with a title header; optional bearer authentication. |
| `gotify` | `NOTIFICATION_URL=https://gotify.example/message`, `NOTIFICATION_TOKEN` | JSON title/message/priority and an application-token header. |
| `telegram` | `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID` | Plain-text `sendMessage`; no Markdown parsing. |

Webhook, ntfy, and Gotify may use `NOTIFICATION_MONITOR_URL` for a separate
operational destination. Telegram sends both event types to its configured chat.
Provider requests run only in the notification worker, retaining failed events
and honoring rate-limit delays, including Telegram `parameters.retry_after`.
Permanent HTTP 400/401/404 responses retain an `.invalid` event for inspection.
Changing providers reroutes pending events to the newly configured destination.
The persistent editable status message remains a Discord feature; other providers
receive event alerts and can use the independent HTTP dashboard for status.


### Discord monitor webhook and alerts

Configure notifications using webhook URLs in your environment:

- `DISCORD_WEBHOOK_URL`: Primary webhook for public stream go-live and YouTube upload success notifications.
- `DISCORD_MONITOR_WEBHOOK_URL`: Dedicated monitor webhook for administrative status and operational alerts. If unset, operational alerts fall back to `DISCORD_WEBHOOK_URL`.
- `DISCORD_NOTIFY_ON_ERROR`: Broadcast failure and operational events (default `true`).

#### Persistent status message

When `DISCORD_MONITOR_WEBHOOK_URL` is configured, the recorder creates a persistent status embed displaying the current channel status, active recording statistics, queue counts, and storage space.
The message ID is persisted in `$WORK_DIR/status_message.id`, with webhook identity
and retry/update state in `$WORK_DIR/discord-status.json`. The notification worker
updates it as data changes or on a 30-second interval. If the message is deleted
in Discord (HTTP 404), the worker creates a new message. Changing the monitor
webhook creates a status message at the new destination. A primary webhook alone
never enables the persistent message; it receives public events and, when enabled,
operational-alert fallback.

Payloads disable mentions except for a configured role on go-live alerts, and truncate text to Discord's individual and combined
embed limits. HTTP 429 responses defer requests using Discord's `Retry-After` and
`retry_after` values, with cooldown state shared by webhook across the scratch
volume. Other event delivery failures retry with backoff from 30 seconds to
15 minutes. Pending events survive worker/container restarts. Delivery is at least
once: a crash after Discord accepts an event but before local cleanup can duplicate
that alert. Failed events remain in the outbox until delivered or manually removed;
malformed events are retained as `.invalid` files for inspection.

#### Operational event alerts

Critical events are posted as distinct, separate messages:

- **Recording completed**: Stream title, duration, and captured size when a recording finishes.
- **Low disk space**: Warning when available disk space drops below `MIN_FREE_SPACE_GB` (debounced to once every 5 minutes).
- **Job quarantined**: Alert when a capture fails normalization or integrity verification and requires manual review.
- **YouTube quota exceeded**: Notification when YouTube reports an API quota or upload-count limit, indicating the next Pacific midnight using a Discord timestamp displayed in each viewer's timezone.
