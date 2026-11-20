#!/bin/bash
# For every events_to_pick.txt under <input_dir>, look up the files holding each
# event in DAS and write events_to_pick_with_files.txt next to it.

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

EU_REDIRECTOR="root://xrootd-cms.infn.it/"
US_REDIRECTOR="root://cmsxrootd.fnal.gov/"
EU_SITE_REGEX='_(CH|DE|ES|FR|IT|UK|BE|PL|PT|EE|FI|AT|GR|HU|CZ|SK|NL|RO|BG|IE|SE|DK)_'
US_SITE_REGEX='_US_'

usage() {
    cat <<EOF
Usage: $0 <input_dir> [--prefer eu|us]

  --prefer   redirector region to use when a file is available there
             (overrides REDIRECTOR_PREFERENCE in settings.json, default EU)
EOF
    exit 1
}

declare -a DATASETS=()
INSTANCE=""
PREFERENCE=""
FALLBACK_REDIRECTOR=""
declare -A REDIRECTOR_CACHE=()

load_settings() {
    local settings_file="$1/$SETTINGS_FILE_NAME"
    [ -f "$settings_file" ] || die "settings file not found: $settings_file"

    mapfile -t DATASETS < <(jq -r '
        if (.DATASETS? | type) == "array" then .DATASETS[]
        elif (.DATASET? | type) == "array" then .DATASET[]
        elif (.DATASET? | type) == "string" then .DATASET
        else empty
        end
    ' "$settings_file")
    INSTANCE=$(jq -r '.INSTANCE // empty' "$settings_file")
    FALLBACK_REDIRECTOR=$(jq -r '.REDIRECTOR // "root://cms-xrd-global.cern.ch/"' "$settings_file")
    if [ -z "$PREFERENCE" ]; then
        PREFERENCE=$(jq -r '.REDIRECTOR_PREFERENCE // "EU"' "$settings_file")
    fi
    PREFERENCE=${PREFERENCE^^}

    [ "${#DATASETS[@]}" -gt 0 ] || die "$settings_file must define DATASET or DATASETS."
    [ -n "$INSTANCE" ] || die "$settings_file must define INSTANCE."
    [[ "$PREFERENCE" == EU || "$PREFERENCE" == US ]] || die "redirector preference must be EU or US, got '$PREFERENCE'."
}

query_sites() {
    local store_path="$1" attempt
    for attempt in 1 2 3; do
        if dasgoclient -query "site file=$store_path" 2>/dev/null; then
            return 0
        fi
        sleep 2
    done
    echo "Warning: DAS site query failed for $store_path" >&2
    return 1
}

# Sets REDIRECTOR for the given /store path, cached per path.
choose_redirector() {
    local store_path="$1" sites preferred_regex preferred other_regex other

    if [ -n "${REDIRECTOR_CACHE[$store_path]+x}" ]; then
        REDIRECTOR=${REDIRECTOR_CACHE[$store_path]}
        return
    fi

    if [ "$PREFERENCE" = EU ]; then
        preferred_regex=$EU_SITE_REGEX; preferred=$EU_REDIRECTOR
        other_regex=$US_SITE_REGEX;     other=$US_REDIRECTOR
    else
        preferred_regex=$US_SITE_REGEX; preferred=$US_REDIRECTOR
        other_regex=$EU_SITE_REGEX;     other=$EU_REDIRECTOR
    fi

    sites=$(query_sites "$store_path") || sites=""
    if grep -qE "$preferred_regex" <<< "$sites"; then
        REDIRECTOR=$preferred
    elif grep -qE "$other_regex" <<< "$sites"; then
        REDIRECTOR=$other
    else
        echo "Warning: no EU/US site found for $store_path, using $FALLBACK_REDIRECTOR" >&2
        REDIRECTOR=$FALLBACK_REDIRECTOR
    fi
    REDIRECTOR_CACHE[$store_path]=$REDIRECTOR
}

process_events_file() {
    local events_file="$1"
    local output_file line run lumi event dataset files store_path n_found
    local -A seen=()

    output_file="$(dirname "$events_file")/$EVENTS_WITH_FILES_NAME"
    : > "$output_file"
    echo "Processing $events_file"

    while IFS= read -r line || [ -n "$line" ]; do
        line=${line//[[:space:]]/}
        [[ -z "$line" || "$line" == \#* ]] && continue

        IFS=':' read -r run lumi event <<< "$line"
        if [[ ! "$run" =~ ^[0-9]+$ || ! "$lumi" =~ ^[0-9]+$ || ! "$event" =~ ^[0-9]+$ ]]; then
            echo "Warning: skipping malformed line '$line' (expected run:lumi:event)" >&2
            continue
        fi

        n_found=0
        for dataset in "${DATASETS[@]}"; do
            if ! files=$(dasgoclient -query "file dataset=$dataset run=$run lumi=$lumi instance=$INSTANCE" 2>/dev/null); then
                echo "Warning: DAS file query failed for $line in $dataset" >&2
                continue
            fi
            while IFS= read -r store_path; do
                [ -n "$store_path" ] || continue
                n_found=$((n_found + 1))
                [ -z "${seen["$line $store_path"]+x}" ] || continue
                seen["$line $store_path"]=1
                choose_redirector "$store_path"
                echo "$line ${REDIRECTOR}${store_path}" >> "$output_file"
                echo "  $line -> ${REDIRECTOR}${store_path}"
            done <<< "$files"
        done

        [ "$n_found" -gt 0 ] || echo "Warning: no files found for event $line" >&2
    done < "$events_file"

    echo "Wrote $output_file"
}

main() {
    [ "$#" -ge 1 ] || usage
    local input_dir="$1" events_file
    local -a events_files=()
    shift

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --prefer) [ "$#" -ge 2 ] || usage; PREFERENCE="$2"; shift 2 ;;
            *) echo "Error: unknown option '$1'" >&2; usage ;;
        esac
    done

    [ -d "$input_dir" ] || die "input directory '$input_dir' does not exist."
    require_command dasgoclient
    require_command jq
    ensure_proxy
    load_settings "$input_dir"
    echo "Redirector preference: $PREFERENCE"

    find_event_lists "$input_dir" "$EVENTS_FILE_NAME" events_files
    for events_file in "${events_files[@]}"; do
        process_events_file "$events_file"
    done
}

main "$@"
