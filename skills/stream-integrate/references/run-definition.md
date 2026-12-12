# The Tier 2 run definition

Read this before a group's first Tier 2 run, when `Start-SuiteRun.ps1` prints `NO-RUN-DEFINITION` (exit 2), or when writing or changing a run definition or its `retestSetup`.

## Once per group

Each group needs `.streams\suites\<group>.run.json` before its first Tier 2 run (shape in `Start-SuiteRun.ps1`'s header). Activation and `Start-SuiteRun.ps1` copy a missing one from the newest other group's definition (`RUN-DEFINITION <group> from <file>`) and never overwrite an existing one. The copy changes only the `group` field, so before the group's first Tier 2 run check that the definition holds the parts below for this group, and correct it. When there is none to copy (`NO-RUN-DEFINITION`), write it. It holds:

- `copyIgnored`, for example `.env`, `.env.local`, `tests\Tests.E2E\.auth`;
- `setup`: `npm ci --prefix tests\Tests.E2E` (the snapshot never gets `node_modules`), then the solution build;
- `legs` in order: Tests.Unit, Tests.Web, Tests.Browser and Architecture as `kind: dotnet` with `--logger trx --results-directory {runDir}\<leg>`; Playwright as `kind: playwright` with `PLAYWRIGHT_JSON_OUTPUT_NAME={runDir}\Playwright\results.json` and `--reporter=json,line`;
- no `graders` key: a Tier 2 run never runs graders;
- `after`: redeploy web from main (`docker compose -f compose.yaml up -d --build --wait web`, `workDir: repo`).

## Deploy the snapshot before the legs

Playwright drives the running compose web (`SM_WEB_URL`, else `Speedy__Web__ExternalUrl` in `.env.local`, else `http://localhost:5310`), not the snapshot. A run whose web was deployed from an older tree accepts browser evidence for code it never ran. So end `setup` with two steps that run in the snapshot (no `workDir`):

- `web` = `docker compose -f compose.yaml up -d --build --wait web`. The project name is fixed in `compose.yaml`, so it replaces the same containers with images built from the snapshot's files.
- `web-image` = `docker compose -f compose.yaml images web`. Its log `setup.web-image.txt` records what was deployed.

`after` still redeploys web from main: the snapshot is reaped later and its `.auth` bind mount with it. The after steps run last, behind the flaky screen, which re-runs on the same snapshot; a Tier 3 retest runs them too. A `retestSetup` you write must end with the same two steps when the group has a Playwright leg.

## Visual variables for the Playwright leg

`tests\Tests.E2E\tests\visual\crewchief-look.spec.ts` refuses each of its two tests when its variable is missing (`requireEnv`), and its describe is serial, so a refused first test SKIPS the live-view test after it. Set them in the leg's own command:

- `SM_VISUAL_OUT` = `<repo>\.streams\logs\<group>.suites.{run}.visual`;
- `SM_LIVE_VIEW_OUT` = `<repo>\.streams\logs\<group>.suites.{run}.live-view`;
- `SM_MOCKUP_HOME` only when the owner's environment already sets it. Nothing in the tree records the mockup folder, so never invent one.

When `SM_MOCKUP_HOME` is unset, the first test fails on its named precondition. Record that once in `.streams\owner\questions.md` as an environment gap, never a fix task:

```
ESCALATE <task> | SM_MOCKUP_HOME unset | no safe default: the owner names the mockup folder
```
