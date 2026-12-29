# Recording and processing

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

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
segmented session with `recover.sh` as described in [the recovery guide](operations.md#retries-and-recovery), or opt into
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
