# Operations and recovery

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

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
[development benchmark](development.md#development-checks) can measure overhead on generated recordings.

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

## Retention

See [storage retention and sidecars](configuration.md#storage-retention-and-sidecars)
for the cleanup policy and [environment variables](configuration.md#environment-variables)
for `RETENTION_DAYS` and `QUARANTINE_RETENTION_DAYS`. Retention is disabled for
recordings by default; quarantined jobs have a separate retention policy.
