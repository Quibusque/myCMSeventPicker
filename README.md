# My CMS Event Picker

Small scripts to pick selected CMS events into output ROOT files.

## Requirements

- CMSSW runtime available (`cmsenv` / `scramv1 runtime -sh`)
- `voms` proxy for DAS queries
- `dasgoclient`, `jq`, `condor_submit` (for corresponding scripts)

## Input Layout

Create one folder inside `inputs`, for example `inputs/myNiceEvents`.

Inside that folder:

1. Event lists named `<category_name>_events_to_pick.txt` (supported recursively at any depth)
2. Settings file named `<folder_name>_settings.json`

Example event list content follows format `run:lumi:event` e.g:
    
`725600:533:3279295356`

Example settings file content:

```json
{
  "DATASET": "/A/B/C",
  "INSTANCE": "prod/global",
  "REDIRECTOR": "root://cms-xrd-global.cern.ch/"
}
```

## Quickstart

Run

```bash
bash find_file_for_given_event.sh inputs/myNiceEvents
```
This builds `*_events_to_pick_with_files.txt` files from plain event lists.
The script scans recursively under the input folder and writes each output file
next to its source `*_events_to_pick.txt` file.

Once you have done that, you can run the picking locally or submit to Condor:

```bash
bash run_pick_multipleEvents_all.sh inputs/myNiceEvents
```

```bash
bash submit_to_condor.sh inputs/myNiceEvents
```


Outputs are written to:

`outputs/<input_folder_name>/<relative_subdir>/<category_name>.root`

For flat input layouts, this remains:

`outputs/<input_folder_name>/<category_name>.root`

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
