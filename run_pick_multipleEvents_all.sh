#!/bin/bash

# Run event picking for all category files in a parent folder.
# Each category file must be named <category_name>_events_to_pick_with_files.txt.

set -u

usage() {
    cat <<EOF
Usage: $0 <parent_directory>

Runs cmsRun pickMultipleEvents_cfg.py for each category file in <parent_directory>
that matches *_events_to_pick_with_files.txt at any depth.

Output file naming:
    outputs/<parent_directory_name>/<relative_subdir>/<category_name>.root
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

    mapfile -d '' event_files < <(find "$parent_dir_abs" -type f -name '*_events_to_pick_with_files.txt' -print0 | sort -z)

    for events_file in "${event_files[@]}"; do
        [ -f "$events_file" ] || continue
        processed=$((processed + 1))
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

        echo ""
        echo "Processing category: $category_name"
        echo "  Input : $events_file"
        echo "  Output: $output_file"

        if cmsRun "$picker_script" "$events_file" "$output_file"; then
            echo "  Status: SUCCESS"
            succeeded=$((succeeded + 1))
        else
            echo "  Status: FAILED"
            failed=$((failed + 1))
        fi
    done

    echo ""
    echo "Batch summary"
    echo "  Categories processed   : $processed"
    echo "  Categories succeeded   : $succeeded"
    echo "  Categories failed      : $failed"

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
