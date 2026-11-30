-- Art preload plan: every key the launch plan fetches is read by a live screen (Engine/ContentArt.PreloadPlan), and the plan stays small.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

-- keys read through a computed name, not a quoted literal: rank medals are "tier_" .. n (Engine/TavernRank.medalKey)
local COMPUTED = { rank_medals = function(key) return key:match("^tier_[1-6]$") ~= nil end }

table.insert(tests, { name = "Art preload: every key the plan loads exists in its map and has a launch phase", fn = function()
	local CA = require(ENGINE.ContentArt)
	local n = 0
	for _, k in ipairs(CA.planKeys()) do
		n = n + 1
		local map = CA[k[1]]
		expectTrue(type(map) == "table", k[1] .. " is a ContentArt category")
		expectTrue(type(map[k[2]]) == "string" and map[k[2]] ~= "", k[1] .. "." .. k[2] .. " has an Image id (phase " .. k[3] .. ")")
	end
	expectTrue(n > 100, "the plan lists its keys")
end })

table.insert(tests, { name = "Art preload: every id in the eager and account plans is rbxassetid:// plus a plain number (no Decal urls, no stray text)", fn = function()
	local CA = require(ENGINE.ContentArt)
	local bad = {}
	for _, k in ipairs(CA.planKeys()) do
		local v = CA[k[1]][k[2]]
		local digits = type(v) == "string" and v:match("^rbxassetid://(%d+)$")
		if not digits or digits == "0" or #digits < 5 or #digits > 19 then bad[#bad + 1] = k[1] .. "." .. k[2] .. "=" .. tostring(v) end
	end
	expectTrue(#bad == 0, "ids that are not rbxassetid://<number>: " .. table.concat(bad, ", "))
	for _, phase in ipairs(CA.PreloadPlan) do
		for _, u in ipairs(CA.collectUrls(phase.items)) do
			expectTrue(u:match("^rbxassetid://%d+$") ~= nil, phase.name .. " url " .. tostring(u))
		end
	end
end })

table.insert(tests, { name = "Art preload: the eager launch phases load few images and the Collection is not preloaded at launch", fn = function()
	local CA = require(ENGINE.ContentArt)
	local eager = 0
	for _, phase in ipairs(CA.PreloadPlan) do
		for _, item in ipairs(phase.items) do
			expectTrue(item[1] ~= "patrons" and item[1] ~= "recipes" and item[1] ~= "boss_rounds" and item[1] ~= "house_passes" and item[1] ~= "titles",
				item[1] .. " belongs to the Collection, which CollectionWarm and the open tab load")
		end
		if not phase.deferred then eager = eager + #CA.collectUrls(phase.items) end
	end
	expectTrue(eager <= 40, "eager launch images stay at or under 40 (now " .. eager .. ")")
end })

table.insert(tests, { name = "Art preload: every preloaded key is read somewhere in live source (not only listed in its map)", fn = function()
	if not io then return end -- Studio has no io; the plain runner does the scan
	local root = (debug.getinfo(1, "S").source:match("^@(.*)/src/Shared/Tests/") or ".")
	local CA = require(ENGINE.ContentArt)
	local p = io.popen('find "' .. root .. '/src" -name "*.lua" -not -path "*/Tests/*"')
	if not p then return end
	local parts = {}
	for path in p:lines() do
		local isArtMap = path:match("/Engine/[%w]*Art%.lua$") ~= nil
		if not isArtMap then
			local f = io.open(path, "r")
			if f then parts[#parts + 1] = f:read("a"); f:close() end
		end
	end
	p:close()
	local corpus = table.concat(parts, "\n")
	expectTrue(#corpus > 100000, "the source scan found the live files")
	local dead = {}
	for _, k in ipairs(CA.planKeys()) do
		local cat, key = k[1], k[2]
		local ok = corpus:find("[\"']" .. key:gsub("%p", "%%%0") .. "[\"']") ~= nil
		if not ok then ok = corpus:find("%." .. key:gsub("%p", "%%%0") .. "%f[^%w_]") ~= nil end -- BackgroundArt.shop_bg style reads
		if not ok and COMPUTED[cat] then ok = COMPUTED[cat](key) end
		if not ok then dead[#dead + 1] = cat .. "." .. key end
	end
	expectTrue(#dead == 0, "preloaded but read nowhere: " .. table.concat(dead, ", "))
end })

return tests
