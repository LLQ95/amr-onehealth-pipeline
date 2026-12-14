#!/bin/bash
# Shared helper functions for the reproducible AMR pipeline.

# Print a timestamped log message on stderr.
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >&2
}

# Activate a named conda environment in a portable way.
activate_env() {
    local env_name=$1
    # shellcheck disable=SC1091
    source "$CONDA_BASE/etc/profile.d/conda.sh"
    conda activate "$env_name"
}

# Write a sha256 checksum of a file.
checksum() {
    sha256sum "$1" | awk '{print $1}'
}

# Remove a path only when it lives inside the managed interim directory.
# This guards against accidental deletion outside the work area.
safe_cleanup() {
    local target=$1
    case "$target" in
        "$INTERIM_DIR"/*)
            rm -rf "$target"
            log "removed interim path $target"
            ;;
        *)
            log "refusing to remove path outside interim dir: $target"
            ;;
    esac
}

# Resolve the number of parallel workers according to the time window.
# The full core count is used between 00:00 and 08:00; the rest of the day
# is capped at 16 workers to share the host with other users.
n_jobs() {
    local cap=${DAYTIME_JOB_CAP:-16}
    local hour
    hour=$(date +%H)
    if [ "$hour" -lt 8 ]; then
        nproc
    else
        if [ "$cap" -lt "$(nproc)" ]; then echo "$cap"; else nproc; fi
    fi
}

# Return success when a file is non-empty and contains parseable JSON.
valid_json() {
    local path=$1
    [ -s "$path" ] || return 1
    python -c "import json,sys; json.load(open(sys.argv[1]))" "$path"
}

# Run a command until it succeeds or the attempt limit is reached. The wait
# between attempts grows linearly to ride out transient network failures.
# usage: retry <max_attempts> <base_delay_seconds> command [args...]
retry() {
    local max=$1 base_delay=$2
    shift 2
    local attempt=1
    while true; do
        if "$@"; then
            return 0
        fi
        if [ "$attempt" -ge "$max" ]; then
            log "command failed after $max attempts: $*"
            return 1
        fi
        log "attempt $attempt/$max failed; retrying in ${base_delay}s"
        sleep "$base_delay"
        attempt=$((attempt + 1))
    done
}
