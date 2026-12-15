-- Run from the checkout with lua tests/telescope.lua or luajit tests/telescope.lua.
package.path = "./lua/?.lua;" .. package.path

local commands, keys, panel = {}, {}, nil
orb = {
  api_version = 1,
  command = function(name, callback)
    assert(not commands[name], "duplicate command " .. name)
    commands[name] = callback
  end,
  keymap = { set = function(key, command) keys[key] = command end },
  ui = { threads = function(options) panel = options end },
}

local function open(command)
  panel = nil
  commands[command]()
  assert(panel and type(panel.filter) == "function")
  return panel.filter
end

local function thread(name, session)
  return {
    session_host = "home", session_id = session or "auth", session_name = "OAuth",
    thread_name = name, execution_host = "dev", thread_id = "one", online = true,
  }
end

dofile("plugin/telescope.lua")
assert(keys["<prefix> "] == "<cmd>Telescope<cr>")
assert(panel == nil, "Loading a plugin must not take focus")

local all = open("Telescope")
local callback = thread("Callback")
local offline = thread("Remote")
offline.online = false
assert(all(callback) and all(offline))

-- Plug sources the entry point before calling setup on the cached module.
require("telescope").setup({
  workspaces = { ["home/auth"] = "Atlas", ["dev/auth"] = "Other" },
  query = "atl/oa/clbk",
  filters = {
    Words = "  CLBK   AtL  ",
    Session = "oath/clbk",
    Repeated = "cllb",
    Literal = "C++",
    Unicode = "東京",
    Id = "dev/one",
    All = "  ",
  },
})

local configured = open("Telescope")
assert(configured(callback))
assert(not configured(thread("Callback", "other")))
assert(not configured(thread("Refresh")))
assert(open("TelescopeWords")(callback))
assert(open("TelescopeSession")(thread("Callback", "other")))
assert(open("TelescopeRepeated")(callback))
assert(not open("TelescopeRepeated")(thread("Calback")))
assert(open("TelescopeLiteral")(thread("C++")))
assert(not open("TelescopeLiteral")(thread("C")))
assert(open("TelescopeUnicode")(thread("東・京")))
assert(not open("TelescopeUnicode")(thread("京東")))
assert(not open("TelescopeId")(callback))
assert(open("TelescopeAll")(offline))

-- Filters are independent and run again on fresh summaries.
callback.thread_name = "New name"
assert(not configured(callback) and all(callback))
assert(not pcall(require("telescope").setup, { query = 42 }))
assert(not pcall(require("telescope").setup, { workspaces = { "Atlas" } }))
print("Telescope Lua tests passed")
