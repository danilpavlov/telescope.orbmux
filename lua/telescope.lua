local M = {}

-- Plug's Lua sandbox omits string patterns. Compile the query once, keeping
-- UTF-8 characters intact so a match cannot span parts of two characters.
local function terms(query)
  local words, word = {}, {}
  query = query:lower()
  local i = 1
  while i <= #query do
    local byte = query:byte(i)
    if byte == 32 or (byte >= 9 and byte <= 13) then
      if #word > 0 then
        words[#words + 1] = word
        word = {}
      end
      i = i + 1
    else
      local size = byte < 128 and 1 or byte < 224 and 2 or byte < 240 and 3 or 4
      word[#word + 1] = query:sub(i, i + size - 1)
      i = i + size
    end
  end
  if #word > 0 then words[#words + 1] = word end
  return words
end

local function matches(path, word)
  local cursor = 1
  for _, char in ipairs(word) do
    while cursor <= #path and path:sub(cursor, cursor + #char - 1) ~= char do
      cursor = cursor + 1
    end
    if cursor > #path then return false end
    cursor = cursor + #char
  end
  return true
end

local function picker(query, workspaces)
  assert(type(query) == "string", "Telescope queries must be strings")
  local words = terms(query)
  local title = #words == 0 and "Telescope" or "Telescope · " .. query

  local function filter(thread)
    if #words == 0 then return true end
    -- Session ownership can differ from the host executing this thread.
    local workspace = workspaces[thread.session_host .. "/" .. thread.session_id]
    local path = thread.session_name .. "/" .. thread.thread_name
    if workspace then path = workspace .. "/" .. path end
    path = path:lower()
    for _, word in ipairs(words) do
      if not matches(path, word) then return false end
    end
    return true
  end

  return function()
    orb.ui.threads({ title = title, filter = filter })
  end
end

local default = picker("", {})

function M.open()
  default()
end

-- Plug calls setup after sourcing plugin/telescope.lua when opts are present.
function M.setup(opts)
  local workspaces = opts.workspaces or {}
  for session, name in pairs(workspaces) do
    assert(type(session) == "string" and type(name) == "string",
      "Telescope workspaces must map session addresses to names")
  end
  default = picker(opts.query or "", workspaces)
  for suffix, query in pairs(opts.filters or {}) do
    assert(type(suffix) == "string" and suffix ~= "", "Telescope filters need a command name")
    orb.command("Telescope" .. suffix, picker(query, workspaces),
      { desc = "Find threads matching " .. query })
  end
end

return M
