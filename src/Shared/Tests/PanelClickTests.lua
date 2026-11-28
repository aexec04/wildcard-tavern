-- Panel clicks stay in the panel: every panel body sinks clicks, and Legend reward medallions open a detail card inside the panel.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local PANELS = { "BadgesPanel", "Collection", "CosmeticSetsPanel", "FlairPanel", "QuestsPanel", "DailyRewardsPanel", "NewsPanel", "StatsPanel",
	"SeasonPanel", "MusicPanel", "StorePanel", "LegendPanel" }

table.insert(tests, { name = "Legend detail card: words for locked and unlocked rewards of every kind", fn = function()
	local D = require(script.Parent.Parent.Engine.LegendDetail)
	local L = require(script.Parent.Parent.Engine.Legend)
	local locked = D.describe({ level = 7, kind = "cardBack", text = "Card back: Gold Crest", reached = false }, 3)
	expectTrue(locked.status == "Locked" and locked.name == "Gold Crest" and locked.kind == "Card back", "locked card back")
	expectTrue(locked.how:find("Legend level 7", 1, true) ~= nil, "a locked reward says the level needed")
	local open = D.describe({ level = 1, kind = "title", text = "Title: Regular", reached = true }, 1)
	expectTrue(open.status == "Unlocked" and open.preview == "title", "unlocked title")
	local view = L.view({ highestStakeUnlocked = 8, legendPoints = 0 })
	for _, row in ipairs(view.rewards) do
		local d = D.describe(row, view.level)
		expectTrue(d.name ~= "" and d.how ~= "" and d.need == "Legend level " .. row.level, "every Legend reward has a detail card: level " .. row.level)
		expectTrue(not (d.name .. d.how):find("\u{2014}") and not (d.name .. d.how):find("%-%-"), "no dashes in the detail words")
	end
end })

table.insert(tests, { name = "Every panel body is Active so a click never reaches the game behind; Legend medallions are tappable", fn = function()
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	for _, name in ipairs(PANELS) do
		local src = read("src/Client/" .. name .. ".lua")
		expectTrue(src ~= nil and src:find("panel.Active = true", 1, true) ~= nil, name .. " panel body must set Active = true")
	end
	local legend = read("src/Client/LegendPanel.lua")
	local _, n = legend:gsub("makeTappable%(m, row%)", "")
	expectTrue(n >= 2, "both Legend medallion builders call makeTappable")
	expectTrue(legend:find("detailCard.Active = true", 1, true) ~= nil and legend:find("MouseButton1Click", 1, true) ~= nil, "the detail card sinks clicks and has a Got it button")
	expectTrue(read("src/Client/LegendCompact.lua"):find("env.makeTappable", 1, true) ~= nil, "phone Legend rows are tappable too")
	local guard = read("src/Client/InputGuard.lua")
	expectTrue(guard:find("frame.Active = true", 1, true) ~= nil, "InputGuard sinks clicks on every Backdrop frame")
end })

return tests
