#!/bin/bash
# Negative cases deliberately log failures; assertions verify retained inputs.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
SRC="$ROOT/src"
# shellcheck source=../src/encode.sh
source "$SRC/encode.sh"
# shellcheck source=../src/upload.sh
source "$SRC/upload.sh"
TEST_ROOT=$(mktemp -d)
cleanup() {
    local status=$?
    if (( status != 0 )) && [[ -n "${TEST_ARTIFACT_DIR:-}" ]]; then
        mkdir -p -- "$TEST_ARTIFACT_DIR/pipeline"
        cp -a -- "$TEST_ROOT/." "$TEST_ARTIFACT_DIR/pipeline/"
    fi
    find "$TEST_ROOT" -depth -delete
}
trap cleanup EXIT
export MODE=twitch CHANNEL=test SCRATCH_ROOT="$TEST_ROOT/scratch" STORAGE_DIR="$TEST_ROOT/storage"
export UPLOAD_BOT_NAME=test
pipeline_init
python3 "$ROOT/tests/generate_media_fixtures.py" --intro-seconds 1 --main-seconds 1 --output "$TEST_ROOT/fixtures"
ffmpeg() { [[ "${FAIL_STAGE:-}" != encode ]] && command ffmpeg "$@"; }
exiftool() { [[ "${FAIL_STAGE:-}" != metadata ]] && command exiftool "$@"; }
ln() {
    if [[ "${FAIL_STAGE:-}" == second-part && "${!#}" == *part-0002.mp4 ]]; then return 1; fi
    command ln "$@"
}
cp() {
    if [[ "${FAIL_STAGE:-}" == copy ]]; then
        printf 'partial copy' > "${!#}"
        echo 'No space left on device' >&2
        return 1
    fi
    command cp "$@"
}
new_job() {
    local fixture="${1:-control-single-init.mp4}" stage="${2:-encode}"
    REMUX=true UPLOAD=false ENCODE=true new_recording_job $'title " \\ cafe\nnew line' test 123
    cp -- "$TEST_ROOT/fixtures/$fixture" "$RECORDING_JOB/capture.bin"
    complete_recording "$RECORDING_JOB"
    JOB="$WORK_DIR/normalize/${RECORDING_JOB##*/}"
    ensure_normalized_job "$JOB"
    advance_job "$JOB" "$stage"
    JOB="$WORK_DIR/$stage/${JOB##*/}"
}
for FAIL_STAGE in encode metadata; do
    new_job
    if encode_job "$JOB"; then echo "Unexpected success: $FAIL_STAGE" >&2; exit 1; fi
    [[ -s "$JOB/capture.bin" ]]
    mv -- "$JOB" "$TEST_ROOT/failed-$FAIL_STAGE"
done
unset FAIL_STAGE
new_job
final=$(part_destination "$JOB" 0001 mp4)
ENCODE_EXTRA_ARGS='-vf "scale=160:90, setsar=1" -metadata "comment=Quoted café metadata"' encode_job "$JOB"
[[ ! -d "$JOB" ]]
[[ $(ffprobe -v error -show_entries format_tags=comment -of default=nw=1:nk=1 "$final") == 'Quoted café metadata' ]]
# A real CPU fallback passes normal verification even with fatal hardware stderr.
ffmpeg() {
    if [[ " $* " == *' -c:v h264_vaapi '* ]]; then
        echo 'Error while opening encoder: DRM device unavailable' >&2
        return 1
    fi
    command ffmpeg "$@"
}
new_job
final=$(part_destination "$JOB" 0001 mp4)
ENCODE_ACCEL=vaapi ENCODE_FALLBACK_CPU=true encode_job "$JOB"
[[ ! -d "$JOB" && -s "$final" ]]
[[ $(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of default=nw=1:nk=1 "$final") == h264 ]]
ffmpeg() { [[ "${FAIL_STAGE:-}" != encode ]] && command ffmpeg "$@"; }
# Existing unrelated destinations are never replaced.
new_job
final=$(part_destination "$JOB" 0001 mp4)
printf 'other recording' > "$final"
if encode_job "$JOB"; then echo 'Collision unexpectedly succeeded' >&2; exit 1; fi
[[ -s "$JOB/capture.bin" && $(cat "$final") == 'other recording' ]]
mv -- "$JOB" "$TEST_ROOT/collision"
# Partial publication retains capture and resumes from the first part's receipt.
new_job duplicate-changed-codec.mp4 publish
FAIL_STAGE=second-part
if publish_recording "$JOB"; then echo 'Partial publication accepted' >&2; exit 1; fi
[[ -s "$JOB/capture.bin" ]]
first=$(part_destination "$JOB" 0001 mp4)
before=$(file_hash "$first")
unset FAIL_STAGE
publish_recording "$JOB"
[[ ! -d "$JOB" && $(file_hash "$first") == "$before" ]]
invoke_uploader() {
    local filename=''
    while (($#)); do
        if [[ "$1" == -filename ]]; then filename="$2"; fi
        shift
    done
    printf '%s\n' "${filename##*/}" >> "$TEST_ROOT/uploads"
    [[ "${FAIL_UPLOAD:-false}" != true || "$filename" != */0002.mp4 ]]
}
# Each upload has its own receipt and retry state survives worker restarts.
new_job duplicate-changed-codec.mp4 upload
FAIL_UPLOAD=true
run_queue_once upload upload_job
[[ -f "$JOB/parts/0001.uploaded" && ! -f "$JOB/parts/0002.uploaded" && -s "$JOB/capture.bin" ]]
[[ $(wc -l < "$TEST_ROOT/uploads") -eq 2 && -f "$JOB/upload.retry-at" ]]
FAIL_UPLOAD=false
run_queue_once upload upload_job
[[ $(wc -l < "$TEST_ROOT/uploads") -eq 2 ]]
printf '0\n' > "$JOB/upload.retry-at"
run_queue_once upload upload_job
[[ $(wc -l < "$TEST_ROOT/uploads") -eq 3 ]]
[[ ! -d "$JOB" && -f "$WORK_DIR/encode/${JOB##*/}/parts/0002.uploaded" ]]
encode_job "$WORK_DIR/encode/${JOB##*/}"
# A handoff collision after upload doesn't cause a duplicate remote upload.
new_job control-single-init.mp4 upload
mkdir -- "$WORK_DIR/encode/${JOB##*/}"
if upload_job "$JOB"; then echo 'Handoff collision accepted' >&2; exit 1; fi
[[ -f "$JOB/parts/0001.uploaded" ]]
calls=$(wc -l < "$TEST_ROOT/uploads")
rmdir -- "$WORK_DIR/encode/${JOB##*/}"
upload_job "$JOB"
[[ $(wc -l < "$TEST_ROOT/uploads") -eq "$calls" ]]
# Locks exclude competing workers and a completed stage isn't processed twice.
new_job control-single-init.mp4 upload
calls=$(wc -l < "$TEST_ROOT/uploads")
(
    exec 8> "$WORK_DIR/upload.lock"
    flock -n 8
    run_queue_once upload upload_job
)
[[ -d "$JOB" && $(wc -l < "$TEST_ROOT/uploads") -eq "$calls" ]]
run_queue_once upload upload_job
run_queue_once upload upload_job
[[ ! -d "$JOB" && $(wc -l < "$TEST_ROOT/uploads") -eq $((calls + 1)) ]]
# Crash recovery can finish from committed receipts without re-encoding.
new_job
input=$(part_file "$JOB" 0001)
publish_part "$JOB" 0001 "$input"
FAIL_STAGE=encode encode_job "$JOB"
[[ ! -d "$JOB" ]]
# Legacy success receipts require reconciliation; partial writers stay active.
REMUX=false UPLOAD=false ENCODE=false new_recording_job legacy test 2
cp -- "$TEST_ROOT/fixtures/control-single-init.mp4" "$RECORDING_JOB/media.ts"
touch "$RECORDING_JOB/uploaded"
complete_recording "$RECORDING_JOB"
JOB="$WORK_DIR/normalize/${RECORDING_JOB##*/}"
run_queue_once normalize normalize_job
[[ -s "$WORK_DIR/quarantine/${JOB##*/}/media.ts" ]]
new_recording_job partial test 3
printf 'partial' > "$RECORDING_JOB/capture.bin"
recover_completed_recordings
[[ -d "$RECORDING_JOB" ]]
# Capture failures retain bytes in active, without a completion marker.
# shellcheck source=../src/download.sh
source "$SRC/download.sh"
streamlink() {
    while (($#)); do
        if [[ "$1" == --output ]]; then printf 'partial capture' > "$2"; return 1; fi
        shift
    done
    return 1
}
mkdir -p "$TEST_ROOT/bin"
printf '#!/bin/bash\nstreamlink "$@"\n' > "$TEST_ROOT/bin/streamlink"
chmod +x "$TEST_ROOT/bin/streamlink"
export -f streamlink
export PATH="$TEST_ROOT/bin:$PATH"
if record_stream interrupted test 4; then echo 'Interrupted capture accepted' >&2; exit 1; fi
[[ -s "$RECORDING_JOB/capture.bin" && ! -f "$RECORDING_JOB/completed" ]]
AUTO_RECOVER_INTERRUPTED=true recover_completed_recordings
[[ -f "$WORK_DIR/normalize/${RECORDING_JOB##*/}/completed" ]]
AUTO_RECOVER_INTERRUPTED=true
if record_stream interrupted-auto test 44; then echo 'Interrupted capture accepted' >&2; exit 1; fi
[[ -f "$WORK_DIR/normalize/${RECORDING_JOB##*/}/completed" ]]
unset AUTO_RECOVER_INTERRUPTED
# Offline recovery writes candidates beside the input and refuses an old manifest.
REMUX=true UPLOAD=false ENCODE=false new_recording_job recovery test 5
cp -- "$TEST_ROOT/fixtures/control-single-init.mp4" "$RECORDING_JOB/capture.bin"
original=$(file_hash "$RECORDING_JOB/capture.bin")
complete_recording "$RECORDING_JOB"
JOB="$WORK_DIR/normalize/${RECORDING_JOB##*/}"
advance_job "$JOB" quarantine
JOB="$WORK_DIR/quarantine/${JOB##*/}"
bash "$SRC/recover.sh" "$JOB"
JOB="$WORK_DIR/normalize/${JOB##*/}"
[[ -f "$JOB/normalized.json" && $(file_hash "$JOB/capture.bin") == "$original" ]]
if bash "$SRC/recover.sh" "$JOB"; then echo 'Existing manifest overwritten' >&2; exit 1; fi
[[ $(file_hash "$JOB/capture.bin") == "$original" ]]

# Validation applies to old pending jobs at every consumer boundary.
calls=$(wc -l < "$TEST_ROOT/uploads")
for stage in normalize upload encode publish; do
    UPLOAD=true ENCODE=true REMUX=true new_recording_job corrupt test 6
    cp -- "$TEST_ROOT/fixtures/mismatched-first-init.mp4" "$RECORDING_JOB/capture.bin"
    original=$(file_hash "$RECORDING_JOB/capture.bin")
    complete_recording "$RECORDING_JOB"
    JOB="$WORK_DIR/normalize/${RECORDING_JOB##*/}"
    if [[ "$stage" != normalize ]]; then advance_job "$JOB" "$stage"; JOB="$WORK_DIR/$stage/${JOB##*/}"; fi
    case "$stage" in
        normalize) consumer=normalize_job ;;
        upload) consumer=upload_job ;;
        encode) consumer=encode_job ;;
        publish) consumer=publish_recording ;;
    esac
    if "$consumer" "$JOB"; then echo "Corrupt input promoted from $stage" >&2; exit 1; fi
    JOB="$WORK_DIR/quarantine/${JOB##*/}"
    [[ -s "$JOB/validation.json" && $(file_hash "$JOB/capture.bin") == "$original" ]]
    [[ ! -f "$JOB/normalized.json" && ! -f "$JOB/parts/0001.uploaded" ]]
done
[[ $(wc -l < "$TEST_ROOT/uploads") -eq "$calls" ]]

# A partial destination copy must be retried from the unchanged source.
new_job control-single-init.mp4 publish
original=$(file_hash "$JOB/capture.bin")
FAIL_STAGE=copy
if publish_recording "$JOB"; then echo 'Partial copy published' >&2; exit 1; fi
[[ $(file_hash "$JOB/capture.bin") == "$original" && ! -f "$JOB/parts/0001.published.sha256" ]]
unset FAIL_STAGE
publish_recording "$JOB"
[[ ! -d "$JOB" ]]

# Damaged bookkeeping cannot publish one part and then discard another period.
new_job duplicate-changed-codec.mp4 publish
original=$(file_hash "$JOB/capture.bin")
jq '.parts |= .[:-1]' "$JOB/normalized.json" > "$JOB/manifest.tmp"
mv -- "$JOB/manifest.tmp" "$JOB/normalized.json"
if publish_recording "$JOB"; then echo 'Incomplete manifest published' >&2; exit 1; fi
JOB="$WORK_DIR/quarantine/${JOB##*/}"
[[ $(file_hash "$JOB/capture.bin") == "$original" && -s "$JOB/parts/0002.mp4" ]]

# Changed final bytes invalidate the saved receipt and prevent source cleanup.
new_job duplicate-changed-codec.mp4 publish
publish_part "$JOB" 0001 "$(part_file "$JOB" 0001)"
final=$(part_destination "$JOB" 0001 mp4)
cp -- "$final" "$TEST_ROOT/committed.mp4"
printf 'changed' >> "$final"
if publish_recording "$JOB"; then echo 'Changed final accepted' >&2; exit 1; fi
[[ -s "$JOB/capture.bin" && ! -f "$JOB/parts/0002.published.sha256" ]]
cp -- "$TEST_ROOT/committed.mp4" "$final"
publish_recording "$JOB"
[[ ! -d "$JOB" ]]

# Cleanup interrupted after atomic retirement resumes without reprocessing media.
new_job control-single-init.mp4 publish
cleanup_definition=$(declare -f cleanup_retired_job)
cleanup_retired_job() { return 1; }
if publish_recording "$JOB"; then echo 'Interrupted cleanup reported success' >&2; exit 1; fi
retired="${JOB%/*}/.completed.${JOB##*/}"
[[ ! -d "$JOB" && -s "$retired/capture.bin" ]]
rm -- "$retired/normalized.json"
eval "$cleanup_definition"
run_queue_once publish publish_recording
[[ ! -d "$retired" ]]
# Windows safe filenames flag behavior:
# Default behavior keeps valid Linux characters in stem, only replacing / with -
default_stem=''
WINDOWS_SAFE_FILENAMES=false new_recording_job $'unsafe:title "with" <special> *chars* / and \\ backslash | and ?' 'Author/Name:Test?' 801
read_field "$RECORDING_JOB/stem" default_stem
[[ "$default_stem" == 'Author-Name:Test? - s'*' - unsafe:title "with" <special> *chars* - and \ backslash | and ? - {edition-twitch} - 801-'* ]]

# When WINDOWS_SAFE_FILENAMES=true, reserved Windows characters (<>:"/\|?* and control chars) are replaced with -
win_stem=''
WINDOWS_SAFE_FILENAMES=true new_recording_job $'unsafe:title "with" <special> *chars* / and \\ backslash | and ? and \x01\x1f' 'Author/Name:Test?' 802
read_field "$RECORDING_JOB/stem" win_stem
python3 - "$win_stem" <<'PY'
import re, sys
stem = sys.argv[1]
assert not re.search(r'[\x00-\x1f\x7f<>:"/\\|?*]', stem), f"Forbidden chars found in: {stem}"
PY
[[ "$win_stem" == 'Author-Name-Test- - s'*' - unsafe-title -with- -special- -chars- - and - backslash - and - and -- - {edition-twitch} - 802-'* ]]

# Singular alias WINDOWS_SAFE_FILENAME=true behaves identically
alias_stem=''
WINDOWS_SAFE_FILENAMES='' WINDOWS_SAFE_FILENAME=true new_recording_job 'Title: Test?' 'Author:Name' 803
read_field "$RECORDING_JOB/stem" alias_stem
[[ "$alias_stem" == 'Author-Name - s'*' - Title- Test- - {edition-twitch} - 803-'* ]]

# part_destination produces a Windows safe path when WINDOWS_SAFE_FILENAMES=true
printf '{"parts":[{"id":"0001"}]}\n' > "$RECORDING_JOB/normalized.json"
win_final=$(WINDOWS_SAFE_FILENAMES=true part_destination "$RECORDING_JOB" 0001 mp4)
python3 - "$win_final" <<'PY'
import pathlib, re, sys
filename = pathlib.Path(sys.argv[1]).name
assert not re.search(r'[\x00-\x1f\x7f<>:"/\\|?*]', filename), f"Forbidden chars in destination: {filename}"
PY

printf 'PASS: retained inputs, per-part receipts, retries, locks and crash recovery\n'
