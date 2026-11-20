import FWCore.ParameterSet.Config as cms
import argparse
import os
import re
import sys

EVENT_PATTERN = re.compile(r"^[0-9]+:[0-9]+:[0-9]+$")


def fail(message):
    print(f"Error: {message}")
    sys.exit(1)


def normalize_file_path(raw_path):
    path = raw_path.strip()

    if not path:
        return ""

    if path.startswith("root://") or path.startswith("file:"):
        return path

    if path.startswith("/"):
        return f"file:{path}"

    absolute = os.path.abspath(path)
    return f"file:{absolute}"


def parse_events_and_files(input_file, selected_events=None):
    seen_events = set()
    seen_files = set()
    event_ids = []
    input_files = []
    malformed_lines = 0

    with open(input_file, "r", encoding="utf-8") as handle:
        for line_number, raw_line in enumerate(handle, start=1):
            line = raw_line.strip()

            if not line or line.startswith("#"):
                continue

            parts = line.split(None, 1)
            if len(parts) != 2:
                print(
                    f"Warning: malformed line {line_number} in {input_file}: "
                    f"expected 'run:lumi:event file_path'"
                )
                malformed_lines += 1
                continue

            event_id, raw_file_path = parts
            if not EVENT_PATTERN.match(event_id):
                print(
                    f"Warning: invalid event id on line {line_number} in {input_file}: "
                    f"'{event_id}'"
                )
                malformed_lines += 1
                continue

            if selected_events is not None and event_id not in selected_events:
                continue

            normalized_path = normalize_file_path(raw_file_path)
            if not normalized_path:
                print(
                    f"Warning: empty file path on line {line_number} in {input_file}"
                )
                malformed_lines += 1
                continue

            if event_id not in seen_events:
                seen_events.add(event_id)
                event_ids.append(event_id)

            if normalized_path not in seen_files:
                seen_files.add(normalized_path)
                input_files.append(normalized_path)

    if malformed_lines > 0:
        print(f"Info: skipped {malformed_lines} malformed line(s) in {input_file}")

    return event_ids, input_files


argument_parser = argparse.ArgumentParser()
argument_parser.add_argument("events_file")
argument_parser.add_argument("output_file")
argument_parser.add_argument(
    "--event-group",
    metavar="EVENTS",
    help="comma-separated run:lumi:event IDs, optionally enclosed in brackets",
)
arguments = argument_parser.parse_args(sys.argv[1:])

events_file = arguments.events_file
output_file = arguments.output_file

selected_events = None
if arguments.event_group is not None:
    group = arguments.event_group.strip()
    if group.startswith("[") and group.endswith("]"):
        group = group[1:-1]
    group_events = [event_id.strip() for event_id in group.split(",")]
    if not all(EVENT_PATTERN.fullmatch(event_id) for event_id in group_events):
        argument_parser.error("--event-group requires comma-separated run:lumi:event IDs")
    selected_events = set(group_events)

if not os.path.isfile(events_file):
    fail(f"input file not found: {events_file}")

event_ids, input_files_list = parse_events_and_files(events_file, selected_events)

if selected_events is not None:
    missing_events = selected_events.difference(event_ids)
    if missing_events:
        fail(f"group events not found in {events_file}: {', '.join(sorted(missing_events))}")

if not event_ids:
    fail(f"no valid events found in {events_file}")

if not input_files_list:
    fail(f"no valid file paths found in {events_file}")

process = cms.Process("PickEvent")

# Configure message logger
process.load("FWCore.MessageService.MessageLogger_cfi")
process.MessageLogger.cerr.FwkReport.reportEvery = 1

print(f"Events to pick ({len(event_ids)}):")
for eid in event_ids:
    print(f"  - {eid}")

print(f"Searching in {len(input_files_list)} file(s):")
for f in input_files_list:
    print(f"  - {f}")

print(f"Input list file: {events_file}")
print(f"Output file: {output_file}")

process.source = cms.Source(
    "PoolSource",
    fileNames = cms.untracked.vstring(*input_files_list),
    eventsToProcess = cms.untracked.VEventRange(*event_ids),
)

process.maxEvents = cms.untracked.PSet(
    input = cms.untracked.int32(-1)
)

process.Out = cms.OutputModule(
    "PoolOutputModule",
    fileName = cms.untracked.string(output_file),
)

process.end = cms.EndPath(process.Out)
