# Projects for Omarchy

A control center for your projects in the [Omarchy](https://omarchy.org) bar. Click the folder icon to see every project under `~/Projects`, grouped by its first-level folder and sorted by name, each with its git state, when you last worked on it and its size.

![The Projects panel: the Projects and Commands tabs, stat tiles, a filter box and one column of projects per group, each row showing its kind, git state, README, page, check result, installed parts, changes, age, size and a move icon; projects on another machine are dimmed](docs/overview.png)

It expects this layout, where the first folder is the group and the second is the project:

```
~/Projects/
  work/
    storefront-api/
    billing-service/
  personal/
    dotfiles/
```

## What it shows

- **Stat tiles** — how many projects you have, how many were active this week, how many have uncommitted changes or commits to push, and the total on disk. Click the week, uncommitted or unpushed tile to see only those projects.
- **One column per group**, headed with its project count and total size.
- **Each project**, with every detail in its own column so the rows line up:
  - an icon for the kind of project (Rust, Go, Python, Node, .NET, Terraform, QML, docs…), coloured by how fresh it is: today, this week, this month, or older;
  - where its git history lives: a cloud for a repository with a remote, the git mark for one that exists only on that machine, a faint dot for no git at all;
  - a markdown icon when it has a `README.md`; click it to read the file in your default markdown program;
  - a globe icon when it has an `index.html` at its top; click it to open the page in your browser;
  - a clipboard icon for the result of your check program, when you have set one (see [Checking projects](#checking-projects)); click it to read, in the panel, what the program said;
  - a cog when it has something installed on this machine: background jobs, plugins, commands or launchers (see [What a project has installed](#what-a-project-has-installed)); click it for the list;
  - uncommitted (`●`) and unpushed (`↑`) counts;
  - how long ago it was worked on, and its size;
  - with other machines set, an icon to move it to one of them.
- **Projects that were moved away**, dimmed, with the machine each is on and an arrow to bring it back.
- **The footer** — a legend counting the projects with a remote, local-only and without git; and, for the project under the pointer or the keyboard cursor, the exact date, branch, git state, changes and size. The last line has the version, the command that installs the plugin (click to copy it) and a link to this page.

Type to filter by group, name, branch or kind. `git-remote`, `git-local` and `no-git` work as filter words too, and so do `check-ok`, `check-findings`, `check-failed`, `installed` and `away`.

![Filtering the list by typing](docs/filter.png)

## Using it

| | Mouse | Keyboard |
|---|---|---|
| Open a terminal in the project | Click | `Enter` |
| Open it in the file manager | Right click | `Shift+Enter` |
| Open it in your editor | Middle click | `Ctrl+Enter` |
| Open its `README.md` in your default markdown program | Click the README icon on the row | `Ctrl+O` |
| Open its `index.html` in your browser | Click the globe icon on the row | `Ctrl+I` |
| Read what the check program said about it | Click the clipboard icon on the row | `Ctrl+K` |
| Move between projects | | `↑` `↓`, `Tab` for the next group, `Alt+←` `Alt+→` for the same row of the column beside |
| Switch between the Projects and Commands tabs | The tabs at the top | `F1` |
| Pin it to the top of its group, or unpin it | | `Ctrl+P` |
| Add a project (see [Adding a project](#adding-a-project)) | `New` | `Ctrl+N` |
| Move it to another machine, or bring it here (see [Moving a project](#moving-a-project-to-another-machine)) | The last icon on the row, or drag it onto a machine | `Ctrl+M` |
| Archive it (see [Archiving a project](#archiving-a-project)) | Drag it onto `Archive` | `Ctrl+Delete` |
| Rescan projects and sizes | The refresh button | `Ctrl+R` |
| See every key | | `?` with an empty filter, or `Ctrl+H` |
| Clear the filter, then close | | `Esc` |

Projects are sorted by name, with the ones you pinned first: a pinned project stays at the top of its group in any order, and typing `pinned` shows only those. Sort by most recent or size instead with the buttons beside the filter; the panel goes back to all projects in the usual order each time it opens. The `sort` setting changes that order.

"Last worked on" is the newest file change in the project, or the last commit when that is later. In a git repository the files git ignores are left out, so a build does not count as work; elsewhere `node_modules`, virtualenvs and build caches are. Sizes are measured in the background and reused for 15 minutes.

## Commands tab

![The Commands tab: headings, commands lined up beside what they do, and code blocks](docs/commands.png)

The second tab is a page of your own notes: the commands you have for working with projects, and anything else worth having a click away. It shows `COMMANDS.md` from your projects folder, and follows the file as you edit it.

```markdown
# Commands

## Projects
- `create-project` — Creates a new project from my templates
- `check-project` — Audits a project against my standards
```

Headings, paragraphs, bullets and fenced code blocks are shown; a bullet written as `command — what it does` lines the command up in its own column. The file is drawn as plain text: links, images and HTML in it are never loaded. `Edit` (or `Ctrl+E`) opens the file in your editor, `↑` `↓` scroll, and `F1` or `Esc` go back to the projects.

## Checking projects

If you have a program that audits a project, the panel can run it on every project on this machine and show the result on each row:

```bash
omarchy bar set herremig.projects checkCommand 'check-project --summary'
```

![A project's check output, read in the panel](docs/check.png)

It is run as `<program> [arguments] <project-folder>`, without a shell. The row gets a green clipboard when the program printed a single line (its summary), a yellow one when it printed more (each further line counts as a finding), and an orange one when it exited with an error. Click the icon to read what it printed, there in the panel; `Open in editor` hands it to your default text program.

A project is checked again only when something in it changed since its last check: a file edited, or anything added, removed or renamed, leaving out what git ignores (or, outside a repository, `node_modules` and the other folders that don't count as work). Changing the command checks everything again. The program must only read: the panel runs it without asking.

## Install

```bash
omarchy plugin add https://github.com/herremig/omarchy-projects --enable
```

Update it later with `omarchy plugin update herremig.projects`, then `omarchy restart shell`. Install it this way on every machine rather than linking the bar to a working copy: a working copy is a project, and projects move.

It lands in the center of the bar. Move it with `omarchy bar move herremig.projects --section right`.

## Settings

```bash
omarchy bar set herremig.projects root ~/code     # projects folder; empty for ~/Projects
omarchy bar set herremig.projects zoom 1.3 --json # panel size; 1 is the shell's own text size
omarchy bar set herremig.projects sort recent     # the order the panel opens in: name (the default), recent or size
omarchy bar set herremig.projects commands ~/notes/commands.md   # the Commands tab's file; empty for COMMANDS.md in the projects folder
```

Every setting is also listed in the plugin's settings in Omarchy. A setting that holds something the panel can't use (a path that is not absolute, a command with characters a shell would read) is ignored, and the panel names it at the top; so is a check program that is not installed.

## Other machines

The panel can also list the projects on your other machines, over SSH:

```bash
omarchy bar set herremig.projects machines '["laptop", "macbook"]' --json
omarchy bar set herremig.projects remoteRoot '~/Projects'   # the folder over there; this is the default
```

Each name is a host `ssh` can reach without asking for a password (a key, and an entry in `~/.ssh/config` if the name needs one). A row of machine buttons then appears at the top of the panel; `Ctrl+Tab` steps through them.

- A machine's projects are scanned only when you select it or rescan. Opening the panel also asks each machine for the names of its projects, to tell which machines answer and where the ones moved off this machine are. Nothing is installed or written on it: the scanner is piped to `bash` over SSH, and works with the tools on Linux and macOS.
- Scans of a machine share one SSH connection, kept open for two minutes, so they stay under a firewall's connection rate limit (such as `ufw limit ssh`).
- When a machine can't be reached, the panel shows the projects from the last scan that worked and says why and how old that is.
- Only projects on this machine open. One on another machine can only be brought here.

### Moving a project to another machine

Click the folder icon at the end of a project's row, press `Ctrl+M`, or drag the project onto a machine button. The panel asks which machine, leaving out any that don't answer, and shows what it knows first: how much there is to copy, which programs are working in the folder, and what the project has installed. The move then runs in a terminal.

![Moving a project: the machines to choose from, how much there is to copy, and what to do with its background job and command](docs/move.png)

- Every file is copied and compared by checksum before the original is removed. If anything differs, or the connection drops, the original stays whole; run the move again to carry on.
- A project that is already on the other machine is never overwritten.
- A `<project>.moved-to-<machine>` note stays where the project was. The panel shows it dimmed, with the machine it is on; the arrow brings it back. A project that moved on from there is followed.
- Build output (`target`, `node_modules`, virtualenvs and caches, when they look like it and git keeps nothing in them) can be left out. It is then gone, to be built again.
- One end of a move is always this machine, and only projects whose group and name are plain (letters, digits, dot, dash, underscore) can move.
- Both machines need `rsync` 3; on macOS, `brew install rsync`. Nothing is installed on the other one.

### What a project has installed

A project can have parts outside its folder that stop working when it moves. The panel finds systemd user services and timers, Omarchy plugins, commands in `~/.local/bin` or `~/bin`, and launchers that are links into the project or name its folder. When you move one that has any, you choose:

- **Set up on the other machine** — taken off this one and set up there: jobs are enabled and started as they were, and plugins keep their place on the bar and their settings.
- **Take off** — taken off this one, and kept in `~/.local/state/herremig.projects/parts` to put back if the project returns and is set up again.
- **Leave** — nothing is touched.

Nothing that is already there is overwritten; what could not be done is listed in the terminal as "By hand", and so are system services and scripts of your own, which are never changed. Containers are not looked for.

Parts whose project is not on this machine are counted in a line at the top; click it to see them.

### A move program of your own

```bash
omarchy bar set herremig.projects moveCommand move-project   # a program name or path, no arguments
```

It is used in place of the built-in one, run as `<program> <group>/<project> <from-machine> <to-machine>`, with this machine's host name as one of the two. The panel then asks only for the machine.

## Adding a project

`New` at the top of the panel, or `Ctrl+N`, adds a project on this machine. The panel asks for a name and makes an empty folder for it in the group you pick: `Tab` steps through the groups, and typing `group/name` makes a new group. Names are plain: letters, digits, dot, dash and underscore.

If you have a program that sets up a new project, the panel can hand over to it instead:

```bash
omarchy bar set herremig.projects createCommand create-project
```

It is run as `<program> [arguments]` in a terminal, in your projects folder, so it can ask its own questions there; the panel rescans when it ends.

## Archiving a project

A project you are done with can be zipped away to another folder, such as one on a second drive:

```bash
omarchy bar set herremig.projects archiveRoot /mnt/storage/Projects
```

With that set, an `Archive` button appears at the top of the panel. Drag a project onto it, or select a project with the keyboard and press `Ctrl+Delete` (or click `Archive`). The panel asks first; the archive then runs in a terminal.

- `<projects>/<group>/<project>` becomes `<archiveRoot>/<group>/<project>.zip`, holding everything in the folder: hidden files, `.git`, empty folders, and symlinks as links.
- The project folder is removed only after the zip is written in full, passes `zip`'s own test and holds as many entries as the folder. If anything is off, the project stays where it is.
- An archive that already exists is never overwritten.
- The archive folder must already exist, so a drive that is not connected is noticed rather than written around.
- It is for this machine's projects, and needs `zip` and `unzip`. To bring a project back, unzip its archive into the group's folder.

## From the keyboard or a script

```bash
omarchy-shell herremig.projects toggle     # open or close the panel
omarchy-shell herremig.projects find api   # open it with the filter filled in
omarchy-shell herremig.projects commands   # open it on the Commands tab
omarchy-shell herremig.projects check work/api   # open it on what the check program said about a project
omarchy-shell herremig.projects machine laptop   # open it on another machine's projects
omarchy-shell herremig.projects move work/api laptop   # ask to move a project; you confirm in the panel
omarchy-shell herremig.projects bring work/api laptop  # ask to bring one back
omarchy-shell herremig.projects add        # add a project: the name box, or your create command
omarchy-shell herremig.projects archive work/api   # ask to archive a project; you confirm in the panel
omarchy-shell herremig.projects refresh    # rescan projects and sizes
```

Bind the first to a key in `~/.config/hypr/bindings.conf` to summon it without the mouse.

## Privacy

Nothing leaves your machines. The plugin reads folder names, file times and sizes under your projects folder and asks git for each repository's branch and status, without changing anything. It connects only to the machines you list, over your own SSH, each time the panel opens. It runs only while the panel is open, keeps its last results in `~/.cache/herremig.projects/`, and your pins, and the parts taken off this machine by a move, in `~/.local/state/herremig.projects/`.

## Uninstall

```bash
omarchy plugin remove herremig.projects
rm -rf ~/.cache/herremig.projects ~/.local/state/herremig.projects
```

## Development

```bash
tests/run.sh
omarchy plugin validate .
```

`Model.js` holds the rules and is what the tests exercise; `BarWidget.qml` holds the settings, state and actions; `panel/` draws the panel, one file per part; `bin/` reads the projects.

The tests need `node`, `python3`, `git`, `rsync`, `zip` and `unzip`, and lint the scripts when `shellcheck` is installed. They run on every push and pull request.

MIT licensed.
