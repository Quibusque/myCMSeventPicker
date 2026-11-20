#!/bin/bash

# Run event picking for all category files in a parent folder.
# Each category file must be named <category_name>_events_to_pick_with_files.txt.

set -u

usage() {
    cat <<EOF
Usage: $0 <parent_directory> [--event-group '[run:lumi:event,...]' ...]

Runs cmsRun pickMultipleEvents_cfg.py for each category file in <parent_directory>
that matches *_events_to_pick_with_files.txt at any depth.

Output file naming:
    outputs/<parent_directory_name>/<relative_subdir>/<category_name>.root

With event groups, run a separate cmsRun for each group in each category:
    outputs/<parent_directory_name>/<relative_subdir>/<category_name>_group_<N>.root
Only listed events and their associated files are read. All branches are retained.
EOF
}

require_cmsRun() {
    if command -v cmsRun >/dev/null 2>&1; then
        return 0
    fi

    echo "cmsRun is not in PATH."
    return 1
}

main() {
    local parent_dir parent_dir_abs parent_name script_dir picker_script output_root_dir
    local processed succeeded failed
    local events_file base_name category_name output_file relative_path relative_dir
    local group_index group_count grouped_output_file
    local -a event_files=() event_groups=() cmsrun_args=()

    if [ "$#" -lt 1 ]; then
        usage
        exit 1
    fi

    parent_dir="$1"
    shift

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --event-group)
                if [ "$#" -lt 2 ] || [[ "$2" == --* ]]; then
                    echo "Error: --event-group requires an event list."
                    usage
                    exit 1
                fi
                event_groups+=("$2")
                shift 2
                ;;
            *)
                echo "Error: unknown option '$1'."
                usage
                exit 1
                ;;
        esac
    done

    if [ ! -d "$parent_dir" ]; then
        echo "Error: parent directory '$parent_dir' does not exist."
        exit 1
    fi

    parent_dir_abs=$(cd "$parent_dir" && pwd)
    parent_name=$(basename "$parent_dir_abs")

    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    picker_script="$script_dir/pickMultipleEvents_cfg.py"
    output_root_dir="outputs/$parent_name"

    if [ ! -f "$picker_script" ]; then
        echo "Error: picker script not found: $picker_script"
        exit 1
    fi

    mkdir -p "$output_root_dir"

    require_cmsRun || exit 1

    processed=0
    succeeded=0
    failed=0
    group_count=${#event_groups[@]}
    if [ "$group_count" -eq 0 ]; then
        group_count=1
    fi

    mapfile -d '' event_files < <(find "$parent_dir_abs" -type f -name '*_events_to_pick_with_files.txt' -print0 | sort -z)

    for events_file in "${event_files[@]}"; do
        [ -f "$events_file" ] || continue
        base_name=$(basename "$events_file")
        category_name=${base_name%_events_to_pick_with_files.txt}
        relative_path=${events_file#"$parent_dir_abs"/}
        relative_dir=$(dirname "$relative_path")

        if [ "$relative_dir" = "." ]; then
            output_file="$output_root_dir/${category_name}.root"
        else
            output_file="$output_root_dir/$relative_dir/${category_name}.root"
        fi

        mkdir -p "$(dirname "$output_file")"

        for ((group_index = 0; group_index < group_count; group_index++)); do
            processed=$((processed + 1))
            cmsrun_args=()
            grouped_output_file="$output_file"
            if [ "${#event_groups[@]}" -gt 0 ]; then
                cmsrun_args=(--event-group "${event_groups[$group_index]}")
                grouped_output_file="${output_file%.root}_group_$((group_index + 1)).root"
            fi

            echo ""
            echo "Processing category: $category_name"
            echo "  Input : $events_file"
            echo "  Output: $grouped_output_file"

            if cmsRun "$picker_script" "$events_file" "$grouped_output_file" "${cmsrun_args[@]}"; then
                echo "  Status: SUCCESS"
                succeeded=$((succeeded + 1))
            else
                echo "  Status: FAILED"
                failed=$((failed + 1))
            fi
        done
    done

    echo ""
    echo "Batch summary"
    echo "  Picking jobs processed : $processed"
    echo "  Picking jobs succeeded : $succeeded"
    echo "  Picking jobs failed    : $failed"

    if [ "$processed" -eq 0 ]; then
        echo "Error: no files matching '*_events_to_pick_with_files.txt' found under '$parent_dir'."
        exit 1
    fi

    if [ "$failed" -gt 0 ]; then
        exit 2
    fi

    exit 0
}

main "$@"
