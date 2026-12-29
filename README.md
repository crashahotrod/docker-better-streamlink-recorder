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
from Git. The Docker build context includes package metadata, runtime sources, security pins and
two platform-test helpers; local secrets, volumes and generated artifacts are excluded.

## Supported platforms

Published images support Linux/AMD64 and Linux/ARM64. Use Docker Compose and a
64-bit host OS. See [release and platform details](docs/development.md#releases-and-dependency-updates).

## Documentation

| Guide | Contents |
| --- | --- |
| [Configuration](docs/configuration.md) | Environment variables, extra arguments, GPUs, volumes and credentials |
| [Processing](docs/processing.md) | Pipeline, segmentation, audio, chat and chapters |
| [Operations](docs/operations.md) | Retries, recovery, retention, VOD catch-up and shutdown |
| [Integrations](docs/integrations.md) | YouTube uploads, cloud archives and notifications |
| [Monitoring](docs/monitoring.md) | Dashboard, health checks, status JSON and Prometheus |
| [Development](docs/development.md) | Package setup, tests, CI, releases and dependency updates |
| [Test guide](tests/README.md) | Detailed test coverage and integration checks |

## Environment variables

<a id="extra-arguments-and-streamlink-options"></a>

See [Extra arguments and Streamlink options](docs/configuration.md#extra-arguments-and-streamlink-options).

<a id="hardware-encoding"></a>

See [Hardware encoding](docs/configuration.md#hardware-encoding).

<a id="storage-retention-and-sidecars"></a>

See [Storage retention and sidecars](docs/configuration.md#storage-retention-and-sidecars).

See [Environment variables](docs/configuration.md#environment-variables).

## Processing behavior

<a id="continuous-youtube-segmentation"></a>

See [Continuous YouTube segmentation](docs/processing.md#continuous-youtube-segmentation).

See [Processing behavior](docs/processing.md#processing-behavior).

## Volumes and credentials

See [Volumes and credentials](docs/configuration.md#volumes-and-credentials).

## Retries and recovery

See [Retries and recovery](docs/operations.md#retries-and-recovery).

## Audio track selection and chat archives

See [Audio track selection and chat archives](docs/processing.md#audio-track-selection-and-chat-archives).

## Thumbnails and live chapters

See [Thumbnails and live chapters](docs/processing.md#thumbnails-and-live-chapters).

## Cloud archives with rclone

See [Cloud archives with rclone](docs/integrations.md#cloud-archives-with-rclone).

## Catch up a past Twitch VOD

See [Catch up a past Twitch VOD](docs/operations.md#catch-up-a-past-twitch-vod).

## Graceful container shutdown

See [Graceful container shutdown](docs/operations.md#graceful-container-shutdown).

## Status monitoring and notifications

<a id="http-dashboard"></a>

See [HTTP dashboard](docs/monitoring.md#http-dashboard).

<a id="prometheus-metrics"></a>

See [Prometheus metrics](docs/monitoring.md#prometheus-metrics).

<a id="discord-role-mentions-and-threads"></a>

See [Discord role mentions and threads](docs/integrations.md#discord-role-mentions-and-threads).

<a id="notification-providers"></a>

See [Notification providers](docs/integrations.md#notification-providers).

<a id="json-status-exporter-statusjson"></a>

See [JSON status exporter (`status.json`)](docs/monitoring.md#json-status-exporter-statusjson).

<a id="discord-monitor-webhook-and-alerts"></a>

See [Discord monitor webhook and alerts](docs/integrations.md#discord-monitor-webhook-and-alerts).

<a id="persistent-status-message"></a>

See [Persistent status message](docs/integrations.md#persistent-status-message).

<a id="operational-event-alerts"></a>

See [Operational event alerts](docs/integrations.md#operational-event-alerts).

See [Status monitoring and notifications](docs/monitoring.md#status-monitoring-and-notifications).

## Development checks

See [Development checks](docs/development.md#development-checks).

## Releases and dependency updates

See [Releases and dependency updates](docs/development.md#releases-and-dependency-updates).

## License

Project source is available under the [MIT License](LICENSE). Bundled dependencies
retain their respective licenses. Uploader build provenance, module versions and
license notices are included at `/usr/share/doc/youtubeuploader` in the image.
