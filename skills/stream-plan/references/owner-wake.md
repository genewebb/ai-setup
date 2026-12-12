# Owner wake (`wake <role | tab list | all> [force]`)

Run `pwsh -NoProfile -File "{ClaudeHome}\skills\stream-kit\scripts\Wake-StreamRunner.ps1" -Repo <repo> -Session <id>
-Reason '<owner words>'` with one of:

- `-Role <role>` for a whole role (integrator = `integrate`, builders = `build`, authors = `author`; `all` =
  `-Role all`);
- `-Tab 'Builder 1','Builder 2','Builder 3'` for numbered runners (the tab names the `tab` field of
  `.streams\runners\runner-*.json` holds).

Add `-Force` only when the owner says force. Report the `WAKE` line(s) and the `runner` lines it printed.
`UNKNOWN-TAB` (exit 2) wrote nothing: report it with the live tabs it lists.
