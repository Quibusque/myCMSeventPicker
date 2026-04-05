#!/bin/bash

# Submit one Condor cluster from a parent folder.
# The submit file queues one job per *_events_to_pick_with_files.txt.

set -euo pipefail

usage() {
    cat <<EOF
Usage: $0 <parent_directory>

EOF
}

ensure_valid_proxy() {
    local proxy_info
    if ! proxy_info=$(voms-proxy-info 2>&1); then
        echo "Error: no valid VOMS proxy found."
        echo "$proxy_info"
        echo "Please run: voms-proxy-init -voms cms"
        exit 1
    fi

    if echo "$proxy_info" | grep -qiE "not available|Couldn't find a valid proxy"; then
        echo "Error: no valid VOMS proxy found."
        echo "Please run: voms-proxy-init -voms cms"
        exit 1
    fi
}

main() {
    local parent_dir parent_dir_abs parent_name script_dir submit_file condor_logs_dir manifest_file
    local events_file relative_path
    local -a event_files

    if [ "$#" -ne 1 ]; then
        usage
        exit 1
    fi

    parent_dir="$1"

    if [ ! -d "$parent_dir" ]; then
        echo "Error: parent directory '$parent_dir' does not exist."
        exit 1
    fi

    parent_dir_abs=$(cd "$parent_dir" && pwd)
    parent_name=$(basename "$parent_dir_abs")

    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    submit_file="$script_dir/condor/worker.sub"
    condor_logs_dir="$script_dir/condor/condor_logs"

    if ! command -v condor_submit >/dev/null 2>&1; then
        echo "Error: condor_submit is not in PATH."
        exit 1
    fi

    if [ ! -f "$submit_file" ]; then
        echo "Error: submit file not found: $submit_file"
        exit 1
    fi

    ensure_valid_proxy

    mkdir -p "$condor_logs_dir"

    cd "$script_dir"

    mapfile -d '' event_files < <(find "$parent_dir_abs" -type f -name '*_events_to_pick_with_files.txt' -print0 | sort -z)

    if [ "${#event_files[@]}" -eq 0 ]; then
        echo "Error: no files matching '*_events_to_pick_with_files.txt' found under '$parent_dir'."
        exit 1
    fi

    manifest_file=$(mktemp "$condor_logs_dir/events_manifest_${parent_name}_XXXXXX.txt")
    : > "$manifest_file"

    for events_file in "${event_files[@]}"; do
        relative_path=${events_file#"$parent_dir_abs"/}
        printf '%s\n' "$relative_path" >> "$manifest_file"
    done

    echo "Submitting with parent_dir=$parent_dir_abs"
    echo "Discovered ${#event_files[@]} input file(s) recursively"
    echo "Manifest: $manifest_file"

    condor_submit "condor/worker.sub" \
        -append "project_dir = $script_dir" \
        -append "parent_dir = $parent_dir_abs" \
        -append "events_manifest = $manifest_file"
}

main "$@"