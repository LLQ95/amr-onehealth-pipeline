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
