local matcher = require("telescope.matcher")
local M = {}

local statuses = {
  parked = "Parked", working = "Working", waiting_for_you = "Waiting for you",
  turn_finished = "Turn finished", ready_for_review = "Ready for review",
  failed = "Failed", interrupted = "Interrupted", done = "Done",
}

local function path(thread, aliases)
  -- A session can have threads running on several hosts.
  local workspace = aliases[thread.session_host .. "/" .. thread.session_id]
    or thread.workspace_name
  if workspace == "" then workspace = "Unassigned" end
  local names = thread.session_name .. "/" .. thread.thread_name
  if not workspace then return names end -- Older clients omit workspace_name.
  return workspace .. "/" .. names
end

local function preview(thread, label)
  local lines = {
    label, "",
    "Status    " .. (statuses[thread.status] or thread.status),
    "Host      " .. thread.execution_host .. (thread.online and "" or " (offline)"),
  }
  if thread.provider then lines[#lines + 1] = "Provider  " .. thread.provider end
  if thread.pending_request then lines[#lines + 1] = "Pending   " .. thread.pending_request end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "Session   " .. thread.session_host .. "/" .. thread.session_id
  lines[#lines + 1] = "Thread    " .. thread.execution_host .. "/" .. thread.thread_id
  return lines
end

local function by_relevance(a, b)
  if a.score ~= b.score then return a.score > b.score end
  if a.name ~= b.name then return a.name < b.name end
  return a.address < b.address
end

local function results(threads, query, aliases)
  local match = matcher.compile(query)
  local items = {}
  for i, thread in ipairs(threads) do
    local label = path(thread, aliases)
    local score, positions = match(label)
    if score then
      items[#items + 1] = {
        index = i, label = label, highlights = positions, preview = preview(thread, label),
        score = score, name = label:lower(), address = thread.execution_host .. "/" .. thread.thread_id,
      }
    end
  end
  table.sort(items, by_relevance)
  return items
end

local function picker(query, aliases)
  assert(type(query) == "string", "Telescope queries must be strings")
  if not orb.ui.thread_picker then
    -- Preserve saved filters for installations predating interactive panels.
    local match = matcher.compile(query)
    return function()
      orb.ui.threads({
        title = query == "" and "Telescope · list only" or "Telescope · " .. query,
        filter = function(thread) return match(path(thread, aliases)) ~= nil end,
      })
    end
  end
  return function()
    orb.ui.thread_picker({
      title = "Telescope · Threads",
      prompt = "Find › ",
      query = query,
      items = function(threads, input) return results(threads, input, aliases) end,
    })
  end
end

local default = picker("", {})

function M.open()
  default()
end

-- Plug calls setup after sourcing plugin/telescope.lua when opts are present.
function M.setup(opts)
  local aliases = opts.workspaces or {}
  for session, name in pairs(aliases) do
    assert(type(session) == "string" and type(name) == "string",
      "Telescope workspaces must map session addresses to names")
  end
  default = picker(opts.query or "", aliases)
  for suffix, query in pairs(opts.filters or {}) do
    assert(type(suffix) == "string" and suffix ~= "", "Telescope filters need a command name")
    orb.command("Telescope" .. suffix, picker(query, aliases),
      { desc = "Find threads matching " .. query })
  end
end

return M
