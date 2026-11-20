# CMS Event Picker

Extract a list of CMS events (`run:lumi:event`) from a dataset into ROOT files.

## Requirements

```bash
cmsenv                      # inside a CMSSW release
voms-proxy-init -voms cms   # valid grid proxy
```

`dasgoclient`, `jq` and `cmsRun` must be in `PATH` (they are after `cmsenv` on lxplus).

## Input

Create a directory under `inputs/` containing:

```
inputs/myNiceEvents/
├── settings.json
├── events_to_pick.txt
└── sub/                    optional, any depth
    └── events_to_pick.txt
```

Every directory holding an `events_to_pick.txt` is picked into its own ROOT file.
`settings.json` is only needed in the top directory.

`events_to_pick.txt`: one event per line, `#` lines are ignored.

```
386941:9:23662007
386941:10:24463360
```

`settings.json`:

```json
{
  "DATASETS": ["/A/B/C", "/D/E/F"],
  "INSTANCE": "prod/global",
  "REDIRECTOR_PREFERENCE": "EU"
}
```

| Key | Required | Meaning |
|---|---|---|
| `DATASETS` (or `DATASET`) | yes | dataset(s) to search, every event is looked up in all of them |
| `INSTANCE` | yes | DBS instance, e.g. `prod/global`, `prod/phys03` |
| `REDIRECTOR_PREFERENCE` | no | `EU` (default) or `US` |
| `REDIRECTOR` | no | fallback when DAS reports no EU/US site for a file (default `root://cms-xrd-global.cern.ch/`) |

A ready-to-copy example is in [examples/myNiceEvents](examples/myNiceEvents).

## Run

```bash
bash pick_events.sh inputs/myNiceEvents
```

This runs two steps:

1. **find**: queries DAS for the file holding each event, chooses the redirector
   (preferred region if the file is hosted there, otherwise the other region,
   otherwise the fallback) and writes `events_to_pick_with_files.txt` next to each
   `events_to_pick.txt`.
2. **pick**: runs `cmsRun scripts/pick_events_cfg.py` for each of those files.

Options:

```bash
--step find|pick|all   # run only one step, e.g. --step pick to re-run cmsRun without DAS queries
--prefer eu|us         # override REDIRECTOR_PREFERENCE
--event-group '[run:lumi:event,...]'   # repeatable, see below
```

## Output

```
outputs/myNiceEvents/
├── myNiceEvents.root
└── sub/
    └── sub.root
```

Each ROOT file is named after the directory its `events_to_pick.txt` is in.
`outputs/` is always inside this repository, wherever you run from.

### Event groups

Events whose input files have incompatible schemas can be written to separate files:

```bash
bash pick_events.sh inputs/myNiceEvents --step pick \
  --event-group '[357479:223:389145956]' \
  --event-group '[385728:6:11432824,385168:1355:3045527084]'
```

Each group is a separate `cmsRun` and produces `<name>_group_1.root`, `<name>_group_2.root`, ...
The groups apply to every `events_to_pick.txt` under the input directory, and every
group event must be present in each of them.
