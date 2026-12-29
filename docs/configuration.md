# Configuration

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

## Environment variables

| Variable | Default | Purpose |
| --- | --- | --- |
| `PUID` | `568` | Optional runtime user ID for storage and scratch file ownership (e.g. `1000`). |
| `PGID` | `568` | Optional runtime group ID for storage and scratch file ownership (e.g. `1000`). |
| `MODE` | Required | `twitch` or `kick`, lowercase. |
| `CHANNEL` | Required | Channel slug, without URL or path separators. |
| `CLIENT_ID` | Required | Application client ID for the selected service's live-status API. |
| `CLIENT_SECRET` | Required | Corresponding application client secret. |
| `STREAM_QUALITY` | `best` | Stream quality string passed to Streamlink (e.g. `1080p60,720p60,best`). |
| `STREAMLINK_EXTRA_ARGS` | Unset | Extra arguments passed to Streamlink, with shell-style quoting (e.g. `--twitch-low-latency`). See recipes below. |
| `TWITCH_AUDIO_TRACK` | `all` | Preserve all delivered audio streams, or select the first (`1`) or second (`2`) audio stream with FFmpeg. Twitch jobs only; selection is saved with each recording. |
| `ARCHIVE_CHAT` | `false` | Archive Twitch IRC / Kick WebSocket chat while recording, and publish `.chat.json` sidecars. |
| `STREAM_CHAPTERS` | `false` | Poll live titles/categories and publish chapter sidecars, MP4 chapters, and YouTube description timestamps. |
| `CHAPTER_POLL_INTERVAL` | `60` | Seconds between metadata polls during capture, integer from `15` to `999999`. |
| `TWITCH_CHAT_USERNAME` | Unset | Optional Twitch chat account login; required with `TWITCH_CHAT_TOKEN`. |
| `TWITCH_CHAT_TOKEN` | Unset | Optional IRC user token with `chat:read`; anonymous read-only chat is attempted when unset. Separate from the Streamlink playback token. |
| `KICK_CHATROOM_ID` | Auto-detected | Optional positive chatroom ID; avoids Kick's channel lookup when it is blocked by bot protection. |
| `AUTO_RECOVER_INTERRUPTED` | `false` | Automatically recover orphaned unsplit captures and validate/recover stopped segmented sessions before the next live-status check. |
| `WINDOWS_SAFE_FILENAMES` | `false` | Restrict stored recording filenames to Windows OS safe characters (`<>:"/\|?*` and control characters replaced with `-`). |
| `REMUX` | `false` | After capture, stream-copy TS to MP4. MP4 input is normalized as MP4 regardless of this flag. |
| `VALIDATION_MODE` | `full` | `full` decodes media for validation; `packets` skips decoding for supported single-period stream-copy jobs. Saved with each recording. Encoding and unsupported jobs use full validation; see [validation details](processing.md#processing-behavior). |
| `ENCODE` | `false` | Convert completed recordings to H.264/AAC MP4. |
| `ENCODE_ACCEL` | `auto` | `auto`, `cpu`, `nvenc`, `vaapi`, or `qsv`. Auto infers the backend from `ENCODE_VIDEO_CODEC`, using CPU by default. |
| `ENCODE_FALLBACK_CPU` | `false` | After a hardware transcode exits nonzero, retry that part once with CPU `libx264` before recording a stage failure. |
| `ENCODE_CRF` | `23` | CRF for `libx264`/`libx265` CPU encoding (0–51); hardware encoders use `ENCODE_QUALITY`. |
| `ENCODE_QUALITY` | `23` | Hardware quality: NVENC CQ / VAAPI QP (0–51), QSV ICQ (1–51). Scales differ between encoders; NVENC `0` selects automatic quality. |
| `ENCODE_PRESET` | Backend-specific | `medium` for x264/x265/QSV, `p4` for NVENC. Leave unset for VAAPI, which has no preset option. |
| `ENCODE_VIDEO_CODEC` | Backend-specific | Defaults to `libx264` on CPU or `h264_nvenc`, `h264_vaapi`, `h264_qsv` for the selected accelerator. An explicit codec must match `ENCODE_ACCEL` unless it is `auto`. |
| `ENCODE_DEVICE` | `/dev/dri/renderD128` | Passed-through DRM render node used by VAAPI/QSV; unused for CPU/NVENC. |
| `ENCODE_AUDIO_BITRATE` | `128k` | Audio bitrate for AAC encoding. |
| `ENCODE_EXTRA_ARGS` | Unset | Extra arguments passed to FFmpeg during encoding, with shell-style quoting. |
| `UPLOAD` | `false` | Upload completed recordings to YouTube before optional encoding. |
| `UPLOAD_BOT_NAME` | Required for uploads | Name included in the upload description. |
| `YOUTUBE_PRIVACY` | `public` | Upload visibility: `public`, `private`, or `unlisted`. Use `private` for smoke tests. |
| `YOUTUBE_UPLOAD_THUMBNAIL` | `true` | Extract and set custom video thumbnail on upload (set `false` for unverified YouTube channels). |
| `YOUTUBE_SPLITTING` | `false` | Continuously record and publish closed segments while the broadcast continues, using downstream stream-copy splitting. |
| `YOUTUBE_SEGMENT_SECONDS` | `21600` | Target segment duration (6 hours). Integer from `1` to `42900` (11h55m), allowing room for keyframe-aligned cuts. Used when `YOUTUBE_SPLITTING=true`. |
| `YOUTUBE_PLAYLIST_ID` | Unset | Optional YouTube playlist ID to append uploaded videos to. |
| `YOUTUBE_TAGS` | Unset | Optional comma-separated tags for uploaded videos. Supports template tokens (e.g. `{channel}`, `{mode}`, `{part}`). |
| `YOUTUBE_CATEGORY_ID` | Unset | Optional YouTube numeric category ID (e.g. `20` for Gaming). |
| `YOUTUBE_DESCRIPTION` | Unset | Custom description template (defaults to `Uploaded Automatically by <UPLOAD_BOT_NAME>`). Supports placeholders `{channel}`, `{mode}`, `{title}`, `{date}`, `{part_title}`, `{part}`, `{count}`, `{stream_url}`, `{bot_name}`. |
| `YOUTUBE_THUMBNAIL_TIMESTAMP` | `20%` | Start thumbnail sampling at this percentage, `HH:MM:SS`, or number of seconds; choose a representative frame from the next 30 frames. |
| `CHECK_INTERVAL` | `30` | Seconds between channel checks; integer of at least `5`. |
| `MIN_FREE_SPACE_GB` | `0` | Minimum free disk space in GiB on scratch/storage before recording. Unsplit captures check scratch every five seconds and stop with SIGINT at the threshold (`0` disables these checks). |
| `RETENTION_DAYS` | `0` | Prune expired MP4/TS/MKV recordings and their matching sidecars from storage (`0` disables pruning). |
| `QUARANTINE_RETENTION_DAYS` | `7` | Permanently delete whole quarantined jobs N days after entering quarantine (`0` keeps them indefinitely). Runs every 30 seconds, independently of publication. Legacy jobs use their directory modification time. |
| `POST_PUBLISH_COMMAND` | Unset | Custom shell command evaluated when a recording part is published. |
| `RCLONE_REMOTE` | Unset | Optional archive destination, e.g. `b2:my-bucket/archives` or `s3:my-bucket/archives`. Preserves channel/season paths. |
| `RCLONE_CONFIG` | `/config/rclone.conf` when present | Optional rclone configuration file. Rclone's standard environment credentials are also supported. |
| `RCLONE_BWLIMIT` | Unset | Optional upload bandwidth limit, e.g. `8M` or `500K` (bytes per second). |
| `RCLONE_RETRIES` | `3` | Rclone high-level retries per operation, integer from `1` to `10`; failed pipeline stages also retry normally. |
| `DISCORD_WEBHOOK_URL` | Unset | Optional Discord webhook for rich embed go-live and upload-complete alerts. Notification failures do not stop recording. |
| `NOTIFICATION_PROVIDER` | `discord` | `discord`, `webhook`, `ntfy`, `gotify`, or `telegram`. Selects the outbox delivery adapter. |
| `NOTIFICATION_URL` | Required for webhook/ntfy/gotify | Full HTTP(S) delivery endpoint; ntfy topic URL or Gotify `/message` URL. |
| `NOTIFICATION_MONITOR_URL` | `NOTIFICATION_URL` | Optional separate endpoint for operational alerts with webhook/ntfy/gotify. |
| `NOTIFICATION_TOKEN` | Unset | Bearer token for webhook/ntfy, or Gotify application token sent as `X-Gotify-Key` (required for Gotify). |
| `TELEGRAM_BOT_TOKEN` | Required for Telegram | Telegram bot token. |
| `TELEGRAM_CHAT_ID` | Required for Telegram | Telegram destination chat ID, including the minus sign for groups. |
| `NOTIFICATION_ON_ERROR` | `DISCORD_NOTIFY_ON_ERROR` | Provider-independent switch for operational alerts; public live/upload events remain enabled. |
| `HTTP_STATUS_ENABLED` | `false` | Start the dashboard, JSON status, and Prometheus `/metrics` HTTP worker. |
| `HTTP_STATUS_HOST` | `0.0.0.0` | HTTP bind address inside the container. |
| `HTTP_STATUS_PORT` | `8080` | HTTP listening port, integer from `1024` to `65535`. |
| `DISCORD_MONITOR_WEBHOOK_URL` | Unset | Dedicated webhook for the persistent status message and operational alerts. Only operational alerts fall back to `DISCORD_WEBHOOK_URL`. |
| `DISCORD_NOTIFY_ON_ERROR` | `true` | Queue operational alerts, including recording completion, disk warnings, quarantine, and quota errors. Does not disable a dedicated persistent status message. |
| `DISCORD_USERNAME` | `Streamlink (<CHANNEL>)` | Optional username attribution for Discord webhook notifications. |
| `DISCORD_AVATAR_URL` | Unset | Optional avatar image URL for Discord webhook notifications. |
| `DISCORD_PING_ROLE_ID` | Unset | Allow and prepend this role mention on go-live alerts only; other role mentions and `@everyone` remain disabled. |
| `DISCORD_THREAD_ID` | Unset | Send Discord webhook messages and persistent status edits to this existing thread. |
| `RECORDER_STALE_SECONDS` | `180` | Report an error after this many seconds without monitor progress or capture writes. Monitoring also allows `CHECK_INTERVAL` for the scheduled poll wait. Must be at least `150` to allow bounded API requests. |
| `TWITCH_USER_TOKEN` | Unset | Optional user OAuth token for authenticated Twitch access, such as subscribed-channel ad handling. |

Boolean values must be exactly `true` or `false`. Numeric values (`ENCODE_CRF`, `MIN_FREE_SPACE_GB`, `RETENTION_DAYS`, `QUARANTINE_RETENTION_DAYS`)
must be positive integers (or `0` to disable). Twitch recording does not
require `TWITCH_USER_TOKEN`; anonymous operation omits its authorization header.
See [Streamlink's Twitch authentication instructions](https://streamlink.github.io/cli/plugins/twitch.html#authentication)
for obtaining a user token. Application client credentials are still required
for live-status checks.

If Kick's public API fails, returns non-200, or returns invalid JSON, the monitor
falls back to a bounded `streamlink --json` lookup using Kick's internal resolver
and browser support. Resolver failures remain errors; an explicit no-streams
response reports offline. Twitch continues to use its authenticated API.

When `POST_PUBLISH_COMMAND` is specified, the command is executed in a subshell with
`$PUBLISHED_FILE` (absolute path of published file), `$PUBLISHED_CHANNEL`, and `$PUBLISHED_MODE`
exported in its environment.

When `DISCORD_WEBHOOK_URL` is set, rich embeds are sent on stream start and upon YouTube upload
completion (including direct links to uploaded videos). If YouTube reports an API quota or daily video-count limit,
upload workers detect `quotaExceeded` or `uploadLimitExceeded` and back off until the next
midnight in `America/Los_Angeles`, including daylight saving changes. Uploaders using
the same YouTube application client ID share a persistent cooldown and upload lock
when they share the scratch volume, even if their channel or config paths differ.
Independent scratch volumes cannot share this coordination state.

Notifications are written atomically to a persistent outbox and delivered by a
separate worker. Recording and upload workers never wait for Discord HTTP requests.
Successful uploads save their per-part receipt before notification work begins.

### Extra arguments and Streamlink options

`STREAMLINK_EXTRA_ARGS` and `ENCODE_EXTRA_ARGS` use Python's `shlex.split` with
POSIX shell-style quoting. Double/single quotes group spaces into one argument;
the grouping quotes are removed. Escaped spaces, quoted empty arguments and
newlines are preserved. Unmatched quotes or a trailing escape fail the operation
before Streamlink/FFmpeg starts. No shell expansion, command substitution or glob
expansion is performed. Docker Compose still applies its own variable
interpolation; use `$$` when passing a literal dollar sign through Compose.

For example, these Compose environment entries pass each header, filter and
metadata value as one argument:

```yaml
environment:
  - STREAMLINK_EXTRA_ARGS=--http-header "X-Recorder=archive worker" --stream-segment-threads 2
  - ENCODE_EXTRA_ARGS=-vf "scale=1280:-2,setsar=1" -metadata "comment=Recorded automatically"
```

Optional Streamlink recipes for the bundled version:

| Use | `STREAMLINK_EXTRA_ARGS` |
| --- | --- |
| Twitch low latency | `--twitch-low-latency --stream-segment-threads 2` |
| Kick low latency | `--kick-low-latency --stream-segment-threads 2` |
| Start at the earliest available HLS playlist segment | `--hls-live-restart --stream-segment-threads 2` |

Low latency is optional and can increase buffering; the broadcaster must support
it. See the [Streamlink options](https://streamlink.github.io/latest/cli.html#plugin-specific-options).
The bundled Streamlink accepts `--twitch-disable-reruns` and `--twitch-disable-ads`
as hidden compatibility switches, but they have no effect. It has no active
rerun-filter setting, and Twitch ad filtering is automatic. Filtering pauses capture during the
ad break rather than replacing it with broadcast content; see
[Twitch embedded ads](https://streamlink.github.io/cli/plugins/twitch.html#embedded-ads).

### Hardware encoding

Set `ENCODE=true` and choose `ENCODE_ACCEL=nvenc`, `vaapi`, or `qsv`. Existing
`ENCODE_VIDEO_CODEC=h264_nvenc`, `h264_vaapi`, or `h264_qsv` settings also work
with the default `ENCODE_ACCEL=auto`. CPU encoding remains the default.

Set `ENCODE_FALLBACK_CPU=true` to retry a failed hardware transcode once with
`libx264`, `ENCODE_CRF` (default `23`), preset `medium`, and the configured AAC
bitrate. This also permits startup when the selected DRM device is unavailable.
The CPU attempt omits hardware device options and all `ENCODE_EXTRA_ARGS`, which
may contain hardware filters or codec overrides. Hardware and CPU stderr are
saved separately in the job's diagnostics. Both failures retain the capture and
use the normal worker retry policy; successful fallback is verified before publication.

Unsplit captures check free scratch space every five seconds when
`MIN_FREE_SPACE_GB` is positive. Reaching the threshold sends SIGINT to Streamlink,
retains the capture, and queues a disk warning. A stuck process receives SIGTERM
and then SIGKILL after ten seconds per step. Partial captures follow the existing
`AUTO_RECOVER_INTERRUPTED` policy.

| Backend | Quality options generated | Default preset | Device setup |
| --- | --- | --- | --- |
| CPU x264/x265 | `-crf 23` | `medium` | None |
| NVIDIA NVENC | `-rc:v vbr -cq:v 23 -b:v 0` | `p4` | NVIDIA driver and NVIDIA Container Toolkit on the Docker host; GPU reservation below |
| VAAPI (Intel/AMD) | `-rc_mode:v CQP -qp:v 23` | None | Render node passed through with `devices` |
| Intel QSV | `-global_quality:v 23` | `medium` | Render node passed through with `devices`; QSV device initialized before input |

Change hardware quality with `ENCODE_QUALITY`; lower nonzero values generally
favor quality, but the same value is not equivalent across backends. NVENC accepts
presets `p1`–`p7`; QSV accepts `veryfast` through `veryslow`. CPU-only CRF/preset
flags are not injected into other custom CPU codecs; supply their options via
`ENCODE_EXTRA_ARGS`. See [FFmpeg codec options](https://ffmpeg.org/ffmpeg-codecs.html)
and [NVIDIA's FFmpeg guide](https://docs.nvidia.com/video-technologies/video-codec-sdk/13.1/ffmpeg-with-nvidia-gpu/index.html).

For VAAPI or QSV on a Linux Docker host:

```yaml
environment:
  - ENCODE=true
  - ENCODE_ACCEL=vaapi # or qsv
  - ENCODE_QUALITY=23
  - ENCODE_DEVICE=/dev/dri/renderD128
devices:
  - /dev/dri/renderD128:/dev/dri/renderD128
```

The root entrypoint adds the application user to the render node's group before
switching users; it does not change device ownership or permissions on the host.
Docker `group_add` alone is insufficient because `gosu` rebuilds supplementary
groups. The image includes Mesa VAAPI drivers and, on amd64, Intel iHD/i965
drivers. The host must provide a supported GPU, kernel driver, firmware and
render node. Select the appropriate node when multiple GPUs are present.
Debian's free Intel driver has a limited encoder set; some GPU generations need
additional vendor media drivers/shaders in a custom image. Check the
[Intel driver package's supported encoders](https://packages.debian.org/bookworm/intel-media-va-driver).

VAAPI defaults to `-vf "format=nv12,hwupload"` with software decoding. If you
provide a custom video filter/complex graph in `ENCODE_EXTRA_ARGS`, it replaces
that default and must perform its own hardware upload, for example:
`-vf "scale=1280:-2,format=nv12,hwupload"`. Avoid CPU-only `ENCODE_PRESET` values
with VAAPI; leave it unset. See [FFmpeg hardware device setup](https://ffmpeg.org/ffmpeg.html#Advanced-Video-options).

For NVENC, install NVIDIA Container Toolkit on the host and request a GPU:

```yaml
environment:
  - ENCODE=true
  - ENCODE_ACCEL=nvenc
  - ENCODE_QUALITY=23
  - ENCODE_PRESET=p4
  - NVIDIA_DRIVER_CAPABILITIES=compute,video,utility
deploy:
  resources:
    reservations:
      devices:
        - driver: nvidia
          count: 1
          capabilities: [gpu]
```

Hardware encoding does not enable GPU decoding or change the upload route.
See [Docker's GPU reservation setup](https://docs.docker.com/compose/how-tos/gpu-support/)
for host configuration.
Full validation still decodes on the CPU. Every encoded part must
pass the existing frame/timing/audio and publication checks. Hardware/driver
failures retain the job for retry; there is no automatic CPU fallback.

### Storage retention and sidecars

After successful publication, `RETENTION_DAYS` prunes expired `.mp4`, `.ts`, and
`.mkv` files under the current channel's storage directory. Age keeps the existing
`find -mtime +N` whole-day rounding (more than N complete 24-hour periods).
When an expired media file is deleted, its literal `stem.*` companions are also
removed, regardless of sidecar age: for example `episode.nfo`, `episode.json`,
`episode.jpg`, and `episode.en.srt`. Empty season directories are then removed.

Sidecars remain when another retained media version shares that basename. The
most specific media stem owns a sidecar, so expiring `episode.mp4` preserves
`episode.part1.jpg` when `episode.part1.mp4` remains. Unrelated metadata, symlinks,
other channel directories and temporary `.publish.*` directories are preserved.
Pruning uses a per-channel `.retention.lock` in storage to serialize workers.

## Volumes and credentials

| Container path | Purpose |
| --- | --- |
| `/etc/streamlink/scratch` | Persistent active recordings, pending jobs, retry state, and upload receipts. |
| `/storage` | Completed recordings. May be on a different filesystem from scratch. |
| `/config` | YouTube credentials, required only when `UPLOAD=true`. |

For uploads, provide both `/config/youtubeuploader_client_secrets.json` and
`/config/youtubeuploader_request.token`, readable by the application user. The
config volume must be writable because OAuth token refreshes can update it.
Generate the token interactively beforehand using the
[youtubeuploader setup instructions](https://github.com/porjo/youtubeuploader/tree/v1.25.5#setup).
The worker passes absolute credential paths rather than relying on its working
directory or `/etc` symlinks. Its `-metaJSONout` option preserves returned upload
metadata alongside the job; see the [uploader options](https://github.com/porjo/youtubeuploader/tree/v1.25.5#usage).

Publication copies to a temporary directory on the storage filesystem, verifies
the copy, applies MP4 metadata, and commits it with a hard link that refuses to
overwrite an existing filename. Storage must support hard links within one
directory. An unsupported mount or conflicting file leaves the scratch source
pending and logs a failure. Keep enough storage capacity for the temporary copy.
