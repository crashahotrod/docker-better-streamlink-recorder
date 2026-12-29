# Monitoring

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

## Status monitoring and notifications

Notification delivery is covered in [the integrations guide](integrations.md#notifications).

## Health checks

The image's Docker health check runs `python3 -m streamlink_recorder.healthcheck`.
It requires every enabled Supervisor worker to be running and excludes disabled
upload, encoding, and HTTP workers. Run it explicitly with:

```sh
docker compose exec streamlinkrecorder python3 -m streamlink_recorder.healthcheck
```

A zero exit status means the required workers are running. See the dashboard and
status JSON for queue progress, recording activity, and operational errors.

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

