# My CMS Event Picker

Small scripts to pick selected CMS events into output ROOT files.

## Requirements

- CMSSW runtime available (`cmsenv` / `scramv1 runtime -sh`)
- `voms` proxy for DAS queries
- `dasgoclient`, `jq`, `condor_submit` (for corresponding scripts)

## Input Layout

Create one directory inside `inputs`, for example `inputs/myNiceEvents`.

Inside that directory:

1. Event lists named `<category_name>_events_to_pick.txt` (supported recursively at any depth)
2. Settings file named `<dir_name>_settings.json`

Example event list content follows format `run:lumi:event` e.g:
    
`725600:533:3279295356`

Example settings file content:

For one sample, use a string:

```json
{
  "DATASET": "/A/B/C",
  "INSTANCE": "prod/global",
  "REDIRECTOR": "root://cms-xrd-global.cern.ch/"
}
```

For multiple samples, use `DATASETS` as an array. `DATASET` may also be an
array for compatibility:

```json
{
  "DATASETS": ["/A/B/C", "/D/E/F"],
  "INSTANCE": "prod/global",
  "REDIRECTOR": "root://cms-xrd-global.cern.ch/"
}
```

Each event is queried in every listed sample, and all matching files are
written to the corresponding `*_events_to_pick_with_files.txt` file.

## Quickstart

Run

```bash
bash find_file_for_given_event.sh inputs/myNiceEvents
```
This builds `*_events_to_pick_with_files.txt` files from plain event lists.
The script scans recursively under the input directory and writes each output file
next to its source `*_events_to_pick.txt` file.

Once you have done that, you can run the picking locally or submit to Condor:

```bash
bash run_pick_multipleEvents_all.sh inputs/myNiceEvents
```

```bash
bash submit_to_condor.sh inputs/myNiceEvents
```


Outputs are written to:

`outputs/<input_dir_name>/<relative_subdir>/<category_name>.root`

For flat input layouts, this remains:

`outputs/<input_dir_name>/<category_name>.root`

### Separate event groups (local picking)

To keep events from incompatible input schemas in separate ROOT files, repeat
`--event-group` with a quoted comma-separated list of `run:lumi:event` IDs.
Surrounding brackets are optional:

```bash
bash run_pick_multipleEvents_all.sh inputs/selected_same_sign_events_HYB_analysis_AOD \
  --event-group '[357479:223:389145956]' \
  --event-group '[370497:587:1282429370]' \
  --event-group '[382799:570:1224208597]' \
  --event-group '[385728:6:11432824,385168:1355:3045527084]'
```

Each group runs in a separate `cmsRun` process and writes
`<category_name>_group_1.root`, `<category_name>_group_2.root`, etc., in the usual
output directory. Only the listed events and their associated input files are
read; events not included in a group are not picked. All branches are retained.
Files associated with events in the same group must still have compatible schemas.

The same groups are applied to every category file under the input directory.
Each group event must be present in each category's resolved event list; a missing
event fails that job. Without `--event-group`, the original single-output behavior
is unchanged, except that no branch-drop rules are applied.

For a single group, the config also accepts the option directly:

```bash
cmsRun pickMultipleEvents_cfg.py events_to_pick_with_files.txt group.root \
  --event-group '[357479:223:389145956]'
```

### Example layouts

```inputs/
└── myNiceEvents
    ├── myNiceEvents_settings.json
    ├── category1_events_to_pick.txt
    └── subdir
        ├── category2_events_to_pick.txt
        └── category3_events_to_pick.txt
```

will produce

```outputs/
└── myNiceEvents
    ├── category1.root
    └── subdir
        ├── category2.root
        └── category3.root
```
