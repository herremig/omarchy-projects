# Projects for Omarchy

A control center for your projects in the [Omarchy](https://omarchy.org) bar. Click the folder icon to see every project under `~/Projects`, grouped by its first-level folder, with the ones you worked on most recently at the top.

![The Projects panel: stat tiles, a filter box and one column of projects per group, each row showing its kind, git state, README, changes, age and size](docs/overview.png)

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
  - an icon for the kind of project (Rust, Go, Python, Node, .NET, Terraform, docs…), coloured by how fresh it is: today, this week, this month, or older;
  - where its git history lives: a cloud for a repository with a remote, the git mark for one that exists only on that machine, a faint dot for no git at all;
  - a markdown icon when it has a `README.md`; click it to read the file in your default markdown program;
  - uncommitted (`●`) and unpushed (`↑`) counts;
  - how long ago it was worked on, and its size, with a thin bar comparing that size with your largest project.
- **The footer** — a legend counting the projects with a remote, local-only and without git; and, for the project under the pointer or the keyboard cursor, the exact date, branch, git state, changes and size.

Type to filter by group, name, branch or kind. `git-remote`, `git-local` and `no-git` work as filter words too.

![Filtering the list by typing](docs/filter.png)

## Using it

| | Mouse | Keyboard |
|---|---|---|
| Open a terminal in the project | Click | `Enter` |
| Open it in the file manager | Right click | `Shift+Enter` |
| Open it in your editor | Middle click | `Ctrl+Enter` |
| Open its `README.md` in your default markdown program | Click the README icon on the row | `Ctrl+O` |
| Move between projects | | `↑` `↓`, `Tab` for the next group |
| Rescan projects and sizes | The refresh button | `Ctrl+R` |
| Clear the filter, then close | | `Esc` |

Sort by most recent, name or size with the buttons beside the filter.

"Last worked on" is the newest file change in the project, leaving out `.git`, `node_modules`, virtualenvs and build caches, or the last commit when that is later. Sizes are measured in the background and reused for 15 minutes.

## Install

```bash
omarchy plugin add https://github.com/herremig/omarchy-projects --enable
```

It lands in the center of the bar. Move it with `omarchy bar move herremig.projects --section right`.

## Settings

```bash
omarchy bar set herremig.projects root ~/code     # projects folder; empty for ~/Projects
omarchy bar set herremig.projects zoom 1.3 --json # panel size; 1 is the shell's own text size
```

## Other machines

The panel can also list the projects on your other machines, over SSH:

```bash
omarchy bar set herremig.projects machines '["laptop", "macbook"]' --json
omarchy bar set herremig.projects remoteRoot '~/Projects'   # the folder over there; this is the default
```

Each name is a host `ssh` can reach without asking for a password (a key, and an entry in `~/.ssh/config` if the name needs one). A row of machine buttons then appears at the top of the panel; `Ctrl+Tab` steps through them.

- A machine is scanned only when you select it or rescan. Nothing is installed or written on it: the scanner is piped to `bash` over SSH, and works with the tools on Linux and macOS.
- Scans of a machine share one SSH connection, kept open for two minutes, so they stay under a firewall's connection rate limit (such as `ufw limit ssh`).
- When a machine can't be reached, the panel shows the projects from the last scan that worked and says why and how old that is.
- Clicking a remote project opens a terminal with an SSH session in its folder. The file manager and editor actions are for this machine only.
- A `<project>.moved-to-<machine>` file beside your projects is shown as a note that the project moved; click it to jump to that machine.

### Moving a project to another machine

The plugin does not move anything itself, but it can hand a move to a program of yours:

```bash
omarchy bar set herremig.projects moveCommand move-project   # a program name or path, no arguments
```

It is run as `<program> <group>/<project> <from-machine> <to-machine>`, with this machine's host name as one of the two. With that set, drag a project onto a machine button: the buttons it can go to light up, and dropping asks before anything happens. The move then runs in a terminal, so you see its progress and any error.

- One end of a move is always this machine: a project goes out to another machine or comes back.
- Only projects whose group and name are plain (letters, digits, dot, dash, underscore) can be dragged.
- What "move" means, and how safe it is, is up to your program. Make it copy and verify before it removes anything.

## From the keyboard or a script

```bash
omarchy-shell herremig.projects toggle     # open or close the panel
omarchy-shell herremig.projects find api   # open it with the filter filled in
omarchy-shell herremig.projects machine laptop   # open it on another machine's projects
omarchy-shell herremig.projects move work/api laptop   # ask to move a project; you confirm in the panel
omarchy-shell herremig.projects refresh    # rescan projects and sizes
```

Bind the first to a key in `~/.config/hypr/bindings.conf` to summon it without the mouse.

## Privacy

Nothing leaves your machines. The plugin reads folder names, file times and sizes under your projects folder and asks git for each repository's branch and status, without changing anything. It connects only to the machines you list, over your own SSH. It runs only while the panel is open, and keeps its last results in `~/.cache/herremig.projects/`.

## Uninstall

```bash
omarchy plugin remove herremig.projects
rm -rf ~/.cache/herremig.projects
```

## Development

```bash
tests/run.sh
omarchy plugin validate .
```

MIT licensed.
