# telescope.orbmux

Press **prefix → Space** or run **`:Telescope`** inside Orbmux to pick a
thread in the current pane. Enter opens the selected reader. Backspace
returns to the picker.

The plugin runs in Orbmux's embedded Lua runtime using **Plug API v1**.
It has no dependencies on other plugins, external interpreters, processes
or terminal multiplexers.

## Install with Orbmux Plug

Add the repository to the list in `~/.config/orbmux/init.lua`. If you already
have a `setup` call, add only the repository string to that list.

```lua
require("plug").setup({ "danilpavlov/telescope.orbmux" })
```

In the dashboard or a reader in navigation mode, run `:Plug install`,
review the revision and press `y` to approve. Use `:Plug update telescope.orbmux`
for updates. Run `orbmux plug health` to find your configuration directory
if you use a custom `XDG_CONFIG_HOME`.

If you installed an earlier version through TPM, remove its `@plugin` or
`run-shell` line from your tmux configuration. This version registers the
shortcut directly with Orbmux.

## Use

| Key | Action |
| --- | --- |
| Prefix then Space | Open the thread picker |
| ↑ / ↓ or k / j | Move the selection |
| Enter | Open the selected thread in this pane |
| Backspace in the reader | Return to the picker |
| Esc or q in the picker | Close the picker |

The picker follows the pane's workspace and updates as visible threads
change. Switch to **All sessions** in Orbmux to include all workspaces.
Orbmux handles offline hosts and distinguishes threads by execution host
and thread ID, even when their names match.

## Saved fuzzy filters

[Plug v1](https://github.com/orbmux/orbmux/blob/master/docs/plugins.md)
provides a live thread list with fixed row labels. It does not expose a
text prompt, typed query, or workspace names to Lua. The picker supports
saved filters. Typing in the list does not start a search.

To configure filters, replace the string in your plugin list with a table.

```lua
require("plug").setup({
  {
    "danilpavlov/telescope.orbmux",
    opts = {
      workspaces = { ["home/auth"] = "Atlas" },
      filters = {
        Auth = "atl/oa/clbk",
        Review = "review api",
      },
    },
  },
})
```

Run `:Plug reload` after saving. Use `:TelescopeAuth` to match
`Atlas/OAuth/Callback` or `:TelescopeReview` to match both words in either
order. Each word matches characters in order, ignoring ASCII case.

- `filters` maps command suffixes to queries. Use letters, digits and underscores.
- `query` sets the default filter for **prefix → Space** and `:Telescope`.
  By default they show all visible threads.
- `workspaces` optionally maps the owning `host/session_id` to a workspace
  name for matching `workspace/session/thread`. Use `orbmux list-sessions`
  to look up session IDs. Without an alias the matcher uses `session/thread`.
  Aliases affect matching only. Orbmux controls visibility and row labels.

## Tests

Run `lua tests/telescope.lua` or `luajit tests/telescope.lua` from the checkout.
