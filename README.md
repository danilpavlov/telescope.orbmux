# telescope.orbmux

Press **tmux prefix → Space** to find an Orbmux thread by `workspace/session/thread`.
Type `atl/oa/clbk` or `callback atl` to match `Atlas/OAuth/Callback`. Press
**Enter** to open its reader in a new window in the same tmux session.
**Esc** closes the picker and leaves your current window alone.

The picker runs as a standalone program using the existing Orbmux CLI.
The shortcut belongs to tmux, so it works while tmux has the keyboard.
If you switched to the detached Orbmux client with **prefix → a**, return
to tmux first. No Orbmux source changes or Lua configuration are required.

## Install

You need a configured `orbmux`, Python 3, and [fzf](https://github.com/junegunn/fzf)
with `--scheme=path` support. The shortcut also needs Bash and tmux with
`display-popup` support.

### With the tmux Plugin Manager

Add this line above the TPM `run` line in your tmux configuration.

```tmux
set -g @plugin 'danilpavlov/telescope.orbmux'
```

Reload your configuration and press **prefix → I** (capital i) to install.
The plugin uses your configured tmux prefix. It replaces the default
`next-layout` binding on Space. To keep that binding, choose another key
before loading the plugin, for example `set -g @telescope-orbmux-key 'f'`.

### Manual installation

```sh
git clone https://github.com/danilpavlov/telescope.orbmux.git ~/github/telescope.orbmux
~/github/telescope.orbmux/telescope.py
```

To enable the shortcut, add this line to your tmux configuration and reload it.

```tmux
run-shell '"$HOME/github/telescope.orbmux/telescope.tmux"'
```

## Search

| Key | Action |
| --- | --- |
| Type | Fuzzy search the path, ignoring case |
| ↑ / ↓ or Ctrl-P / Ctrl-N | Move the selection |
| Ctrl-U | Clear the search |
| Ctrl-R | Refresh the catalog and keep your query |
| Enter | Open the selected thread |
| Esc or Ctrl-C | Cancel |

The picker runs `orbmux start` to ensure the local orb is available, then
reads `orbmux hosts --all`. It looks up workspace names in `workspaces.json`
beside the resolved orb configuration. Sessions without a workspace appear
under `Unassigned`. Each row represents one unarchived thread in an unarchived
session. Empty sessions have no thread to open.

Status and `host/thread_id` help distinguish identical paths. Only the path
is searchable. Before opening the reader, the picker checks the thread and
session IDs again. If the thread disappeared or its host is offline, you can
refresh or choose another result.

## Command line

Run these commands from the checkout. The default action opens the reader in
the current terminal. `--list` prints tab-separated paths, statuses and targets.
`--print` runs the picker and prints only the selected target.

```sh
./telescope.py -q 'callback atl'
./telescope.py --list -q 'atlas/oauth'
./telescope.py --print
./telescope.py --orbmux-bin /path/to/orbmux -c /path/to/orb.json
```

Command-line options take precedence over `ORBMUX_BIN` and `ORBMUX_CONFIG`.
The popup also reads `@orbmux-bin` and `@orbmux-config` and can use the release
binary built by the Orbmux tmux plugin. Defaults are `orbmux` on your PATH and
`${XDG_CONFIG_HOME:-$HOME/.config}/orbmux/orb.json`.

## Tests

The terminal tests use a private tmux server and a disposable local orb.
Run the full suite with Python 3.11 or later, tmux, fzf and an Orbmux binary.

```sh
ORBMUX_BIN=/path/to/orbmux python3 -m unittest discover -s tests -v
```
