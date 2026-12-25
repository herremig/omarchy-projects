# Projects for Omarchy

A control center for your projects in the [Omarchy](https://omarchy.org) bar. Click the folder icon to see every project under `~/Projects`, grouped by its first-level folder, with the ones you worked on most recently at the top.

![The Projects panel: stat tiles, a filter box and one column of projects per group](docs/overview.png)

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
- **Each project** — an icon for the kind of project (Rust, Go, Python, Node, .NET, Terraform, docs…), its branch when that isn't `main` or `master`, uncommitted (`●`) and unpushed (`↑`) counts, how long ago it was worked on, and its size. The colour tells how fresh it is: today, this week, this month, or older. The thin bar under each row compares its size with your largest project.
- **The footer** — the exact date, branch, changes and size of the project under the pointer or the keyboard cursor.

Type to filter by group, name, branch or kind:

![Filtering the list by typing](docs/filter.png)

## Using it

| | Mouse | Keyboard |
|---|---|---|
| Open a terminal in the project | Click | `Enter` |
| Open it in the file manager | Right click | `Shift+Enter` |
| Open it in your editor | Middle click | `Ctrl+Enter` |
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

## From the keyboard or a script

```bash
omarchy-shell herremig.projects toggle     # open or close the panel
omarchy-shell herremig.projects find api   # open it with the filter filled in
omarchy-shell herremig.projects refresh    # rescan projects and sizes
```

Bind the first to a key in `~/.config/hypr/bindings.conf` to summon it without the mouse.

## Privacy

Nothing leaves your machine. The plugin reads folder names, file times and sizes under your projects folder and asks git for each repository's branch and status, without changing anything. It runs only while the panel is open, and keeps its last results in `~/.cache/herremig.projects/`.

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
