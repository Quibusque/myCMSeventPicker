REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

EVENTS_FILE_NAME="events_to_pick.txt"
EVENTS_WITH_FILES_NAME="events_to_pick_with_files.txt"
SETTINGS_FILE_NAME="settings.json"

die() {
    echo "Error: $*" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command '$1' not found in PATH."
}

ensure_proxy() {
    require_command voms-proxy-info
    voms-proxy-info -exists >/dev/null 2>&1 || die "no valid VOMS proxy. Run: voms-proxy-init -voms cms"
}

# Usage: find_event_lists <dir> <file_name> <array_name>
find_event_lists() {
    local -n result="$3"
    mapfile -d '' result < <(find "$1" -type f -name "$2" -print0 | sort -z)
    [ "${#result[@]}" -gt 0 ] || die "no '$2' found under '$1'."
}
