#!/bin/bash

# Search files containing selected run:lumi:event entries and write
# "run:lumi:event full_file_path" lines to *_events_to_pick_with_files.txt.

set -u

# Runtime configuration loaded from settings JSON.
REDIRECTOR=""
INSTANCE=""
declare -a DATASETS=()

usage() {
    cat <<EOF
Usage: $0 <directory>

Input directory must be a parent folder containing files named
    <category_name>_events_to_pick.txt
at any depth under the folder.
Each file must contain one event per line:
    run:lumi:event

The script loads DATASET(S), INSTANCE, and REDIRECTOR from a JSON file in the
input parent folder.
Expected file name:
    <parent_folder_name>_settings.json

Example:
    bash find_file_for_given_event.sh <parent_folder_name>
EOF
}

require_command() {
    local cmd="$1"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: required command '$cmd' not found in PATH."
        exit 1
    fi
}

ensure_valid_proxy() {
    local proxy_info
    proxy_info=$(voms-proxy-info 2>&1)

    if echo "$proxy_info" | grep -qiE "not available|Couldn't find a valid proxy"; then
        echo "Error: no valid VOMS proxy found."
        echo "Please run: voms-proxy-init -voms cms"
        exit 1
    fi
}

load_settings() {
    local input_dir="$1"
    local parent_name settings_file

    parent_name=$(basename "$input_dir")
    settings_file="$input_dir/${parent_name}_settings.json"

    if [ ! -f "$settings_file" ]; then
        echo "Error: settings file not found: $settings_file"
        echo "Expected in the parent folder (for example: myNiceEvents_settings.json)."
        exit 1
    fi

    mapfile -t DATASETS < <(jq -r '
        if (.DATASETS? | type) == "array" then .DATASETS[]
        elif (.DATASET? | type) == "array" then .DATASET[]
        elif (.DATASET? | type) == "string" then .DATASET
        else empty
        end
    ' "$settings_file")
    INSTANCE=$(jq -r '.INSTANCE // empty' "$settings_file")
    REDIRECTOR=$(jq -r '.REDIRECTOR // empty' "$settings_file")

    if [ "${#DATASETS[@]}" -eq 0 ] || [ -z "$INSTANCE" ] || [ -z "$REDIRECTOR" ]; then
        echo "Error: settings file '$settings_file' must define non-empty DATASET/DATASETS, INSTANCE, and REDIRECTOR."
        exit 1
    fi
}

main() {
    local parent_dir events_file output_file line run lumi event files file full_file found_any
    local dataset query_succeeded
    local base_name category_name
    local -a event_files
    declare -A event_files_seen=()

    if [ "$#" -ne 1 ]; then
        usage
        exit 1
    fi

    parent_dir="$1"
    found_any=0

    require_command dasgoclient
    require_command jq
    require_command voms-proxy-info

    if [ ! -d "$parent_dir" ]; then
        echo "Error: directory '$parent_dir' does not exist."
        exit 1
    fi

    ensure_valid_proxy

    load_settings "$parent_dir"

    mapfile -d '' event_files < <(find "$parent_dir" -type f -name '*_events_to_pick.txt' -print0 | sort -z)

    for events_file in "${event_files[@]}"; do
        [ -f "$events_file" ] || continue

        found_any=1

        base_name=$(basename "$events_file")
        category_name=${base_name%_events_to_pick.txt}
        output_file="$(dirname "$events_file")/${category_name}_events_to_pick_with_files.txt"

        : > "$output_file"

        echo "Processing events from $events_file"
        echo "Output will be written to $output_file"

        while IFS= read -r line || [ -n "$line" ]; do
            # Skip empty lines and comments.
            [ -z "$line" ] && continue
            [[ "$line" =~ ^[[:space:]]*# ]] && continue

            IFS=':' read -r run lumi event <<< "$line"

            if [ -z "${run:-}" ] || [ -z "${lumi:-}" ] || [ -z "${event:-}" ]; then
                echo "Warning: skipping malformed line '$line' (expected run:lumi:event)."
                continue
            fi

            echo "Processing event: $line (run=$run, lumi=$lumi, event=$event)"

            query_succeeded=0
            for dataset in "${DATASETS[@]}"; do
                if ! files=$(dasgoclient -query "file dataset=$dataset run=$run lumi=$lumi instance=$INSTANCE" 2>/dev/null); then
                    echo "Warning: DAS query failed for event $line in dataset $dataset"
                    continue
                fi

                query_succeeded=1

                # Usually one file is expected, but handle multiple matches safely.
                while IFS= read -r file || [ -n "$file" ]; do
                    [ -z "$file" ] && continue
                    full_file="${REDIRECTOR}${file}"
                    if [ -z "${event_files_seen[$line $full_file]+x}" ]; then
                        event_files_seen["$line $full_file"]=1
                        echo "$line $full_file" >> "$output_file"
                        echo "  Found: $full_file"
                    fi
                done <<< "$files"
            done

            if [ "$query_succeeded" -eq 0 ]; then
                echo "Warning: all DAS queries failed for event $line"
            elif ! grep -q "^$line " "$output_file"; then
                echo "Warning: no files found for event $line"
            fi
        done < "$events_file"

        echo "Done! Results written to $output_file"
    done

    if [ "$found_any" -eq 0 ]; then
        echo "Error: no files matching '*_events_to_pick.txt' found under '$parent_dir'."
        exit 1
    fi
}

main "$@"
