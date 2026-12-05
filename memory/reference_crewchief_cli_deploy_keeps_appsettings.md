---
name: reference-crewchief-cli-deploy-keeps-appsettings
description: Deploying a CrewChief CLI publish on SMVMTR1 overwrites each cli folder's appsettings.json (DataFolder, pair SecretsFolder); exclude it or restore it
metadata:
  type: reference
---

SMVMTR1 has two CLI folders with their own `appsettings.json`:
- `C:\Deploy\CrewChief\cli`: `"DataFolder": "..\web\data"`.
- `C:\Deploy\CrewChief-Pair\cli` (Connect lane): `"DataFolder": "C:\Deploy\CrewChief-Pair\data"` and `"SecretsFolder": "C:\ProgramData\CrewChief-Pair\secrets"`.

A publish carries `"DataFolder": "data"` and no SecretsFolder. Copying it over a cli folder (happened twice: 12/03 and 12/04) silently points the CLI at an empty data folder and the pair lane at the wrong secrets. Deploy with `robocopy <publish> <cli> /E /XF appsettings.json`, or restore from `cli.before-20261203-full-machine\appsettings.json` right after. Lab runs pass `--data-folder` explicitly, so they hide the problem.
