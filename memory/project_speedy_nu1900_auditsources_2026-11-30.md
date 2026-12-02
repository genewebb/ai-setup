---
name: project-speedy-nu1900-auditsources-2026-11-30
description: "Gene's 2026-11-30 ruling - NU1900 must not fail the Speedy build; fix is NuGet.config auditSources = nuget.org (row G30.T004, moved to G41)"
metadata:
  node_type: memory
  type: project
  originSessionId: f21c7427-c93f-4602-92a1-0ef13abca47d
  modified: 2026-11-30T20:19:32.895Z
---

On 2026-11-30 (14:57-15:05 EST, stream-plan chat), Gene ruled that NU1900 is acceptable and must not fail the speedmerchants build.

- NU1900 means "the audit could not get vulnerability data". It does not mean a vulnerability was found; those are NU1901 to NU1904. Gene first read it as a vulnerability warning, so state the difference when the code comes up again.
- WarningsNotAsErrors in Directory.Build.props is not allowed: AnalyzerSettingsCensusTests (tests/Tests.Architecture, about :1100-1104) rejects any warning-policy setting there, under REQ-ENGPRAC-066.
- Chosen route: an `<auditSources>` section in NuGet.config that names nuget.org only. Probe on SDK 10.0.401: restore of Tests.Unit exits 0, with no NU1900.
- Fix row G30.T004 was moved to G41 because G30 is frozen in .streams\config.json focus.frozen. The integrator was asked to land it first.
- The root cause is still there: the Profisee feed credential is broken on SMVMTR1. VSS_NUGET_EXTERNAL_FEED_ENDPOINTS is not valid JSON, and no credential provider is installed. A new Profisee.* package version will not restore until that is fixed.

**Why:** nothing had integrated since 2026-11-29 18:41 EST, because every restore failed on NU1900.

**How to apply:** do not ask Gene again whether NU1900 may fail the build. If restore breaks again with NU1301 or a missing package, the cause is the feed credential, and that is a new owner question.
