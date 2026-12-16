-- Exercise the plugin through its actual Plug entry point.
package.path = "./lua/?.lua;" .. package.path

local commands, keys, panel = {}, {}, nil
orb = {
  api_version = 1,
  command = function(name, callback) commands[name] = callback end,
  keymap = { set = function(key, command) keys[key] = command end },
  ui = {
    thread_picker = function(options) panel = options end,
    threads = function() error("Unexpected list fallback") end,
  },
}
dofile("plugin/telescope.lua")
assert(keys["<prefix> "] == "<cmd>Telescope<cr>")
assert(panel == nil)

local function open(command)
  panel = nil
  commands[command]()
  assert(panel and type(panel.items) == "function")
  return panel
end

local function thread(workspace, session, name, host, id)
  return {
    workspace_name = workspace, session_name = session, thread_name = name,
    session_host = "home", session_id = session:lower(), execution_host = host,
    thread_id = id, online = true, status = "parked",
  }
end

local threads = {
  thread("Toolkit", "API", "Callback Demo", "home", "1"),
  thread("Atlas", "OAuth", "Callback", "dev", "1"),
  thread("", "Other", "東京", "home", "2"),
  thread("Toolkit", "a-p-i", "Example", "home", "3"),
}
local remote = threads[2]
remote.online, remote.provider = false, "codex"
remote.status, remote.pending_request = "waiting_for_you", "approval"
remote.draft = "private text"

local picker = open("Telescope")
assert(picker.query == "" and picker.prompt ~= "")
local items = picker.items
local all = items(threads, "")
assert(#all == 4 and all[1].label == "Atlas/OAuth/Callback")
assert(all[4].label == "Unassigned/Other/東京")
assert(#items({}, "abc") == 0 and #items(threads, "j:kq") == 0)

local results = items(threads, "oauth")
assert(#results == 1 and results[1].index == 2)
assert(table.concat(results[1].highlights, ",") == "7,8,9,10,11")
assert(items(threads, "CLBK atl")[1].index == 2)
assert(items(threads, "atl/oa/clbk")[1].index == 2)
local preview = table.concat(results[1].preview, "\n")
for _, s in ipairs({ "Waiting for you", "dev (offline)", "codex", "approval", "home/oauth", "dev/1" }) do
  assert(preview:find(s, 1, true), s)
end
assert(not preview:find(remote.draft, 1, true))
assert(items(threads, "東京")[1].index == 3)
local ranked = items(threads, "api")
assert(#ranked == 2 and ranked[1].index == 1 and ranked[2].index == 4)
assert(#items(threads, "") == 4)

-- Identical names and IDs on different hosts still open distinct readers.
threads[5] = thread("Atlas", "OAuth", "Callback", "alpha", "1")
local same = items(threads, "oauth")
assert(#same == 2 and same[1].index == 5 and same[2].index == 2)
assert(threads[2] == remote and threads[2].thread_name == "Callback")
threads[5].thread_name = "Refresh"
assert(items(threads, "ref")[1].index == 5)

-- Saved filters seed an editable query. Workspace aliases follow the session owner.
require("telescope").setup({
  workspaces = { ["home/oauth"] = "Work", ["dev/oauth"] = "Wrong" },
  query = "work", filters = { Auth = "clbk work" },
})
local configured = open("Telescope")
assert(configured.query == "work")
assert(#configured.items(threads, configured.query) == 2)
local auth = open("TelescopeAuth")
assert(auth.query == "clbk work")
assert(auth.items(threads, auth.query)[1].label == "Work/OAuth/Callback")
assert(#auth.items(threads, "") == 5)
assert(open("Telescope").query == "work")
print("Telescope picker tests passed")
