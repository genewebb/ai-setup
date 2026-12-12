# Scripts: inboxes and owner answers

Contents: `Send-InboxItem.ps1`; `Send-OwnerAnswer.ps1`; `Apply-OwnerAnswer.ps1`; `Get-InboxItems.ps1`; `Set-InboxItem.ps1`.

## `Send-InboxItem.ps1`

`Send-InboxItem.ps1 -Repo -To -From -Kind -Ask [-Task] [-Evidence] [-Key] [-Force]`

Used by: all, owner.

- Files an item in a role's inbox under its lock; prints `SENT <id>`, exit 0.
- `-Key <text>` (e.g. `<task id>:<topic>`; whitespace becomes `-`) is stored at the end of the ask as ` key=<key>`; a send whose key matches an item in the same inbox whose latest status is not done, declined or forwarded writes nothing and prints `DUPLICATE <id>`, exit 10 (checked under the inbox lock).
- A keyless send is never checked.
- REFUSES (exit 9, nothing written) an UNDELIVERABLE item: one to `stream-author` or `stream-build` naming a task that is `planned` with no ticket and no claim.
- No author or builder can choose to work a named task, so such an item has no taker and rots.
- It prints the `Update-Task.ps1 -Note` line to use instead; `-Force` files it anyway.
- It also refuses (exit 9) an author or build item naming a task outside the focus set (`NOT-FOCUS`).

## `Send-OwnerAnswer.ps1`

`Send-OwnerAnswer.ps1 -Repo -Target <questions|gate|worktree>:<id> -Answer "<text>" [-From]`

Used by: owner (any host on the share).

- Files one owner answer in `.streams\inbox\owner-answers.md`.
- A gate answer leads with pass or fail.
- The target is the item key, so a second answer to a target with a live answer prints `DUPLICATE <id>`, exit 10; a bad target or gate answer is `REFUSED`, exit 2, nothing written.
- Prints `SENT <id>`.
- Target `redzone:<task id>` releases a held red-zone task; its answer leads with yes, release or ok.

## `Apply-OwnerAnswer.ps1`

`Apply-OwnerAnswer.ps1 -Repo -Session [-DryRun]`

Used by: coordinator.

- Takes each open owner-answers item and applies it through the verb that owns it: a gate answer becomes one `stream-integrate` item `gate <task> pass|fail "<note>"` (the integrator runs it as `/stream-integrate gate`); a questions answer becomes one `stream-plan` item; a worktree answer leading with yes, remove or ok runs `Remove-TaskWorktree.ps1` (`-Task` for a `G<n>.` id, else `-Path`), any other keeps the tree.
- Closes each `done` with the forwarded item id, or `declined` with the reason; prints `APPLIED` / `DECLINED` per item, then `APPLY-DONE <n>`; exit 2 when a forward failed (the item stays taken).
- The coordinator runner gate launches a unit while an owner-answers item is open.
- A `redzone` answer writes `redZoneRelease { at, by, note, patchHash }` on the task under the tasks lock, only for a built task with a kept patch that is held now; any other is `DECLINED`.

## `Get-InboxItems.ps1`

`Get-InboxItems.ps1 -Repo -Skill|-All [-Open] [-Json] [-IncludeArchive] [-Wake -By <session>]`

Used by: all, status tick (`-Wake`).

- Lists items with their latest status, oldest first.
- `-Open` = open (a `woken` item too), held with its condition met (task states read from `tasks.json`), or taken past the role limit.
- `-Wake` lists nothing: under each inbox's lock it appends a `woken` line to every held item whose condition is met, printing `WOKEN <skill> <id>` per item and `WAKE-DONE <n>`.

## `Set-InboxItem.ps1`

`Set-InboxItem.ps1 -Repo -Skill -Id -Status -By [-Note] [-ForwardTo] [-Steal] [-Until <utc>] [-After <ids> -State integrated|done]`

Used by: all.

- Appends `taken`, `beat`, `note`, `held`, `done`, `declined` or `forwarded` under the lock.
- `held` (holder only) parks a taken item until `-Until` passes or every `-After` task reaches `-State` (both = whichever comes first; note `until: <utc>` / `after: <ids> <state>`): it is not open until then, and reads open again after (`REFUSED`, exit 2, without a condition).
- `beat` moves the hold's clock and nothing else, for a step that outlasts the role's inbox limit.
- `note` annotates an item AFTER the fact, so a wrong or placeholder note can be corrected; only the session named on the latest status line may write one.
- Closing an item ANOTHER session holds needs `-Steal`, works only once that hold is past the role's limit, and the line then reads `STOLEN from <who> after <n>m`.
- A `held` item another session holds closes the same way, with `-Steal`, only once its held line is past the role's limit and its holder wrote nothing to the board inside it (`HELD` while that holder is live).
- A held item whose `after:` list names its own task does not park that task, since the task could then never land.
- Exit 8: `taken` on an item that is not open (`ALREADY`), a beat, note or close by a session that does not hold it (`NOT-HELD`), a steal from a live holder (`HELD`).
