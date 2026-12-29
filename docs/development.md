# Development and releases

[Project overview](../README.md) | [Configuration](configuration.md) | [Operations](operations.md) | [Development](development.md)

## Development checks

Python modules and the bundled dashboard live in `src/streamlink_recorder/`.
Shell workers and the entrypoint live in `src/`, container configuration in
`docker/`, dependency pins in `docker/dependencies/`, and CI/release tooling in `.github/`.
The `Dockerfile`, Compose sample, and `pyproject.toml` stay at the repository root.

### Local development

The package supports Python 3.11 and newer; the release image runs Python 3.12.
On Linux, install Bash, FFmpeg/ffprobe, ExifTool, jq, ShellCheck, Supervisor,
gosu, and util-linux using your OS package manager. Create a development environment:

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[dev]'
bash tests/run.sh
```

The editable installation makes `streamlink_recorder` available without modifying
`sys.path`. Use `python3 -m streamlink_recorder.media --help` or `recorder-media --help`
for the media CLI, and `bash src/recover.sh <job-directory>` for offline recovery.
The image installs the wheel once and keeps shell commands under
`/etc/streamlink/tools/`; documented Compose commands retain their paths.

Application tests and subprocesses use `python3` from the active environment.
Supervisor is a Debian service: its configuration checks use `/usr/bin/python3`
without importing the application into that interpreter. Set `SUPERVISOR_PYTHON`
if your OS provides Supervisor under another Python interpreter. Both sets of
checks run in the release image, with no extra test dependencies installed there.

### Building and testing the distribution

`pyproject.toml` declares the package metadata, CLI entry points, Python requirement,
and supported runtime dependency range. The Dockerfile pins the actual bundled
`websocket-client` version alongside Streamlink; `pip check` verifies the installed
application's dependency requirements. FFmpeg, rclone, Supervisor, and other OS
programs remain image dependencies.

Build a wheel and source distribution with `python -m build`. For an isolated
wheel check on Linux:

```sh
python3 -m venv test-artifacts/wheel-env
test-artifacts/wheel-env/bin/python -m pip install dist/*.whl
RECORDER_REQUIRE_WHEEL=true PATH="$PWD/test-artifacts/wheel-env/bin:$PATH" bash tests/run.sh --behavior-only
```

CI builds the application wheel in a separate Docker stage, installs it in the
release image, and runs the complete suite against that installation. Packaging
checks verify the CLI from another working directory, bundled HTML, import-safe
validation, and that the image resolves application code outside the checkout.

Tests use generated short media and mocked network/upload operations; they require
no service credentials. See [the test guide](../tests/README.md) for feature coverage,
container and permission checks, and checks that require live services or hardware.

Shell scripts and Go dependency lists use LF endings, enforced by `.gitattributes`
for Windows checkouts.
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
pinned in `docker/dependencies/go-modules.txt` and `docker/dependencies/uploader-modules.txt`; its upstream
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
