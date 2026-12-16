# telescope.orbmux

Press **prefix → Space**, type part of a `workspace/session/thread` path and
press **Enter** to open that Orbmux thread. The picker ranks matches as you
type, underlines the matching characters and previews the selected thread.

```text
Telescope · Threads                        1 / 2 │ Preview
Find › oauth                                     │ Atlas/OAuth/Callback
› Atlas/OAuth/Callback                           │
  Atlas/OAuth/Refresh                            │ Status    Parked
                                                 │ Host      home
```

Inspired by [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim),
this picker runs in Orbmux’s embedded Lua runtime. No external interpreter,
search executable, terminal multiplexer or Neovim installation is required.

## Install with Plug

Live search requires an Orbmux client with
[`orb.ui.thread_picker`](https://github.com/orbmux/orbmux/blob/feat/plug-interactive-panels/docs/plugins.md#interactive-thread-pickers).
Until that API lands in a release, build the client from the feature branch.

```sh
cargo install --locked --git https://github.com/orbmux/orbmux.git --branch feat/plug-interactive-panels orbmux
```

Add the repository to `~/.config/orbmux/init.lua`. If you already call
`setup`, add just the string to your existing plugin list.

```lua
require("plug").setup({ "danilpavlov/telescope.orbmux" })
```

Open the dashboard with the new client. Run **`:Plug install`**, review the
revision and press **y**. For an existing installation, run
`:Plug update telescope.orbmux`. Use `:Plug reload` to pick up changes in
other running clients.

## Find a thread

Open the picker from a list or a reader in navigation mode. Type
`atl/oa/clbk` to match `Atlas/OAuth/Callback`, or type `clbk atl` to search
for both words in either order. Each word matches characters in order.
Consecutive characters, word boundaries and shorter paths rank higher.
ASCII letters ignore case. Other Unicode characters match exactly.

| Input | Action |
| --- | --- |
| Prefix then Space or `:Telescope` | Open the picker |
| Type or paste | Search the visible paths |
| ↑ / ↓ or Ctrl-P / Ctrl-N | Select the previous or next result |
| Left / Right, Home / End | Move within the query |
| Backspace / Delete, Ctrl-U | Delete a character or clear the query |
| Enter | Open the selected thread in this pane |
| Backspace in reader navigation mode | Return to your query and selection |
| Esc or Ctrl-C in the picker | Close the picker |

The list follows the pane’s workspace and updates when visible threads
change. Choose **All sessions** to search across workspaces. Sessions
with no workspace appear under **Unassigned**. Archived threads are excluded.

The preview shows status, host, provider, pending request kind and addresses
when available. Messages and drafts stay private. Execution host and thread
ID distinguish results with identical names.

## Optional saved searches

Replace the repository string with a table to prefill the prompt or add
commands. Run `:Plug reload` after saving.

```lua
require("plug").setup({
  {
    "danilpavlov/telescope.orbmux",
    opts = {
      query = "",
      filters = { Auth = "atl/oa/clbk", Review = "review api" },
      workspaces = { ["home/auth"] = "Atlas" },
    },
  },
})
```

- `query` sets the initial text for prefix → Space and `:Telescope`.
- `filters` adds commands such as `:TelescopeAuth` and `:TelescopeReview`.
  Edit or clear the prefilled query after opening the picker.
- `workspaces` overrides names by the owning session’s `host/session_id`.
  Orbmux supplies workspace names automatically. Aliases only change the
  displayed path and search terms. Use `orbmux list-sessions` to find IDs.

## Older clients and troubleshooting

If you see **Telescope · list only**, your Orbmux client supports static
panels only. Saved searches still filter `session/thread` and any workspace
aliases you supply. Use the client above for live queries, automatic workspace
names, ranked rows and previews.

Run `:Plug health` to check for conflicts. The shortcut follows your Orbmux
prefix. Remove any legacy tmux binding for the same shortcut if it intercepts
the key before Orbmux receives it.

## Tests

From the checkout, run the Lua tests with Lua or LuaJIT.

```sh
for test in tests/*.lua; do lua "$test" || exit 1; done
```
