# Mockup grader that shoots renders

Read this when you write or change a `mockup` grader that shoots renders.

The shooter records, for EVERY render, `widestElementOverflow`: the largest `scrollWidth - clientWidth` over all
elements, clamped at 0, written into `renders.json`. One clause requires that figure on every entry and requires it to
be 0. A collapsed grid track or a clipped element shows up ONLY in that figure, because the document itself stays
exactly as wide as the viewport, so a `documentElement.scrollWidth` clause reads clean. The clause handles three traps:

- ConvertFrom-Json keeps the LAST of two identical keys without a word, so count the `"widestElementOverflow":` keys
  in the file text and require one per entry.
- A one-element list renders as the string `0`, so refuse a value that is a list.
- Parse with `[double]::TryParse(..., InvariantCulture)`, because `0.5` reads as `5` on de-DE.

An entry without the field fails, so an older shooter cannot pass silently. Copy the reference clause, C23 in
`.streams\graders\G4.T043.ps1` (shooter: `.streams\mockups\G4b\flow-canvas\shoot-canvas.mjs:62-85`).

Limit: the figure counts internal scroll overflow, so a `text-overflow: ellipsis` label or an intended
`overflow-x: auto` scroller reds the clause; a design that needs one changes the metric and the clause together
through an inbox item, never by waiving it. Measure the vertical axis the same way (`scrollHeight - clientHeight`)
when the sheet has fixed-height regions.

A shell mockup that keeps the page frame carries elements that clip BY DESIGN: the Bootstrap
`.visually-hidden-focusable` skip link (MainLayout.razor:38) and, in a collapsed-sidebar frame, the zero-width
`.sidebar` subtree. Exempt only those, by name: the shooter writes an `overflowExempt` list (selector and reason) into
each entry and leaves them out of `widestElementOverflow`, and a separate `documentOverflow`
(`documentElement.scrollWidth - clientWidth`) must be 0. The clause fails an exempt name it does not know. Reference:
`.streams\tickets\G5.T008.md` A6.
