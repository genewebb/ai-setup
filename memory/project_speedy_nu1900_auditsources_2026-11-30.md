---
name: project-speedy-nu1900-auditsources-2026-11-30
description: "Gene's 2026-11-30 ruling - NU1900 must not fail the Speedy build; fix is NuGet.config auditSources = nuget.org (row G30.T004, moved to G41)"
metadata:
  node_type: memory
  type: project
  originSessionId: f21c7427-c93f-4602-92a1-0ef13abca47d
  modified: 2026-12-04T23:54:18.171Z
---

On 2026-11-30 (14:57-15:05 EST, stream-plan chat), Gene ruled that NU1900 is acceptable and must not fail the speedmerchants build.

- NU1900 means "the audit could not get vulnerability data". It does not mean a vulnerability was found; those are NU1901 to NU1904. Gene first read it as a vulnerability warning, so state the difference when the code comes up again.
- WarningsNotAsErrors in Directory.Build.props is not allowed: AnalyzerSettingsCensusTests (tests/Tests.Architecture, about :1100-1104) rejects any warning-policy setting there, under REQ-ENGPRAC-066.
- Chosen route: an `<auditSources>` section in NuGet.config that names nuget.org only. Probe on SDK 10.0.401: restore of Tests.Unit exits 0, with no NU1900.
- Fix row G30.T004 was moved to G41 because G30 is frozen in .streams\config.json focus.frozen. The integrator was asked to land it first.
- Root cause FIXED on 2026-12-04, at Gene's request ("lets fix the reason"). The user-scope VSS_NUGET_EXTERNAL_FEED_ENDPOINTS held the bare PAT, not JSON. No credential provider is installed. So NuGet sent no credential, and the Profisee feed returned 401. The PAT in the machine env var AZURE_DEVOPS_PAT was valid: the feed index answered 200.
- The fix has two parts. First, `%APPDATA%\NuGet\NuGet.Config` got packageSourceCredentials `Profisee_x0020_DevOps` with Username `pat` and ClearTextPassword `%AZURE_DEVOPS_PAT%`. That value is an env reference, so no token is in the file; the backup is `NuGet.Config.bak-20261204`. Second, the user-scope VSS_NUGET_EXTERNAL_FEED_ENDPOINTS was rewritten to the endpointCredentials JSON.
- After the fix, the TestAuto.Records restore passed. The Hangfire feeds still give NU1900 warnings only, because HANGFIRE_LOGIN is not set on this box.

**Why:** nothing had integrated since 2026-11-29 18:41 EST, because every restore failed on NU1900.

**How to apply:** do not ask Gene again whether NU1900 may fail the build. If restore breaks again with NU1301 401, first check that AZURE_DEVOPS_PAT (Machine) still gets 200 from the feed index. An expired PAT is the next likely cause.
