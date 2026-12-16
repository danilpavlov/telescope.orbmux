-- Run from the checkout with lua tests/matcher.lua or luajit tests/matcher.lua.
package.path = "./lua/?.lua;" .. package.path

-- The Orbmux VM does not expose patterns or a UTF-8 library.
local find, match, gmatch, gsub, unicode = string.find, string.match, string.gmatch, string.gsub, utf8
string.find, string.match, string.gmatch, string.gsub, utf8 = nil, nil, nil, nil, nil
local compile = require("telescope.matcher").compile

local function check(query, path, expected)
  local score, positions = compile(query)(path)
  if not expected then
    assert(score == nil, query .. " unexpectedly matched " .. path)
    return
  end
  assert(type(score) == "number", query .. " missed " .. path)
  local actual = table.concat(positions, ",")
  assert(actual == expected, query .. " in " .. path .. " highlighted " .. actual)
  return score
end

assert(check("", "a/b", "") == 0)
assert(check(" \t \n ", "", "") == 0)
check("a", "")
check("  CLBK\t  AtL  ", "Atlas/OAuth/Callback", "1,2,3,13,16,17,20")
check("atl/oa/clbk", "Atlas/OAuth/Callback", "1,2,3,6,7,8,12,13,16,17,20")
check("cb atlas", "Atlas/OAuth/Refresh")
check("abc", "cab")
check("a/b", "a b")
check("ab bc ab", "AbC", "1,2,3")
check("cllb", "Callback", "1,3,4,5")
check("cllb", "Calback")
check("C++[.%]", "Tools/C++[.%]", "7,8,9,10,11,12,13")
check("C++", "C")
check("東京", "🧭/東・京/é", "3,5")
check("🔥é", "東🔥xé", "2,4")
check("é", "è©") -- Matching separate UTF-8 bytes would incorrectly find é.
check("é", "É")
check("api", "a-p-i/api", "7,8,9")
check("api", "rapid/API", "7,8,9")
check("api", "apiary in API docs", "11,12,13")
check("fb", "FooBar", "1,4")

local api = compile("api")
assert(api("API") > api("API proxy"))
assert(api("API") == api("aPi"))
assert(api("docs/API") > api("docs/apiary"))
assert(api("docs/api x") > api("docs/apiary"))
assert(api("docs/apiary") > api("docs/rapid"))
assert(api("rapid") > api("a-p-i"))
assert(api("a-p-i") > api("a----p----i"))
local fb = compile("fb")
assert(fb("FooBar") > fb("Foobar"))

-- Reusing a compiled query must not retain highlights or partial matches.
local _, first = api("x/api")
assert(api("i") == nil)
assert(api("API"))
assert(table.concat(first, ",") == "3,4,5")

-- A full-length repeated query should still use each character just once.
local repeated = compile(string.rep("a", 512))
local score, positions = repeated(string.rep("A", 512))
assert(score and #positions == 512)
for i = 1, 512 do assert(positions[i] == i) end
assert(repeated(string.rep("a", 511) .. "b") == nil)

string.find, string.match, string.gmatch, string.gsub, utf8 = find, match, gmatch, gsub, unicode
print("Telescope matcher tests passed")
