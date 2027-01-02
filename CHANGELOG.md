# Changelog

## 0.12.1

### Fixed

- Clicking a project opens the terminal in its folder when Ghostty is already running; it used to open in the folder Ghostty was started in.

## 0.12.0

### Added

- Move a project to another machine from its row, with `Ctrl+M` or by dragging it; no program of your own is needed any more, and it works from either machine. Every file is compared before the original is removed.
- Projects that were moved away are shown dimmed with the machine they are on, followed from machine to machine, with an arrow to bring them back.
- A cog marks projects with background jobs, plugins, commands or launchers installed on this machine. A move asks whether to set them up on the other machine, take them off, or leave them.
- A line at the top counts installed things whose project is not on this machine.
- A move can leave out build output, and warns about programs working in the project.
- The last line shows the version, the install command and a link to GitHub.

### Changed

- Only projects on this machine open. One on another machine can only be brought here; the SSH terminal is gone.
- `moveCommand` is now only for using a program of your own.
- Keyboard hints at the bottom are shown whole or not at all.

## 0.11.0

### Changed

- Projects are sorted by name. The panel opens on all projects in that order every time; the new `sort` setting chooses another (`recent` or `size`).
- "Unpushed" counts every commit that no remote has: a branch that was never pushed and commits on other branches, not only what is ahead of the current branch's upstream.
- In a git repository, "last worked on" and the check's rerun leave out what git ignores, so a build no longer counts as work.
- Keyboard shortcuts act on the keyboard's row; the row under the pointer is used only when the keyboard is on none.
- The size bar under each row is gone; the size is the figure.
- QML projects have their own kind, and code under `src`, `apps` and `packages` is looked at before a project is called documents.

### Added

- Pin a project to the top of its group with `Ctrl+P`; type `pinned` to see only those.
- `?` (or `Ctrl+H`) lists every key. `Alt+←` and `Alt+→` step to the same row of the column beside.
- The panel names the settings it had to ignore, and says when the check program is not installed. Every setting is in the plugin's settings schema.
- The archive question warns about uncommitted changes and commits on no remote, and says how big the project is.
- Uncommitted changes show as unknown when `git status` takes too long, where they used to read as clean.
- `omarchy-shell herremig.projects check <group>/<project>` works before the panel was ever opened.
- The tests run on every push, and lint the scripts.

### Fixed

- Dim text was heavier than normal text on light themes.
- A row with every detail column showing ran into the next group.
- The keyboard's row stays on its project when a rescan adds or removes others, where it used to land on whichever took its place.
- A check that printed nothing says so again.
- The mouse hints at the bottom are no longer cut off mid-word.
