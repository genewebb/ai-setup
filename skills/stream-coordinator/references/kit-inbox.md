# Kit inbox procedure (step 2)

Read this when a `stream-kit` item is open, or when step 4 finds a kit-caused stall. This is the `/stream-kit inbox`
procedure of the stream-kit SKILL.

1. Take the item.
2. **Reproduce the defect first.** Build it in a throwaway repo, or read the evidence the item cites, and confirm the
   cause. An item's diagnosis can be wrong.
3. Stage the live `scripts\` folder in `{ScratchRoot}\streams\<repo>\kit-<item>-stage`, and keep a second untouched copy
   beside it as the base.
4. Make the change, and add a regression case to `Test-StreamKitRecovery.ps1`. Show that the case FAILS on the base
   copy of the changed script.
5. Run `Test-StreamKit.ps1` and `Test-StreamKitRecovery.ps1`. Both must end `RESULT fails=0` before any kit publish.
6. Drift check: each live file must still hash-match the base copy.
7. Publish each file with `{ClaudeHome}\bin\Publish-KitFile.ps1 -RelativePath "skills\stream-kit\scripts\<f>" -Source
   <stage file>`. Then run `/machine-config apply` so this machine's installed copy matches.
8. Close the item with what changed and which test guards it.

When a role skill's text also needs to change, publish its SKILL.md the same way.
