local M = {}
local byte, sub = string.byte, string.sub

-- Orbmux supplies valid UTF-8 but no utf8 library. Keep non-ASCII characters
-- intact and use folded byte values for the common ASCII case.
local function multibyte(s, i, b)
  local size = b < 224 and 2 or b < 240 and 3 or 4
  return sub(s, i, i + size - 1), i + size
end

-- Word boundaries include ASCII punctuation, path separators and camelCase.
local separator = {}
for b = 0, 127 do
  separator[b] = b < 48 or (b > 57 and b < 65) or (b > 90 and b < 97) or b > 122
end

local ADJACENT, WORD_START, WORD_END, INNER_BOUNDARY, PREFIX = 96, 72, 40, 24, 16
local MAX_CANDIDATES = 16384

function M.compile(query)
  assert(type(query) == "string", "Telescope queries must be strings")
  -- Index all terms together so each path is scanned once. A character
  -- only updates the query prefixes that can end with that character.
  local index, ends, n = {}, {}, 0
  local i, term_start, longest, repeats = 1, 1, 0, 0
  while i <= #query do
    local b = byte(query, i)
    if b == 32 or (b >= 9 and b <= 13) then
      if n > 0 then ends[n] = true end
      i, term_start = i + 1, i + 1
    else
      local c, next_i = b, i + 1
      if b >= 128 then c, next_i = multibyte(query, i, b) end
      n = n + 1
      local list = index[c] or {}
      if b >= 65 and b <= 90 then index[b + 32] = list end
      if b >= 97 and b <= 122 then index[b - 32] = list end
      list[#list + 1] = n
      index[c], i = list, next_i
      longest = math.max(longest, i - term_start)
      repeats = math.max(repeats, #list)
    end
  end
  if n == 0 then return function() return 0, {} end end
  ends[n] = true

  return function(path)
    if #path < longest then return nil end
    -- If repeated characters could create too many linked histories for the
    -- 16 MiB VM, keep the first valid alignment of each prefix instead.
    local greedy = repeats * #path > MAX_CANDIDATES
    local best, recent = {}, {}
    local cursor, pos, before = 1, 0, 0
    while cursor <= #path do
      local b = byte(path, cursor)
      local c, next_i = b, cursor + 1
      if b >= 128 then c, next_i = multibyte(path, cursor, b) end
      local list = index[c]
      pos = pos + 1
      if list then
        local start = separator[before] or (before >= 97 and before <= 122 and b >= 65 and b <= 90)
        -- Backwards traversal prevents one character matching twice in a term.
        for k = #list, 1, -1 do
          local j = list[k]
          local first = j == 1 or ends[j - 1]
          local prev = best[j - 1]
          if (first or prev) and (not greedy or not best[j]) then
            local score
            if first then
              -- Adding the start and subtracting the end penalizes wide spans.
              prev = nil
              score = pos + (start and WORD_START or 0) + (pos == 1 and PREFIX or 0)
            else
              -- A weaker prefix can win when its next character is adjacent.
              local last = recent[j - 1]
              score = prev.score + (start and INNER_BOUNDARY or 0)
              if last.pos == pos - 1 and last.score + ADJACENT > score then
                prev, score = last, last.score + ADJACENT
              end
            end
            if ends[j] then
              local after = byte(path, next_i)
              local finish = not after or separator[after]
                or (b >= 97 and b <= 122 and after >= 65 and after <= 90)
              score = score - pos + (finish and WORD_END or 0)
            end
            local node = { score = score, pos = pos, prev = prev }
            recent[j] = node
            if not best[j] or score > best[j].score then best[j] = node end
          end
        end
      end
      cursor, before = next_i, b
    end

    local score, marked = -pos, {}
    for j in pairs(ends) do
      local node = best[j]
      if not node then return nil end
      score = score + node.score
      while node do
        marked[node.pos] = true
        node = node.prev
      end
    end
    local positions = {}
    for p = 1, pos do
      if marked[p] then positions[#positions + 1] = p end
    end
    return score, positions
  end
end

return M
