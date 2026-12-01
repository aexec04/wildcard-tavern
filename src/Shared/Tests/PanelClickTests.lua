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

-- ===== Tab switches show their page on the click frame (no blank phase) =====
-- Daily / Weekly board: a tab already fetched paints its rows in the same call as the click, while the server is asked again in the background.
table.insert(tests, { name = "Daily board tabs: a visited board paints its rows on the click frame, a new one shows loading rows, opening keeps the last answer", fn = function()
	if not (io and io.open) then return end
	local FakeGui = require(script.Parent.FakeGui)
	local Engine = script.Parent.Parent.Engine
	local noop = function() end
	local opener
	local stubs = {
		OverlayManager = { closeAllExcept = noop, register = noop, registerOpener = function(_, fn) opener = fn end },
		MenuTitleHider = { bind = noop }, PopupDismiss = { attach = noop },
		CloseX = { retire = noop, attach = noop },
		PanelArt = { add = function() return {} end },
		RowSkin = { get = function() return nil end },
		ClientSettings = { motionAllowed = function() return false end, get = function() return false end },
		TavernKit = { setPlateTab = noop },
	}
	local env, st = FakeGui.env({ studio = true, stubs = stubs })
	local map = setmetatable({}, { __index = function(_, n) local ok, m = pcall(function() return require(Engine[n]) end) if ok then return m end return nil end })
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return FakeGui.folder(map) end } end }
	local Panel = FakeGui.load("src/Client/DailyLeaderboard.lua", env)
	local calls = {}
	local function remote(name, rows)
		return { InvokeServer = function(_, bucket, scope)
			calls[#calls + 1] = name
			if coroutine.isyieldable() then coroutine.yield() end -- the server answers a moment later: the fake parks the thread until runWaiting()
			local top = {}
			for i = 1, rows do top[i] = { rank = i, name = name .. i, depth = i, tips = i * 10, userId = 100 + i } end
			return { ok = true, dateKey = "2026-01-01", top = top, yourBestOk = false }
		end }
	end
	local gui = FakeGui.new("ScreenGui")
	Panel({ screenGui = gui, polishPanel = noop, polishButton = noop, roundCorner = noop, addSoftShadow = noop, playClickSfx = noop,
		leaderboardButton = FakeGui.new("TextButton"), GetDailyLeaderboardRemote = remote("D", 3), GetWeeklyLeaderboardRemote = remote("W", 2),
		GetEndlessLeaderboardRemote = remote("E", 1), addButtonHoverScale = noop,
		popIn = function(b) b.Visible = true end, popOut = function(b) b.Visible = false end })
	local backdrop = gui:FindFirstChild("DailyLeaderboardBackdrop")
	local panel = backdrop:GetChildren()[1]
	local scroll
	for _, c in ipairs(panel:GetChildren()) do if c.ClassName == "ScrollingFrame" then scroll = c end end
	local function tab(word) for _, c in ipairs(panel:GetChildren()) do if c.ClassName == "TextButton" and (c.Text or ""):find(word, 1, true) then return c end end end
	local function rows() local n, loading = 0, 0 for _, c in ipairs(scroll:GetChildren()) do if c.ClassName == "Frame" then n = n + 1 if c.Name == "LoadingRow" then loading = loading + 1 end end end return n, loading end
	opener()
	expectTrue(backdrop.Visible, "the board is on screen in the same call as the open")
	local n, loading = rows()
	expectTrue(n > 0 and loading == n, "a board never fetched shows loading rows at once, not an empty page")
	st.runWaiting()
	n, loading = rows()
	expectTrue(n == 3 and loading == 0, "the Daily answer paints its three rows")
	tab("Weekly").MouseButton1Click:Fire()
	n, loading = rows()
	expectTrue(n > 0 and loading == n, "the first visit to Weekly shows loading rows in the click frame")
	st.runWaiting(); st.runWaiting()
	n, loading = rows()
	expectTrue(n == 2 and loading == 0, "the Weekly answer paints its two rows")
	local before = #calls
	tab("Daily").MouseButton1Click:Fire()
	n, loading = rows()
	expectTrue(n == 3 and loading == 0, "back on Daily the three rows are there in the same call as the click, with no server answer yet")
	expectTrue(#calls == before + 1 or #calls == before, "the refresh runs in the background (at most one more call)")
	backdrop.Visible = false
	opener()
	n, loading = rows()
	expectTrue(n == 3 and loading == 0, "opening the board again shows the last answer on the open frame")
end })

-- Season: the opener shows the panel and its tier tiles in the same call
table.insert(tests, { name = "Season opens with its tier tiles on the click frame", fn = function()
	if not (io and io.open) then return end
	local FakeGui = require(script.Parent.FakeGui)
	local Engine = script.Parent.Parent.Engine
	local noop = function() end
	local SeasonTrack = require(Engine.SeasonTrack)
	local first = SeasonTrack.window(SeasonTrack.Seasons[1])
	local view = SeasonTrack.view({ seasonId = SeasonTrack.Seasons[1].id, seasonXp = 400, seasonClaimed = { [1] = true } }, first + 5, nil)
	local opener
	local stubs = {
		OverlayManager = { closeAllExcept = noop, register = noop, registerOpener = function(_, fn) opener = fn end },
		ArtIcon = { apply = noop }, TitleBand = { attach = noop }, PanelTabs = { attach = noop },
		TavernKit = { ringColor = function(c) return c end, plateSetId = function() return "classic_tavern" end, setPlateButton = noop },
		Cue = { play = noop }, ClaimGlow = { glow = noop }, StorePanel = { priceText = function() return "Coming soon" end },
		SeasonPreviewView = { init = function() return { hide = noop } end },
	}
	local env, st = FakeGui.env({ studio = true, stubs = stubs })
	local map = setmetatable({}, { __index = function(_, n) local ok, m = pcall(function() return require(Engine[n]) end) if ok then return m end return nil end })
	local remotes = { WaitForChild = function() return { FireServer = noop } end }
	st.services.ReplicatedStorage = { WaitForChild = function(_, n) if n == "Remotes" then return remotes end return { WaitForChild = function() return FakeGui.folder(map) end } end }
	local SeasonPanel = FakeGui.load("src/Client/SeasonPanel.lua", env)
	local gui = FakeGui.new("ScreenGui")
	gui.AbsoluteSize = { X = 1280, Y = 720 }
	SeasonPanel.init({ screenGui = gui, openButton = FakeGui.new("TextButton"), polishPanel = noop, polishButton = noop, roundCorner = noop, addSoftShadow = noop,
		playClickSfx = noop, addTooltip = noop, popIn = function(b) b.Visible = true end, popOut = function(b) b.Visible = false end, addButtonHoverScale = noop,
		getLatestState = function() return { season = view } end, StateUpdatedRemote = { OnClientEvent = { Connect = noop } } })
	local backdrop = gui:FindFirstChild("SeasonBackdrop")
	opener()
	expectTrue(backdrop.Visible, "Season is visible in the same call as the open")
	local tiles = 0
	for _, d in ipairs(backdrop:GetDescendants()) do if tostring(d.Name):find("^Tier_") then tiles = tiles + 1 end end
	expectTrue(tiles >= 1, "its tier tiles are built in the same call (" .. tiles .. ")")
end })

-- The page motion never hides a page: a tab switch is static, everything else starts from 0.95 scale and 60 percent opacity in 0.12 s
table.insert(tests, { name = "Tab switch motion: popIn on a switch is static, other pops start visible and finish within 0.12 s; settings buttons open the next page at once", fn = function()
	if not io then return end
	local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("a"); f:close(); return s end
	local vh = read("src/Client/VisualHelpers.lua")
	expectTrue(vh:find("require(script.Parent.OverlayManager).switching()", 1, true) ~= nil, "popIn asks whether a page switch is under way")
	expectTrue(vh:find("startTransparency(targetTransparency)", 1, true) ~= nil, "the backdrop never fades in from fully clear")
	local settings = read("src/Client/Settings.lua")
	expectTrue(settings:find("popOut(settingsBackdrop, settingsPanel, nil, function()", 1, true) == nil, "no Settings button opens its page only after the fade-out finished")
	local ledger = read("src/Client/LedgerBook.lua")
	expectTrue(ledger:find("PageVeil", 1, true) == nil, "the ledger paints a page straight away in Calm mode")
end })

return tests
