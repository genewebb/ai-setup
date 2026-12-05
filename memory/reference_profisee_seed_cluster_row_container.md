---
name: reference-profisee-seed-cluster-row-container
description: A Profisee backup from another machine under a container - delete its meta.tSystemCluster rows for other servers BEFORE Configure, or Monolith exits "requires a valid license"
metadata:
  type: reference
---

Found 2026-12-04 on the lab crud pair (CorpProxMox01, profiseeplatform 2026r3.0-win25, seed profisee_CRUD_base_26R3T.bak from SMVM2):

- Configure on a restored foreign DB keeps the source machine's `meta.tSystemCluster` row (e.g. `SMVM2.corp.profisee.com`) and adds the container's host name beside it. Profisee-Api (Monolith, `C:\Profisee\Services\Monolith`) then exits about 4 s after each start; WAS 5011 x5 then 5002 disables the pool; the Monolith SystemLog shows only "Initialize.".
- The real error appears only when run in a console in the container: `dotnet .\Profisee.MasterDataMaestro.Services.dll` prints "Profisee Server requires a valid license" (EventCode 7005).
- Fix (Gene approved; lab-app-attach step "Remove The Other Servers From The Cluster", commit 38713fe9): after the restore, `DELETE FROM meta.tSystemCluster WHERE ServerName <> '<container hostname>'`, THEN run Configure once. Healthy in 33 s.
- Do NOT delete every row and reconfigure an already-configured DB: Configure re-adds nothing, and Monolith fails on the AllMessagingEndpoints type initializer (NullReference). Recovery = restore again.

See [[reference_profisee_container_hostname_binding]], [[feedback-lab-pack-base-paths-2026-12-04]].
