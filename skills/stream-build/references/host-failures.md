# Host failures that lie

Read this when a build or test failure blames the host or the toolchain. Check such a failure against the host before
you believe it.

- **`MSB3021` / "There is not enough space on the disk"** is name-space exhaustion, not disk space, until free space is
  actually measured. `GetTempFileName` draws one name out of 65,536 per folder, so a host temp folder full of stale
  `tmp*.tmp` files fails a solution build and `Export-TaskPatch.ps1` with gigabytes free. The watchdog sweeps stale
  `tmp*.tmp` files and stale `speedy-*` folders out of the host temp folder every status cycle, so treat an occurrence
  as a test or tool creating them faster than the sweep clears them and say so in an inbox item.
- **`StringAssert.DoesNotContain` does not exist in MSTest 4.3.3.** The compile error reads like a missing package or a
  wrong `using`; the method is simply `Assert.DoesNotContain`.
- **`Tests.Web` already reaches `Infrastructure` transitively** through Web and Composition, so a type such as
  `BackupService.ExclusionStatement` needs no csproj change to be visible from a Web test.
- **`CS2012` on `obj\`** is two builds of the same tree at once, not a code defect. Grade the main tree only through
  `Invoke-Grader.ps1`, which holds `.streams\main-grader.lock`.
- **A deny-ACL test that goes Inconclusive** was started from Git Bash, whose token has SeBackupPrivilege and
  SeRestorePrivilege enabled. `Invoke-Grader.ps1` and `Integrate-Patch.ps1` turn both off on their own token at start;
  grade from the PowerShell tool (main file, section Rules).
