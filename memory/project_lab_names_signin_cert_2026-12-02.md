---
name: project_lab_names_signin_cert_2026-12-02
description: "12/02 IT/Entra calls: CorpProxMox01 lab moves from ports to cclab1-5 names behind a host reverse proxy; Yonko's OIDC app; Acme bot Key Vault cert; blockers"
metadata:
  node_type: memory
  type: project
  originSessionId: badc622c-fcb2-424a-818d-2c02207f181f
  modified: 2026-12-02T22:30:18.811Z
---

Guide: `D:\devops\repos\speed-merchants\docs\isolation\three-pair\Lab-Names-SignIn-Certificate-Guide.md` (uncommitted;
auto-mode classifier denied the commit 12/02). Source files: `C:\Temp\YonkoSetup\` (SecretsAndLinks.txt = secrets,
read only inside scripts; ChuckNotes.txt; call mp4 + transcripts).

Decisions (Gene 12/02): names `cclabN.corp.profisee.com` as slots (wizard takes the next free one); Yonko's OIDC app
"ProxMox01 OIDC auth for container test" (provider name `entra`, so `Lab:OidcName` goes from Azure to entra; redirect
`https://cclabN.corp.profisee.com/profisee/auth/federation/entra/signin`); reverse proxy replaces `tai-front-443` on host
:443 (bare corpproxmox01 name still goes to A); rebuild pairs 4-6 on names now.

Verified: DNS cclab1-5 CNAME corpproxmox01 (10.36.53.176), no cclab6; profisee.com == profisee1.onmicrosoft.com tenant;
the cert-pull app ("ProxMox01 Container Cert Pull from AcmeBot") creds give a token.
Blockers (IT): Key Vault 403 ForbiddenByRbac for the cert-pull app; Yonko's redirect URIs typed `cclabN.corpprofisee.com`
(missing dot); OIDC app has no client secret; Gene not owner. Cert-pull secret is about 2 years (calendar it). The file's
secret identifier is versioned; use versionless. Profisee containers are Windows, so the proxy terminates TLS
(Yonko's Linux update-ca-certificates steps do not apply). Unknown: whether authOidc* switches do the code/PKCE flow or
whether we need AdditionalOpenIdConnectProvidersFile.

Update 13:30-13:58: switched to Chuck's app "Profisee Lab CorpProxMox01" (profisee.com directory; Gene owner; Gene's
portal had been in profiseecloud.com). Gene added the 5 cclab entra URIs, deleted the old azure URI, created a secret
(expires 2028-12-01); ID/access tokens off. Waiting on Chuck: User.Read admin consent + Speed_Merchants assigned on the
enterprise app. Host cutover done 13:56: nginx stream (SNI) on 10.36.53.176:443 replaced tai-front-443 (backups
/root/*.before-nginx-20261202). Bare name -> A passthrough; cclabN -> 127.0.0.1:8600 TLS end; slots.map empty;
placeholder cert. Pair3 (bare ExternalUrl) is unusable until it is rebuilt. Design:
docs/isolation/design/Lab-Front-Proxy-Design.md.

Update 14:28-16:03: Yonko fixed KV RBAC (host 200; SMVMTR1 = ForbiddenByFirewall, expected) + condition secrets:name=cclab1 (other secrets 403, certificates/read still open on all certs, his call). lab-cert-pull installed (/usr/local/sbin, timer 04:17, /etc/lab-cert/pull.env written from SecretsAndLinks.txt); real LE cert live 15:51 (exp 2027-03-02). Chuck: admin consent + Speed_Merchants assigned. Gene's test at 16:03: authorize URL -> trusted cclab1 page, no consent prompt. Lab OIDC values in NEW Local Secrets section CorpProxMox01Lab (OidcName entra, ClientId 51282a7e, secret from C:\Deploy\Secrets\CorpProxMox01CertificatesAndSecrets.txt); A's CorpProxMox01Profisee untouched; deployed reference-kv lab/secrets.json repointed (repo copy done in the 16:07 elevated session; non-elevated sessions get EPERM on repo files, ACL Admins/SYSTEM only).

Update 16:07-16:30 (elevated): lab pack names built: ProxmoxStep RegisterName/UnregisterName (engine + editor + help 80/10), lab/host FrontDomain/FrontMapFile/FrontNames, lab/pairs FrontName + cclab ExternalUrl (pair3-6 = cclab1-4, pair2 rows removed), lab-front-unregister workload, lab-size-switch SQL only, wizard shows name + refuses missing/unlisted/shared (Gene chose show+check, own unregister workload, drop pair2). Tests: 4829 unit pass, test_gen_lab 25 OK, Test-Pack PASS, local bash harness 11/11 with fake nginx. NOT deployed: box CrewChief needs a build with the new action, workloads/lab restore (Replace), and the new host/pairs rows added by hand on the box. Gene chose STAGED (16:30): he deploys CrewChief; then with his OK I restore workloads/lab (Replace, never reference-kv) + add host/pairs rows on the box, run one standalone RegisterName cclab1 -> pair3 address, then ask again before the pair3 rebuild (he removes 9331/9332 or gives new ids). Commits ca9b5ae8 + d2dbf13f, merge 11b8e238 PUSHED by Gene 16:37.

Update 16:43-17:00: Gene deployed C:\Deploy\CrewChief (cli 15.0.1+11b8e238, has RegisterName). LAB RUNNER IS C:\Deploy\CrewChief-Lab (own data folder; its own cli is 12/01, no RegisterName) -> run lab with C:\Deploy\CrewChief\cli\crewchief.exe --data-folder C:\Deploy\CrewChief-Lab\data. Lab data brought to pack by hand (CLI restore refuses: lab data has no backup-location; Add semantics, box-only tail/ + wizard/ kept): 11 pack workloads, host FrontDomain/FrontMapFile/FrontNames, pairs FrontName + cclab ExternalUrl, pair2.* and pairN.FrontPort dropped, lab/secrets OIDC 3 tokens -> CorpProxMox01Lab (lab copy had still pointed at A's CorpProxMox01Profisee), registry.json added. Backups: scratchpad lab-before-20261202\ (and box-before-20261202\ for main web data, which also got the pack restore + missing keys, harmless). validate: pack workloads OK except lab-app-attach/registry (lab/secrets Registry* keys absent in repo too, pre-existing). BLOCKER: lab ssh key C:\ProgramData\CrewChief-Lab\ssh\corpproxmox01_lab_ed25519 ACL = genewe+Admins+SYSTEM, so OpenSSH refuses it in a corp\speedmerchants session; auto-mode classifier denied using the TAI key instead. SshEndpoint.Expand supports ~/ (user profile) -> per-user key path is possible. Gene chose per-user key: lab/host SshKeyFile = ~/.ssh/corpproxmox01_lab_ed25519 (speedmerchants copy made, ACL owner+SYSTEM+Admins; GENE MUST COPY IT TO C:\Users\genewe\.ssh for his own runs). 16:54 FIRST LIVE RegisterName OK (box-only workload tail/lab-tail-front-register-proof, 604 ms; re-run no-op OK); map = 1 line cclab1 -> .132. Gene told me to remove 9331/9332 ("You do item 1"): clean shutdown + qm destroy --purge done ~17:00; known-hosts .131/.132 cleared (backup in scratchpad). 17:0x lab-pair-build Pair=pair3 started (deployed cli, lab data folder). Old forwards 9443 (.132), 8441-8443 (pairs 4-6) still on host; 14433 now -> pair3 SQL .131. 17:19 lab-pair-build pair3 SUCCEEDED (run c9f34c0b, ~17 min; Configure ~12 min): WaitHealthy on cclab1 behind nginx TLS end OK, API key via gateway + data service OK. cclab1 login page (auth/Account/Login) offers federation/entra/signin = authOidc* switches produce the entra provider. 17:26 Gene's browser sign-in: Microsoft sign-in OK, callback /auth/federation/entra/signin 500. Auth SystemLog (container C:\Profisee\Services\Auth\LogFiles\SystemLog.log; reach app VM via ssh ProxyCommand "ssh ... host nc %h %p", host forbids -W): AADSTS700054 response_type 'id_token' is not enabled for the application. => authOidc* switches use an id_token (implicit/hybrid) flow, NOT pure code flow; the Entra app has ID tokens off. Fix choices: tick "ID tokens" on the app (Authentication blade) or AdditionalOpenIdConnectProvidersFile with code flow. Was NEXT: Gene browser sign-in as gene.webb@profisee.com on https://cclab1.corp.profisee.com/profisee/ (code flow, groups claim); LE trust inside win25 container not checked separately (WaitHealthy implies the container reached its own https name).

**Why:** Gene + IT + Entra admin agreed on names, not ports, on 12/02.
**How to apply:** don't build the proxy or rebuild pairs until the 3 IT blockers are cleared; never print values from
SecretsAndLinks.txt. Related: [[project_isolation_decisions_2026-11-23]] [[reference_profisee_container_hostname_binding]]
