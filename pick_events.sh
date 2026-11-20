#!/bin/bash

set -euo pipefail
SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scripts"

usage() {
    cat <<EOF
Usage: $0 <input_dir> [--step find|pick|all] [--prefer eu|us] [--event-group '[run:lumi:event,...]' ...]

  --step         find: look up files in DAS and write events_to_pick_with_files.txt
                 pick: run cmsRun on existing events_to_pick_with_files.txt
                 all : both (default)
  --prefer       preferred redirector region (overrides settings.json)
  --event-group  write the listed events to a separate ROOT file (repeatable)
EOF
    exit 1
}

[ "$#" -ge 1 ] || usage
input_dir="$1"
shift

step=all
find_args=()
pick_args=()
while [ "$#" -gt 0 ]; do
    [ "$#" -ge 2 ] || usage
    case "$1" in
        --step) step="$2" ;;
        --prefer) find_args+=(--prefer "$2") ;;
        --event-group) pick_args+=(--event-group "$2") ;;
        *) echo "Error: unknown option '$1'" >&2; usage ;;
    esac
    shift 2
done

case "$step" in
    find) bash "$SCRIPTS_DIR/find_event_files.sh" "$input_dir" "${find_args[@]}" ;;
    pick) bash "$SCRIPTS_DIR/run_picking.sh" "$input_dir" "${pick_args[@]}" ;;
    all)
        bash "$SCRIPTS_DIR/find_event_files.sh" "$input_dir" "${find_args[@]}"
        bash "$SCRIPTS_DIR/run_picking.sh" "$input_dir" "${pick_args[@]}"
        ;;
    *) echo "Error: unknown step '$step'" >&2; usage ;;
esac
