#!/bin/bash
# Run cmsRun on every events_to_pick_with_files.txt under <input_dir>.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

usage() {
    cat <<EOF
Usage: $0 <input_dir> [--event-group '[run:lumi:event,...]' ...]

Output: outputs/<input_name>/<subdir>/<dir_name>.root
With --event-group, one cmsRun per group: <dir_name>_group_<N>.root
EOF
    exit 1
}

main() {
    [ "$#" -ge 1 ] || usage
    local input_dir="$1"
    shift
    local -a event_groups=() events_files=() group_args=()

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --event-group)
                [[ "$#" -ge 2 && "$2" != --* ]] || { echo "Error: --event-group needs an event list" >&2; usage; }
                event_groups+=("$2")
                shift 2
                ;;
            *) echo "Error: unknown option '$1'" >&2; usage ;;
        esac
    done

    [ -d "$input_dir" ] || die "input directory '$input_dir' does not exist."
    require_command cmsRun

    local input_abs input_name output_root
    input_abs=$(cd "$input_dir" && pwd)
    input_name=$(basename "$input_abs")
    output_root="$REPO_DIR/outputs/$input_name"

    find_event_lists "$input_abs" "$EVENTS_WITH_FILES_NAME" events_files

    local n_groups=${#event_groups[@]} processed=0 failed=0
    local events_file events_dir rel_dir output_base output_file i
    [ "$n_groups" -gt 0 ] || n_groups=1

    for events_file in "${events_files[@]}"; do
        events_dir=$(dirname "$events_file")
        if [ "$events_dir" = "$input_abs" ]; then
            output_base="$output_root/$input_name"
        else
            rel_dir=${events_dir#"$input_abs"/}
            output_base="$output_root/$rel_dir/$(basename "$rel_dir")"
        fi
        mkdir -p "$(dirname "$output_base")"

        for ((i = 0; i < n_groups; i++)); do
            group_args=()
            output_file="$output_base.root"
            if [ "${#event_groups[@]}" -gt 0 ]; then
                group_args=(--event-group "${event_groups[$i]}")
                output_file="${output_base}_group_$((i + 1)).root"
            fi

            echo ""
            echo "Input : $events_file"
            echo "Output: $output_file"
            processed=$((processed + 1))
            if cmsRun "$REPO_DIR/scripts/pick_events_cfg.py" "$events_file" "$output_file" "${group_args[@]}"; then
                echo "Status: SUCCESS"
            else
                echo "Status: FAILED"
                failed=$((failed + 1))
            fi
        done
    done

    echo ""
    echo "Summary: $processed job(s), $((processed - failed)) succeeded, $failed failed"
    [ "$failed" -eq 0 ] || exit 2
}

main "$@"
