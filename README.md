# docker-better-streamlink-recorder

Record Twitch and Kick livestreams with Streamlink, with optional MP4 remuxing,
H.264 encoding, YouTube uploads, rclone cloud archives, chapters, and notifications.

Published image: https://hub.docker.com/r/crashahotrod/docker-better-streamlink-recorder

## Setup

Copy `docker-compose.yml.sample` to `docker-compose.yml`, set the channel and
service credentials, and run `docker compose up -d`. To use local changes, build
with `docker build -t streamlink-recorder:local .` and set the service's `image`
to `streamlink-recorder:local`.

The image runs the recorder and workers as the `apps` user (UID/GID 568 by
default, customizable via `PUID` and `PGID`). Its root entrypoint creates the queue directories and assigns volume
ownership before starting the application. Existing scratch files are preserved.
Local `docker-compose.yml`, `.env` files and uploader credentials are excluded
from Git. The Docker build context includes runtime sources, security pins and
two platform-test helpers; local secrets, volumes and generated artifacts are excluded.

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
| `VALIDATION_MODE` | `full` | `full` decodes media for validation; `packets` skips decoding for supported single-period stream-copy jobs. Saved with each recording. Encoding and unsupported jobs use full validation; see validation details below. |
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

## Processing behavior

Every recording first captures Streamlink's original bytes in `capture.bin`.
For segmented recordings, that original lives under `sessions/` as described below.
After capture completes, a normalization worker detects TS or MP4 from its contents,
checks every initialization period, and creates verified outputs. `REMUX=true`
now runs after capture, so an FFmpeg failure cannot interrupt the recorder.
MPEG-TS remains TS when `REMUX=false`; fragmented MP4 always becomes MP4.

If recording exits before writing any media bytes, its empty job and active
pointer are removed, even if Streamlink exits successfully. Empty segmented
sessions also remove their child jobs and capture lock after writers stop.
Nonempty interrupted captures remain available for recovery.

Repeated compatible MP4 periods are joined only if frame content, sample counts,
and presentation timing survive. Codec/track changes, or boundaries that cannot
be joined without changing A/V timing, become stable ` - part-0001.mp4`,
` - part-0002.mp4` files. Repair uses stream copy; `ENCODE=true` explicitly requests
H.264/AAC encoding of those verified parts. Uncertain inputs stay in quarantine.

The processing route follows normalization:

| UPLOAD | ENCODE | Completed recording route |
| --- | --- | --- |
| `false` | `false` | Store verified TS or MP4 parts. |
| `false` | `true` | Encode to MP4, then store. |
| `true` | `false` | Upload each verified part, then store. |
| `true` | `true` | Upload, then encode to MP4, then store. |

Stored recordings use `<channel>/Season YYYYMM/` with Plex-style season and
episode names. Each filename includes a stream identifier and unique recording
suffix so segments and reconnects do not overwrite each other. When `WINDOWS_SAFE_FILENAMES=true`
is set, reserved Windows characters (`<>:"/\|?*` and control characters) in the title and author
are replaced with `-` to ensure compatibility with Windows filesystems and SMB shares.
MP4 files receive title metadata; TS files retain their title in the filename. Full validation checks decoding, video frame counts and identity, timing, audio coverage,
and MP4 sample accounting. Encoding must preserve the verified video frame count
and timing. The original capture is removed only after every part is published
and checksummed.
Audio is optional for streams that do not provide it.

### Continuous YouTube segmentation

With `YOUTUBE_SPLITTING=true`, one Streamlink CLI session writes continuous stdout
to a disk-backed relay. The relay preserves the original bytes in
`queue-v2/sessions/recording.<parent_id>/capture.bin`. Downstream FFmpeg uses
`-c copy` to create keyframe-aligned segments while capture continues. Segmentation
never enables encoding. A new MP4 initialization period starts a new FFmpeg input
epoch, preserving codec/init changes without reconnecting Streamlink.

The target is `YOUTUBE_SEGMENT_SECONDS` (six hours by default). Actual cuts follow
source keyframes. Closed files must pass the 11h59m30s duration ceiling and a
conservative 240 GB size ceiling before they can advance; normalization checks
decoded presentation duration as well. Unsafe or oversized results retain their
original source for inspection. Upload completion still depends on validation,
network bandwidth, and API quota.

Child jobs are named `recording.<parent_id>.seg<N>`. Each carries `segment-index`,
`segment-parent`, and `segment-epoch` metadata. Completed children enter the usual
normalize/upload/encode/publish queues immediately, and `active.job` follows the
currently growing child's `capture.bin`. Status duration and size describe that
child. Filenames and upload titles include `part-0001`, `part-0002`, and so on;
an additional normalization part uses `subpart-0001` to avoid collisions. Long
upload titles are shortened while preserving their segment suffix.

TS stays TS with `REMUX=false`; `REMUX=true` and MP4 inputs produce finalized MP4
directly in the segmenter. Normalization validates and copies these finalized
files without another remux. `ENCODE=true` retains its existing explicit encoding
stage after upload. Segment handoffs produce pipeline logs; the Discord
**Recording Completed** alert is sent once when the continuous broadcast capture
finishes successfully, using the full broadcast's captured size and duration.

Scratch space is checked before capture, continuously while draining stdout, and
at rotations. Segmented capture reserves the larger of `MIN_FREE_SPACE_GB` and
1 GiB, plus twice the growing segment's size for processing. Normalization also
waits for this headroom before creating candidates. If the reserve is reached,
capture stops safely, queues a disk alert, and retains the original and unfinished
children. This safety floor applies even when `MIN_FREE_SPACE_GB=0`.

Reserve space for the **original entire broadcast**, the current segment, and
normalization/encoding candidates. After the broadcast finishes and every child
is checksummed in storage, a separate audit worker checks source packet counts
and the exact decoded video-frame sequence across segment boundaries before
removing the session's original bytes. This adds a validation decode, not an
encode, and runs independently of normalization/publication workers. An
`audit-failed` or `interrupted` session stays in `sessions/` for manual
review. Preserve it during upgrades. Scratch must support hard links between
session outputs and child jobs on that same filesystem.

By default, only explicitly sealed children resume automatically. Recover a stopped
segmented session with `recover.sh` as described below, or opt into
`AUTO_RECOVER_INTERRUPTED=true`. Recovery validates closed output without another
remux. If a muxer trailer or closed output is missing, it replays the retained raw
source through the same downstream stream-copy segmenter, using the saved target
duration. Older sessions use the current `YOUTUBE_SEGMENT_SECONDS`; retain the
original setting when recovering them. The raw source is read directly without
making a second broadcast-sized copy. Rebuilt acknowledged segments are checked
and discarded; only missing children enter the queue.

Recovery acquires writer and worker locks and verifies complete source video-frame
coverage and audio/video packet counts before promoting any candidates. A live
writer, insufficient scratch space, corrupt source, or identity mismatch leaves
the original and existing jobs intact. Recovery can take time on long broadcasts;
reserve space for missing segments and validation candidates. Interrupted
broadcasts produce an **Interrupted recording recovered** alert, separately from
the successful broadcast's **Recording Completed** alert. After publication,
recovered sessions use the normal source audit and retirement process.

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

## Retries and recovery

New recordings use `/etc/streamlink/scratch/<mode>/<channel>/queue-v2/`:

- `active/`: in-progress or interrupted jobs. Only explicitly completed jobs can
  advance automatically; uncertain partial recordings stay here for inspection.
- `normalize/`: completed captures awaiting validation and stream-copy repair.
- `quarantine/`: uncertain or corrupt jobs retained for inspection, without automatic
  upload, encoding, or publication. Deleted after `QUARANTINE_RETENTION_DAYS` (default seven days).
- `upload/`: verified parts awaiting upload or local upload handoff.
- `encode/`: recordings awaiting successful encoding and publication.
- `publish/`: recordings awaiting publication without encoding.
- `notifications/`: queued Discord events, independent of recording jobs and their cleanup.
- `sessions/`: segmented-broadcast metadata, original bytes, diagnostics, and child publication receipts.

Shared `youtube-quota/` and `discord-state/` directories live directly under the
scratch root. Preserve these along with channel queues when upgrading.

Each job directory contains its media, original title and filename metadata,
captured processing flags, and any retry or success state. Workers scan ready
queues on startup and every five seconds. A Linux file lock prevents overlapping
workers for the same stage. Failures retry with backoff from 30 seconds up to
15 minutes; other jobs continue to be considered. Individual uploader attempts
have a six-hour timeout. Inspect logs for the job path and failing stage.

Each `parts/0001.uploaded` receipt prevents repeating a successful part after a
local failure; other parts remain pending. A crash between remote success and
saving this receipt can still duplicate an upload. For an uncertain attempt,
stop the container and reconcile that part's `parts/0001.remote.json` with the
YouTube channel before resuming. A confirmed upload can be acknowledged with
`true` in that part's `.uploaded` file. Old job-wide `uploaded`/publication receipts
require manual reconciliation and are quarantined rather than re-uploaded.

`normalized.json` records capture and output checksums, source byte ranges,
track/codec settings, packet counts, and timestamps. Full validation also records
decoded frame/sample counts and content hashes.
`validation.json` gives the current result; `diagnostics/` keeps command arguments,
exit codes, timing, and stderr. Decoder errors are checked even when FFmpeg exits
zero. Full validation decodes media and costs CPU; it does not re-encode it.

Set `VALIDATION_MODE=packets` to avoid the input/output validation decodes for
single-period stream-copy jobs that preserve all audio tracks. This mode checks
stream layout, codec settings, packet counts, packet payload SHA-256 hashes, and
exact packet timestamps/durations. It verifies compressed content preservation
without establishing that every frame decodes successfully. Packet-mode manifests
record packet checks without claiming decoded frame counts or hashes.

The default remains `full`. Encoding, audio selection, multiple initialization
periods, segmented recordings, and manual recovery use full validation. A remux
that changes packet representation, time bases, or timestamps also falls back to
full validation; TS-to-MP4 conversions commonly need this fallback. The requested
and effective modes and fallback reason are saved in `normalized.json`,
`validation.json`, and each attempt's `diagnostics/` directory. Failed fallback
validation retains the source under the existing retry/quarantine rules.

The requested policy is saved when a recording starts and survives retries,
restarts, and recovery. Changing the environment affects new recordings only;
older jobs without a saved policy keep full validation. Publication continues
checking the final copy's packet content and timing in both modes.

Reserve scratch space for the original capture, extracted periods, and candidates
(roughly three times the capture size, plus diagnostics and optional encoded
outputs). Decoded frame hashes are streamed to disk and condensed after success;
failed attempts retain their diagnostics. Publication needs another output-sized
temporary copy on storage. Failed repair never deletes the capture to free space.
Validation cost depends on resolution, frame rate, and available CPU. The
development benchmark below can measure overhead on generated recordings.

An interrupted publication is recognized from its saved checksum and final
file. Workers finish cleanup when the checksum matches. Incomplete temporary
outputs are never treated as ready jobs; encoding retries overwrite only that
job's temporary MP4. Successfully published jobs are first renamed to hidden
`.completed.*` directories so an interrupted cleanup is safely resumed. A killed process may leave `.publish.*` directories in
storage. With the container stopped, inspect and remove only those confirmed
abandoned temporary copies; retain the scratch source and final recording.

When changing `UPLOAD` or `ENCODE`, remember that each job retains the route
captured when recording began. Pending upload/encode work requires the relevant
worker to remain enabled until drained. Do not rewrite pending-job flags while
the container is running.

Before upgrading, preserve the scratch volume. Legacy `download/` and `encode/`
files are deliberately excluded from automatic processing because they lack a
reliable completion marker. With the container stopped, review those files and
copy usable recordings to storage or convert them separately. Do not delete the
originals until their stored copies have been verified.

For interrupted jobs in `queue-v2/active`, stop the recorder before inspection.
Only explicitly completed jobs may be resumed; never promote an active writer.
For an interrupted segmented session, pass the parent `sessions/recording.JOB`
directory to the same offline tool; no manual completion marker is needed:

```sh
docker compose stop streamlinkrecorder
docker compose run --rm --no-deps streamlinkrecorder bash /etc/streamlink/tools/recover.sh \
  /etc/streamlink/scratch/twitch/CHANNEL/queue-v2/sessions/recording.JOB
docker compose up -d streamlinkrecorder
```

This preserves existing upload/publication receipts and part numbers. Repeating
the command after successful recovery does not queue those segments again.
Truncated or corrupt source bytes that cannot pass full validation still require
manual repair; the command retains them. Parent session originals are never
removed by quarantine retention.

For a completed quarantined job without an existing `normalized.json`, run the
recovery tool in an offline container with the same volumes and environment:

```sh
docker compose stop streamlinkrecorder
docker compose run --rm --no-deps streamlinkrecorder bash /etc/streamlink/tools/recover.sh \
  /etc/streamlink/scratch/twitch/CHANNEL/queue-v2/quarantine/recording.JOB
```

Replace `streamlinkrecorder` with your Compose service name and use the actual job path.
The command writes new candidates, preserves `capture.bin` (or legacy `media.ts` /
`media.mp4`), and queues only a verified result. It refuses existing manifests and
legacy success receipts. A wrong init map, missing initialization, absolute fragment
data offsets, or repeated MOOV without an independent file-type boundary may need
the original playlist/init data or manual recovery. Keep the originals. For an
already normalized job, inspect its manifest, receipts, and diagnostics rather
than removing them to force a retry. An interrupted normalization can leave
`.normalizing.*` directories; inspect these only with the container stopped.

## Audio track selection and chat archives

`TWITCH_AUDIO_TRACK=all` preserves every delivered audio stream through
normalization, publication, and optional encoding. Set `1` or `2` to select one
audio stream during a verified stream-copy pass. Selected output is MP4, including
when `REMUX=false`. The original capture retains every delivered stream until
publication succeeds. A missing requested track retains the original for review
instead of silently substituting a different mix. Kick recordings preserve all
audio streams.

The pinned Streamlink Twitch plugin has no `--twitch-audio-track` flag. This
setting selects streams present in the captured media; it cannot retrieve a
VOD-only mix Twitch does not expose in its live playlist. A broadcaster's OBS
track 2 is not necessarily delivered as a second live audio stream, and selecting
the second stream does not certify that its contents are copyright-safe.

With `ARCHIVE_CHAT=true`, a read-only collector connects alongside the video
capture. Twitch uses TLS IRC with metadata tags and keepalives. Anonymous reading
is attempted by default; provide `TWITCH_CHAT_USERNAME` and `TWITCH_CHAT_TOKEN`
with `chat:read` when authentication is needed. Kick uses its chatroom WebSocket;
set `KICK_CHATROOM_ID` if automatic chatroom lookup encounters bot protection.
Kick's WebSocket interface is unofficial and may change.

Each message is flushed to `chat.jsonl` in the active job or segmented session,
with author, content, platform, channel, received timestamp, elapsed seconds,
message ID and service metadata. `chat.status.json` reports collector state.
Connection failures reconnect without stopping video; gaps are not backfilled.
Chat failure cannot certify that an empty archive means nobody chatted.

Publication writes `<media-stem>.chat.json` atomically, verifies an existing
sidecar on retry, and keeps scratch data if publication fails. Segmented jobs
include messages in that segment's elapsed-time window; a full-broadcast
`<broadcast-stem>.chat.json` is also published before source retirement. Elapsed
receive times are approximate context rather than frame-aligned subtitles,
particularly when ads or network stalls interrupt video. Interrupted JSONL stays
with the capture for recovery. Local sidecars are not uploaded to YouTube.

## Thumbnails and live chapters

YouTube thumbnails now sample at `20%` of each normalized part, using FFmpeg's
`thumbnail=30` filter after resizing to at most 1280x720. Set
`YOUTUBE_THUMBNAIL_TIMESTAMP=00:30:00` for a fixed offset instead. An explicit
offset past the end of a short recording falls back to 20%. The selected image
is also published as `<media-stem>.thumbnail.jpg`. Thumbnail generation follows
`YOUTUBE_UPLOAD_THUMBNAIL` and runs when uploading to YouTube. Sampling later in
the recording reduces countdown thumbnails; it does not recognize countdown text.

Enable `STREAM_CHAPTERS=true` to collect the initial title/category at `00:00:00`
and record changes every `CHAPTER_POLL_INTERVAL` seconds. The collector writes
`chapters.json` and `chapters.txt` alongside the active capture. API failures keep
the last successful metadata and retry without interrupting video. Polling adds
API requests only during recording.

Publication embeds chapters in the final MP4 without re-encoding video/audio,
writes `<media-stem>.chapters.txt`, and appends timestamps to YouTube descriptions
within the 5,000-character limit. Each split part gets rebased timestamps and its
opening category. Segmented sessions also retain a full-broadcast chapter sidecar.
Labels include both category and title when available. Detection times are
approximate wall-clock offsets; ads, stalls, and polling delay can shift their
alignment with video. Twitch VOD catch-up does not poll the channel's current live
metadata. YouTube controls whether its player displays description chapters.

## Cloud archives with rclone

The image includes rclone v1.75.2, built with the pinned Go toolchain and shared
security updates in `build/go-modules.txt`. Set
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

## Catch up a past Twitch VOD

With the normal recorder/workers running and the same scratch, storage, config,
and channel credentials, queue one VOD with:

```sh
docker compose run --rm --no-deps streamlinkrecorder bash /etc/streamlink/tools/catchup_vod.sh 1234567890
```

The CLI verifies the VOD belongs to `CHANNEL`, downloads it with Streamlink, and
feeds the existing normalize/upload/encode/publish workers. Naming and season
use the VOD's original broadcast date. Existing upload, encoding, audio-selection,
cloud, and retention settings apply. It leaves an ongoing live capture's status
pointer alone; allow enough scratch space for both downloads. The VOD must remain
accessible, and playback permissions still apply.

Each VOD ID has a persistent lock/state under `<work_dir>/vods`. Re-running a
queued ID does not duplicate it. Failed/interrupted attempts retain their job
and block a new download until inspected. Use the existing offline recovery
procedure for the saved capture, or deliberately remove that VOD's `.state` and
`.job` markers to authorize a fresh attempt after handling the original. Live
chat and live metadata polling are disabled for past VODs. This utility does not
automatically discover missed broadcasts or backfill historical chat.

## Graceful container shutdown

The Compose sample sets `stop_grace_period: 120s`. PID 1 forwards SIGTERM to
Supervisor and waits for its workers. Capture controllers interrupt Streamlink
and FFmpeg with SIGINT, allowing up to 90 seconds for writer flush before
escalation. Supervisor allows 115 seconds for capture/encode worker shutdown.
Unfinished jobs retain their original data for recovery. For plain Docker use
`docker stop --time 120 <container>` to grant the same shutdown window.

## Status monitoring and notifications

### HTTP dashboard

Enable `HTTP_STATUS_ENABLED=true` and map the container port:

```yaml
environment:
  - HTTP_STATUS_ENABLED=true
ports:
  - "127.0.0.1:8080:8080"
```

Open `http://localhost:8080/` for the dashboard, or use `/status.json` for
dashboards such as Homepage, Dashy, or Homarr. It shows the current capture,
elapsed time, captured size, queue depths, and free disk space, refreshing every
five seconds. `/healthz` serves the same status snapshot. Missing or unreadable
status returns HTTP 503 until the exporter produces a valid snapshot.

The server only exposes these fixed read-only routes, with no file browsing or
control actions. It has no built-in authentication; the example binds the host
port to loopback. Use your existing trusted network or authenticated reverse
proxy for remote access. Docker health checks include the HTTP worker when enabled.

### Prometheus metrics

The same server exposes `/metrics` in Prometheus text format. It reports
`streamlink_channel_status` (offline=0, monitoring=1, recording=2, error=3),
`streamlink_active_duration_seconds`, `streamlink_active_bytes_written`,
`streamlink_queue_depth`, `streamlink_scratch_available_bytes`, and
`streamlink_storage_available_bytes`. All carry `channel`/`mode` labels; queue
depth also has `stage` (`active`, `normalize`, `upload`, `encode`, `publish`,
`quarantine`). Values come from the same periodically refreshed status snapshot.

For Prometheus on the same Docker network:

```yaml
scrape_configs:
  - job_name: streamlink
    scrape_interval: 15s
    static_configs:
      - targets: ["streamlinkrecorder:8080"]
```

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

### JSON status exporter (`status.json`)

The container continuously writes an atomic status manifest to
`/etc/streamlink/scratch/status-<CHANNEL>-<MODE>.json` (and `<work_dir>/status.json`) for external dashboards
(such as Home Assistant, Uptime Kuma, or monitoring scripts).

Each channel/mode has its own root manifest when containers share scratch.
Update dashboards that previously read the shared root `status.json` path.

```json
{
  "channel": "streamer_name",
  "mode": "twitch",
  "status": "recording",
  "recorder_heartbeat_at": 1792390500,
  "updated_at": "2026-10-19T06:15:30Z",
  "active_capture": {
    "job_id": "recording.XXXXXXXX",
    "title": "Stream title",
    "author": "streamer_name",
    "started_at": 1792386930,
    "duration_seconds": 3600,
    "duration_human": "01:00:00",
    "size_bytes": 1073741824,
    "size_human": "1.00 GB",
    "last_growth_at": 1792390530,
    "stalled": false,
    "segment_index": 2,
    "total_duration_seconds": 7200,
    "total_duration_human": "02:00:00"
  },
  "queues": {
    "active": 1,
    "normalize": 0,
    "upload": 0,
    "encode": 0,
    "publish": 0,
    "quarantine": 0
  },
  "disk_space": {
    "scratch_free_gb": 120,
    "storage_free_gb": 450,
    "min_free_space_gb": 5
  }
}
```

- `status`: `offline` (confirmed offline stream or stopped recorder), `monitoring` (checking the stream API), `recording` (active capture with recent writes), or `error` (API/capture failure, stale monitor heartbeat, or stalled capture). A stale state file alone cannot report a running recorder.
- `recorder_heartbeat_at`: Last monitor progress timestamp. During a long capture, recent file writes establish recording activity instead of the monitor heartbeat.
- `active_capture`: Details of an active or stalled recording, or `null` when the recorder is stopped or has no active job. `last_growth_at` is the capture's last write time (the job creation time before the first bytes arrive); `stalled` indicates no writes for `RECORDER_STALE_SECONDS`. During continuous YouTube segmentation (`YOUTUBE_SPLITTING=true`), `segment_index` tracks the 1-based child segment number, and `total_duration_seconds` / `total_duration_human` track the total broadcast elapsed time.
- `queues`: Real-time job counts across all pipeline stages.
- `disk_space`: Available gigabytes and `scratch_available_bytes` / `storage_available_bytes` on the two filesystems.

The Docker healthcheck requires the download, normalization, publication, status,
notification and source-audit workers, plus upload/encode workers enabled by their flags, to
be `RUNNING`. Disabled workers are excluded. Status export runs independently of
Discord delivery, so slow webhooks cannot stop local status updates.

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

## Development checks

On Linux with Bash, Python 3, FFmpeg/ffprobe, ExifTool, jq, ShellCheck,
Supervisor (available to `/usr/bin/python3`), and `flock` installed, run
`bash tests/run.sh`. Tests use generated short media and
mock network/upload operations; they require no service credentials. CI runs
these checks separately from publishing the image. Live-service checks require
real credentials and are not part of the automated suite.
See [the test guide](tests/README.md) for feature coverage, container and permission
checks, and the integration checks that still need live services or target hardware.

Shell scripts use LF endings, enforced by `.gitattributes` for Windows checkouts.
Expected negative tests print retained-input, validation, and permission
errors; a passing suite ends in `PASS`/`OK`. CI saves failed media diagnostics.
`tests/test_media_normalization.py` covers MP4 periods, timing, completeness,
and retained captures. With Streamlink installed it also tests local HLS capture
through every processing route. That HLS regression alone generates a 90-second
opening and six-second main period; other normalization tests use two-second and
one-second fixtures. Override these separately with `TEST_HLS_INTRO_SECONDS` /
`TEST_HLS_MAIN_SECONDS` and `TEST_MEDIA_INTRO_SECONDS` / `TEST_MEDIA_MAIN_SECONDS`.
Run `bash tests/run.sh --lint-only` for syntax and ShellCheck without media tests. Run
`python3 tests/benchmark_media.py --output /tmp/new-benchmark.json` for the eight-hour
tiny-video benchmark. Tests never use live uploads or service credentials.

## Releases and dependency updates

The image uses the maintained Python 3.12 slim Bookworm base. The uploader is
built from its tagged upstream source using Go 1.26.12 and the security updates
pinned in `build/go-modules.txt` and `build/uploader-modules.txt`; its upstream
tests run during the build. Both the uploader and rclone apply the shared Go
module pins, including `golang.org/x/net` v0.65.0 and
`github.com/klauspost/compress` v1.20.5. The runtime upgrades installed Debian
packages and requires minimum security versions of Chromium, Expat, and librsvg.
Build tools stay in separate build stages. Keep persistent
scratch/storage volumes when upgrading; do not prune pending or quarantined jobs.

Published images support AMD64 and ARM64. ARMv7 publication has been retired:
Debian's ARMv7 Chromium packages are outdated and fail the dependency security
gate ([Debian ARMv7 Chromium removal](https://bugs.debian.org/1148256)). Use a
64-bit OS and the ARM64 image on compatible ARM hardware. Existing ARMv7 images
will not receive further updates.

CI starts lint/configuration checks and both architecture builds in parallel:

| Architecture | Runner | Verification |
| --- | --- | --- |
| AMD64 | `ubuntu-24.04` | Container startup/flag checks, permissions, and the complete recording suite once inside the release image. |
| ARM64 | `ubuntu-24.04-arm` | Native dependency and real media publication smoke checks. |

Each image receives an offline dependency scan. Failed scans print a package
summary in the job log and retain the full `security.json` diagnostic artifact.
A shared composite action at
`.github/actions/build-recorder/action.yml` restores architecture-specific
BuildKit layers and Go module/compiler caches. The Go caches are explicitly
injected into and extracted from BuildKit cache mounts so they survive hosted
runner replacement. Both image CI and dependency automation use these caches.
The runtime stage bypasses the layer cache so Debian security updates are
installed on every CI build; the Go build stages remain cached.
Cold dependency builds still take longer than warm source-only builds.

On pushes and manual runs, each verified image is uploaded to Docker Hub and
GHCR with a run-specific `ci-<run>-<attempt>-<architecture>` staging tag. Small
digest receipts record the run, commit, architecture, and registry digests. After
all lint, test, and scan jobs pass, the final job assembles the published
multi-architecture tags from those exact digests without rebuilding. Pull
requests build/test/scan without registry logins or image publication. Successful
platform receipts can be reused when retrying failed jobs in the same run;
receipts from other commits/runs are rejected. Digest artifacts expire after one
day, so later retries may require rerunning all image jobs. Existing registry
cleanup rules also apply to staging images. Superseded branch/PR runs are
cancelled; version-tag runs are allowed to finish.

Version tags such as `v1.0.0`
also publish `1.0.0` and `1.0`
image tags. Use a versioned tag or digest when you need a fixed deployed version.
This repository's `latest` tag is updated by the default release flow.

Dependency automation checks for stable upstream releases, verifies them against
the test suite, and automatically commits updates to the default branch when all
checks pass. Commits to the default branch trigger multi-architecture image builds
and publication. Configure `REPO_PAT` with repository contents write permission so
pushed commits trigger downstream publication workflows.
Image publication also requires the existing Docker Hub repository/token secrets.
Review the Go toolchain, shared Go module pins, and uploader-specific module pins
when updating dependencies.
The image scan blocks publication on known critical/high vulnerabilities with
available fixes; it does not certify the absence of other vulnerabilities.

Before promoting a release, confirm live Twitch/Kick capture and, when enabled,
a private YouTube upload with your credentials. Offline tests exercise local HLS
and mocked API responses; they cannot certify remote authentication, future
service changes, or player/browser behavior on every target device.

## License

Project source is available under the [MIT License](LICENSE). Bundled dependencies
retain their respective licenses. Uploader build provenance, module versions and
license notices are included at `/usr/share/doc/youtubeuploader` in the image.
