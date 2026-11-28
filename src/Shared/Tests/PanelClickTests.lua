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

table.insert(tests, { name = "Main menu: New Run hides until a hand is played; the Deal Me In highlight is an oval round the table, not the whole zone", fn = function()
	local Gate = require(script.Parent.Parent.Engine.NewRunGate)
	expectTrue(not Gate.show(nil) and not Gate.show({}) and not Gate.show({ runsStarted = 3, handsPlayedTotal = 0 }), "a fresh profile hides New Run")
	expectTrue(Gate.show({ handsPlayedTotal = 1 }) and Gate.show({ handsPlayedTotal = 400 }), "a played profile shows New Run")
	local R = require(script.Parent.Parent.Engine.MenuRoomLayout)
	expectTrue(R.hugRect("jukebox", 500, 400) == nil, "only Deal Me In gets the oval")
	for _, size in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 640, 360 } }) do
		local P = R.pic.play
		local w, h = math.floor(size[1] * (P.r - P.l)), math.floor(size[2] * (P.b - P.t))
		local o = R.hugRect("play", w, h)
		expectTrue(o and o.oval, "play highlight is an oval")
		expectTrue(o.x >= 0 and o.y >= 0 and o.x + o.w <= w and o.y + o.h <= h, "the oval stays inside the hit rect at " .. size[1])
		expectTrue(o.w < w * 0.8 and o.h < h * 0.6, "the oval is the table top, not the whole zone, at " .. size[1])
		-- the table top is the lower-middle of the zone: its centre sits inside the oval
		expectTrue(o.x < w * 0.25 and o.x + o.w > w * 0.75 and o.y < h * 0.35 and o.y + o.h > h * 0.6, "the oval covers the painted table top and deck at " .. size[1])
	end
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	local hot = read("src/Client/MenuHotspots.lua")
	expectTrue(hot:find("hugRect(hs.id", 1, true) ~= nil and hot:find("UDim.new(0.5, 0)", 1, true) ~= nil, "MenuHotspots draws the play highlight as an oval")
	expectTrue(read("src/Server/init.server.lua"):find("handsPlayedTotal = profile.stats.handsPlayedTotal", 1, true) ~= nil, "the server state carries handsPlayedTotal")
	expectTrue(read("src/Client/init.client.lua"):find("MenuNewRunGate", 1, true) ~= nil, "the hub feeds the New Run gate")
end })

table.insert(tests, { name = "Hand card selection border: child strokes with the card's own corner radius; tutorial Skip is readable and 44 px", fn = function()
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	local hub = read("src/Client/init.client.lua")
	local corner = hub:find('bc.Name = "CardCorner"; bc.CornerRadius = UDim.new(0.06, 0); bc.Parent = button', 1, true)
	local stroke = hub:find('cardStroke.Name = "SelectionStroke"', 1, true)
	expectTrue(corner and stroke and corner < stroke, "the card button gets its corner before the SelectionStroke")
	expectTrue(hub:find('ec.CornerRadius = UDim.new(0.06, 0)', 1, true) ~= nil, "the pick edge uses the same 0.06 radius as the card corner")
	expectTrue(hub:find('e.Name = "PickEdge"', 1, true) ~= nil and hub:find("e.ZIndex = button.ZIndex + 60", 1, true) ~= nil, "the pick edge is a child of the card above its neighbours")
	local hint = read("src/Client/GuidedHint.lua")
	expectTrue(hint:find("skipBtn.BackgroundTransparency = 0", 1, true) ~= nil and hint:find("skipBtn.TextColor3 = Color3.fromRGB(250, 235, 200)", 1, true) ~= nil, "Skip has a solid plate and cream text")
	expectTrue(hint:find("math.max(44, sr.h)", 1, true) ~= nil, "Skip is at least 44 px tall")
end })

table.insert(tests, { name = "One hand readout: the plate under the round plate carries the whole line, the centre strip and the Play Hand line are off", fn = function()
	local P = require(script.Parent.Parent.Engine.Gameplay2Preview)
	local L = require(script.Parent.Parent.Engine.Gameplay2Layout)
	expectTrue(P.STRIP_ON == false, "the centre strip is retired")
	local line = P.line({ name = "Straight Flush", chips = 100, mult = 8 }, 3)
	for _, sz in ipairs({ { 1920, 957 }, { 1280, 720 }, { 1024, 600 }, { 800, 450 } }) do
		local r = L.rects(sz[1], sz[2])
		local base = P.namePlate(r)
		local wide = P.namePlate(r, nil, line)
		if base then
			expectTrue(wide and wide.w >= base.w and wide.y == base.y and wide.h == base.h, "the readout plate keeps its row and only widens at " .. sz[1])
			expectTrue(wide.x >= r.stage.x and wide.x + wide.w <= r.stage.x + r.stage.w, "the readout plate stays inside the stage at " .. sz[1])
			for _, s in ipairs(r.slots or {}) do
				if s.card then expectTrue(wide.y + wide.h <= s.card.y or wide.x + wide.w <= s.card.x or s.card.x + (s.card.w or 0) <= wide.x or s.card.y + (s.card.h or 0) <= wide.y, "the readout plate stays clear of the Patron seats at " .. sz[1]) end
			end
		end
	end
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	local hub = read("src/Client/init.client.lua")
	expectTrue(hub:find("HandReadout).set(playButton, nil, nil)", 1, true) ~= nil, "the hub never feeds the old line above Play Hand")
	local g2 = read("src/Client/Gameplay2.lua")
	expectTrue(g2:find("nw.Text = self.previewRich or self.previewName", 1, true) ~= nil, "the name plate shows the rich full line")
end })

return tests
