#!/bin/bash

# Run event picking for one input file named:
#   <category_name>_events_to_pick_with_files.txt

set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
project_dir=$(cd "$script_dir/.." && pwd)

usage() {
    cat <<EOF
Usage: $0 <parent_directory> <events_to_pick_with_files.txt_relative_path>

Output file naming:
    outputs/<parent_directory_name>/<relative_subdir>/<category_name>.root
EOF
}

setup_cmssw_runtime() {
    local cmssw_src_dir

    [ -f /cvmfs/cms.cern.ch/cmsset_default.sh ] && source /cvmfs/cms.cern.ch/cmsset_default.sh

    if command -v cmsenv >/dev/null 2>&1 && cmsenv >/dev/null 2>&1; then
        return 0
    fi

    if ! command -v scramv1 >/dev/null 2>&1; then
        echo "Error: failed to setup CMSSW runtime (cmsenv/scramv1 unavailable)."
        return 1
    fi

    cmssw_src_dir=$(cd "$project_dir/.." && pwd)
    cd "$cmssw_src_dir" || return 1
    eval "$(scramv1 runtime -sh)" >/dev/null 2>&1 || return 1
    cd "$project_dir" || return 1
}

main() {
    local parent_dir parent_dir_abs events_file resolved_events_file
    local parent_name relative_path relative_dir base_name category_name
    local picker_script output_root_dir output_file

    if [ "$#" -ne 2 ]; then
        usage
        exit 1
    fi

    parent_dir="$1"
    events_file="$2"

    if [ ! -d "$parent_dir" ]; then
        echo "Error: parent directory '$parent_dir' does not exist."
        exit 1
    fi

    parent_dir_abs=$(cd "$parent_dir" && pwd)
    parent_name=$(basename "$parent_dir_abs")

    cd "$project_dir" || { echo "Failed to change directory to project root: $project_dir"; exit 1; }
    setup_cmssw_runtime || exit 1

    if [[ "$events_file" = /* ]]; then
        resolved_events_file="$events_file"
        if [[ "$resolved_events_file" == "$parent_dir_abs/"* ]]; then
            relative_path=${resolved_events_file#"$parent_dir_abs"/}
        else
            relative_path=$(basename "$resolved_events_file")
        fi
    else
        relative_path="$events_file"
        resolved_events_file="$parent_dir_abs/$events_file"
    fi

    if [ ! -f "$resolved_events_file" ]; then
        echo "Error: input file '$events_file' does not exist."
        echo "Resolved path: '$resolved_events_file'"
        exit 1
    fi

    base_name=$(basename "$relative_path")
    if [[ "$base_name" != *_events_to_pick_with_files.txt ]]; then
        echo "Error: input file must match '*_events_to_pick_with_files.txt'."
        exit 1
    fi

    relative_dir=$(dirname "$relative_path")
    category_name=${base_name%_events_to_pick_with_files.txt}

    picker_script="$project_dir/pickMultipleEvents_cfg.py"
    if [ "$relative_dir" = "." ]; then
        output_root_dir="$project_dir/outputs/$parent_name"
    else
        output_root_dir="$project_dir/outputs/$parent_name/$relative_dir"
    fi
    output_file="$output_root_dir/${category_name}.root"

    if [ ! -f "$picker_script" ]; then
        echo "Error: picker script not found: $picker_script"
        exit 1
    fi

    if ! command -v cmsRun >/dev/null 2>&1; then
        echo "Error: cmsRun is not in PATH."
        exit 1
    fi

    mkdir -p "$output_root_dir"

    echo ""
    echo "Processing category: $category_name"
    echo "  Input : $resolved_events_file"
    echo "  Output: $output_file"

    if cmsRun "$picker_script" "$resolved_events_file" "$output_file"; then
        echo "  Status: SUCCESS"
        exit 0
    fi

    echo "  Status: FAILED"
    exit 2
}

main "$@"