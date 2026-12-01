--[[
	Shared/Tests/TomeRoomFallback.lua
	Every Tome page keeps its painted room at EVERY window shape: the painted layout where the picture and its props fit, otherwise the
	same room picture cover fitted full-bleed behind the page (dimmed 0.35 at most) with the content on painted plates. The tests build the
	REAL Client pages (Legend, Flair, Stats, Card Sets) on the fake Roblox of Tests/FakeGui.lua, so they use the same layout functions as
	the live UI, at 1920x1080, 1404x1080 (tablet 4:3), 1280x720, 844x390 and 390x844 (plus 1024x768 and 1366x1024), and read each page
	back for:
	  room      a visible room picture (the page's own art id) covers most of the panel, behind the content
	  go tab    no label or button under the Go tab (the left GO_CLEAR px at the window's middle; inside a scroll area at any height)
	  text      15 px or more; buttons 44 px or more; nothing off screen; no two sibling labels share area (LayoutSweep.audit)
	The pure fallback maths (Engine/TomeFallback.lua) is tested at the same sizes without the fake Roblox.
	Tests that read Client source files stop at once when there is no io library (the Studio run).
]]

local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local Engine = script.Parent.Parent.Engine
local PanelLayout = require(Engine.PanelLayout)
local TomeFallback = require(Engine.TomeFallback)
local expectTrue, expectEqual = TestRunner.expectTrue, TestRunner.expectEqual

local M = {}
M.failed = {} -- Client modules that could not load on the fake Roblox (an inert stand-in is used): the tests list them
local tests = {}

M.SIZES = { { 1920, 1080 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 1024, 768 }, { 1366, 1024 } }
local function tag(size) return size[1] .. "x" .. size[2] end

-- ===== the rig: the real Client module on FakeGui (the same as the layout sweep) =====
local function newEnv(stubs)
	local FakeGui = require(script.Parent.FakeGui)
	local env, st = FakeGui.env({ studio = true, stubs = stubs })
	local map = setmetatable({}, { __index = function(_, n) local ok, m = pcall(function() return require(Engine[n]) end) if ok then return m end return nil end })
	st.services.ReplicatedStorage = {
		WaitForChild = function() return { WaitForChild = function() return FakeGui.folder(map) end } end,
		FindFirstChild = function() return nil end,
		Shared = { Engine = setmetatable({}, { __index = function(_, n) return { __module = map[n], __name = n } end }) },
	}
	return FakeGui, env, st, map
end
local function lazy() return setmetatable({}, { __index = function() return function() return nil end end }) end

-- calls.tweens counts every tween a page creates
local function liveRig(extra, size, calls)
	local noop = function() end
	local stubs = { TomeHeaderPlate = Sweep.tomeHeaderStub(), -- (PanelFullScreen is the real module: PanelTabs.attach applies it to every Tome page)
		OverlayManager = { register = noop, registerOpener = noop, closeAllExcept = noop, close = noop, open = noop }, PanelTabs = { attach = noop, setStep = noop } }
	for k, v in pairs(extra or {}) do stubs[k] = v end
	local FakeGui, env, st = newEnv(stubs)
	st.services.TweenService = { Create = function() if calls then calls.tweens = calls.tweens + 1 end return { Play = noop, Cancel = noop, Completed = FakeGui.signal() } end }
	env.workspace = { CurrentCamera = { ViewportSize = { X = size[1], Y = size[2] }, GetPropertyChangedSignal = function() return FakeGui.signal() end } }
	stubs.RoomWall = nil -- FakeGui stubs the wall empty; the real wall (its painted picture) is what these tests look for
	local loading = {}
	setmetatable(stubs, { __index = function(t, name)
		if loading[name] then return lazy() end
		loading[name] = true
		local ok, mod = pcall(FakeGui.load, "src/Client/" .. name .. ".lua", env)
		loading[name] = nil
		if not ok then M.failed[name] = tostring(mod); mod = lazy() end
		rawset(t, name, mod)
		return mod
	end })
	return FakeGui, env, st, stubs
end
local function baseDeps(FakeGui, gui, state)
	local noop = function() end
	return {
		screenGui = gui, openButton = FakeGui.new("TextButton"), polishPanel = noop, polishButton = noop, addSoftShadow = noop,
		roundCorner = function(inst) local c = FakeGui.new("UICorner"); c.Parent = inst end,
		playClickSfx = noop, addButtonHoverScale = noop, addTooltip = noop,
		popIn = function(backdrop) backdrop.Visible = true end, popOut = function(backdrop) backdrop.Visible = false end,
		getLatestState = function() return state end, StateUpdatedRemote = { OnClientEvent = FakeGui.signal() },
	}
end
local function clientSettings(calm) return { get = function(key) return calm == true and key == "reduceShake" end } end

-- the panel fills the window below the tab strip (PanelFullScreen.apply), as the real page does
local function fillScreen(FakeGui, env, gui, backdrop, panel, size, stubs, page)
	local rect = PanelLayout.fullScreenRect(size[1], size[2])
	gui.AbsoluteSize = { X = size[1], Y = size[2] }
	backdrop.Size = env.UDim2.fromOffset(size[1], size[2])
	-- what PanelFullScreen.apply forces (the real apply needs FindFirstAncestorOfClass, which FakeGui lacks): the panel owns the window below the strip
	panel:SetAttribute("FullScreenPanel", true)
	panel.AnchorPoint = { X = 0, Y = 0 }
	panel.Position = env.UDim2.fromOffset(0, rect.y)
	panel.Size = env.UDim2.new(1, 0, 1, -rect.y)
	FakeGui.layout(gui, size[1], size[2])
	FakeGui.layout(gui, size[1], size[2])
	return rect
end

-- one builder per page: FakeGui, env, gui, backdrop, panel, art key
local PAGES = {
	legend = { backdrop = "LegendBackdrop", art = { "panel_scene", "legend_room_a" }, build = function(FakeGui, env, gui, deps, state)
		state.legend = require(Engine.Legend).view({ legendPoints = 3, highestStakeUnlocked = 8 })
		FakeGui.load("src/Client/LegendPanel.lua", env).init(deps)
	end },
	flair = { backdrop = "FlairBackdrop", art = { "panel_scene", "flair_room_a" }, build = function(FakeGui, env, gui, deps, state)
		state.flair = require(Engine.Flair).view({ tavernRank = 3, highestStakeUnlocked = 1, questsDone = 4 })
		FakeGui.load("src/Client/FlairPanel.lua", env).init(deps)
	end },
	stats = { backdrop = "StatsBackdrop", art = { "panel_scene", "stats_room_a" }, build = function(FakeGui, env, gui, deps, state)
		local RH = require(Engine.RunHistory)
		state.runStats = RH.view and RH.view({}) or {}
		FakeGui.load("src/Client/StatsPanel.lua", env)(deps)
	end },
	cardsets = { backdrop = "CosmeticSetsBackdrop", art = { "collection_scene", "collection_room" }, -- the Card Sets room stands on the shared painted Collection wall
		 build = function(FakeGui, env, gui, deps, state)
		state.cosmetics = { equippedSetId = "classic_tavern", unlockedSetIds = { "classic_tavern" }, unlockedCardBackIds = { "classic" } }
		state.tips = 50
		FakeGui.load("src/Client/CosmeticSetsPanel.lua", env)(deps)
	end },
}
M.PAGES = PAGES

-- the layout function whose answer decides painted room or fallback: a test can force "the props do not fit" at any window size, so the
-- fallback is read at 1920x1080 and on a 4:3 tablet as well as on the phones that reach it for real
local DECIDER = { legend = { "LegendSceneLayout", "place" }, flair = { "FlairSceneLayout", "place" }, stats = { "StatsSceneLayout", "place" }, cardsets = { "CardSetsSceneLayout", "room" } }
function M.forced(page, fn)
	local mod = require(Engine[DECIDER[page][1]])
	local name = DECIDER[page][2]
	local real = mod[name]
	mod[name] = function(...)
		local r = real(...)
		r.ok = false
		return r
	end
	local ok, a, b, c = pcall(fn)
	mod[name] = real
	if not ok then error(a, 0) end
	return a, b, c
end

-- build a page at a size, open it and lay it out: returns the pieces a test reads
function M.open(page, size, calm, calls)
	local P = PAGES[page]
	local extra = { ClientSettings = clientSettings(calm), PopupDismiss = { attach = function() end }, PreviewMode = lazy() }
	local FakeGui, env, _, stubs = liveRig(extra, size, calls)
	local gui = FakeGui.new("ScreenGui")
	gui.AbsoluteSize = { X = size[1], Y = size[2] }
	local state = {}
	local deps = baseDeps(FakeGui, gui, state)
	P.build(FakeGui, env, gui, deps, state)
	local backdrop = gui:FindFirstChild(P.backdrop)
	local panel = backdrop:GetChildren()[1]
	local rect = fillScreen(FakeGui, env, gui, backdrop, panel, size, stubs, page)
	deps.openButton.MouseButton1Click:Fire() -- what the Tome tab does: the page lays itself out for the window and builds its content
	FakeGui.layout(gui, size[1], size[2])
	FakeGui.layout(gui, size[1], size[2])
	return { FakeGui = FakeGui, env = env, gui = gui, backdrop = backdrop, panel = panel, rect = rect, art = P.art, state = state, deps = deps }
end

-- ===== reading a built page =====
local function shown(i)
	local p = i
	while p do
		if p.Visible == false then return false end
		p = p.Parent
	end
	return true
end

-- the visible pictures of one art id: { rect, scaleType, color }
local function pictures(root, id)
	local out = {}
	for _, i in ipairs(root:GetDescendants()) do
		if i.ClassName == "ImageLabel" and i.Image == id and shown(i) and i.AbsoluteSize.X > 0 then
			out[#out + 1] = { rect = Sweep.realRect(i), scaleType = tostring(i.ScaleType), color = i.ImageColor3, inst = i }
		end
	end
	return out
end
M.pictures = pictures

-- the share of the page the biggest room picture covers
local function coverage(pics, area)
	local best = 0
	for _, p in ipairs(pics) do
		local x0, y0 = math.max(p.rect.x, area.x), math.max(p.rect.y, area.y)
		local x1, y1 = math.min(p.rect.x + p.rect.w, area.x + area.w), math.min(p.rect.y + p.rect.h, area.y + area.h)
		best = math.max(best, math.max(0, x1 - x0) * math.max(0, y1 - y0))
	end
	return best / math.max(1, area.w * area.h)
end
M.coverage = coverage

-- labels and buttons the Go tab would cover: x under GO_CLEAR over the window's middle band (inside a scroll area at any height, since it scrolls into the band)
local function underGoTab(root, w, h)
	local out = {}
	local go = TomeFallback.goTab(w, h)
	for _, i in ipairs(root:GetDescendants()) do
		local isText = (i.ClassName == "TextLabel" or i.ClassName == "TextButton") and (i.Text or "") ~= "" and (i.TextTransparency or 0) < 1
		local isBtn = (i.ClassName == "TextButton" or i.ClassName == "ImageButton") and i.Active ~= false
		if (isText or isBtn) and shown(i) and i.AbsoluteSize.X > 0 and i.AbsoluteSize.Y > 0 and i.Name ~= "CloseX" then
			local r = Sweep.realRect(i)
			local scrolled, p = false, i.Parent
			while p do if p.ClassName == "ScrollingFrame" then scrolled = true end p = p.Parent end
			local inBand = r.y < go.y + go.h and r.y + r.h > go.y
			if r.x < go.x + go.w - 0.5 and r.x + r.w > go.x and (inBand or scrolled) then
				out[#out + 1] = i.Name .. " (" .. math.floor(r.x) .. "," .. math.floor(r.y) .. " " .. math.floor(r.w) .. "x" .. math.floor(r.h) .. ")"
			end
		end
	end
	return out
end
M.underGoTab = underGoTab

function M.auditOpts()
	return {
		skip = function(i) return i.Name:sub(1, 5) == "Grab_" end,
		mayHang = function(i) return i.Name:sub(1, 4) == "Tab_" end,
		truncOk = true,
	}
end

-- the states a page is read in: its first look, then (Flair) every category tab and a few pieces of each, so the detail card shows
-- Equipped, Equip, Locked and Buy at every size
local STEPS = {
	flair = function(o, read)
		local function kids(name, prefix)
			local holder = o.panel:FindFirstChild(name)
			local out = {}
			for _, c in ipairs(holder and holder:GetChildren() or {}) do if c.Name:sub(1, #prefix) == prefix then out[#out + 1] = c end end
			return out
		end
		for t = 1, #kids("CategoryTabs", "Tab_") do
			kids("CategoryTabs", "Tab_")[t].MouseButton1Click:Fire()
			o.FakeGui.layout(o.gui, o.size[1], o.size[2])
			read("tab " .. t)
			local tiles = kids("FlairGrid", "Tile_")
			for _, k in ipairs({ 1, 2, 3, #tiles }) do
				if tiles[k] then
					tiles[k].MouseButton1Click:Fire()
					o.FakeGui.layout(o.gui, o.size[1], o.size[2])
					read("tab " .. t .. " piece " .. k)
				end
			end
		end
	end,
}

function M.check(page, size, calm)
	local calls = { tweens = 0 }
	local o = M.open(page, size, calm, calls)
	o.size = size
	local found, seen = {}, 0
	local seenKey = {}
	local function read(label)
		local res = Sweep.audit(o.backdrop, size[1], size[2], M.auditOpts())
		seen = seen + res.seen
		for _, f in ipairs(res) do
			if not seenKey[f] then seenKey[f] = true; found[#found + 1] = (label and (label .. ": ") or "") .. f end
		end
		for _, f in ipairs(underGoTab(o.backdrop, size[1], size[2])) do
			local k = "go " .. f
			if not seenKey[k] then seenKey[k] = true; found[#found + 1] = "under the Go tab: " .. f end
		end
	end
	read(nil)
	if STEPS[page] then STEPS[page](o, read) end
	local id = require(Engine.ContentArt).getImageId(o.art[1], o.art[2])
	local pics = id and pictures(o.backdrop, id) or {}
	local cov = coverage(pics, o.rect)
	if not id then found[#found + 1] = "no recorded art id for " .. o.art[2]
	elseif cov < 0.6 then found[#found + 1] = string.format("the room picture covers only %.0f percent of the page", cov * 100) end
	for _, p in ipairs(pics) do
		if p.scaleType:find("Crop", 1, true) and p.color and (p.color.r or 255) < 255 * 0.65 - 1 then found[#found + 1] = "the backdrop picture is dimmed more than 0.35" end
	end
	return found, seen, calls.tweens
end

local function sweep(page, force)
	local all, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local found, n
		if force then found, n = M.forced(page, function() return M.check(page, size, false) end) else found, n = M.check(page, size, false) end
		seen = seen + n
		for _, f in ipairs(found) do all[#all + 1] = (force and "forced " or "") .. page .. " " .. tag(size) .. " " .. f end
	end
	return all, seen
end

for _, page in ipairs({ "legend", "flair", "stats", "cardsets" }) do
	table.insert(tests, { name = "Tome fallback (forced): the " .. page .. " page with the painted props switched off still keeps its room picture, plates, Go tab strip and audit at the seven sizes", fn = function()
		if not (io and io.open) then return end
		local all, seen = sweep(page, true)
		if #all > 0 then print(page .. " forced findings (" .. #all .. "):\n" .. table.concat(all, "\n")) end
		expectTrue(seen > 10, page .. ": the forced sweep read " .. seen .. " labels")
		expectEqual(#all, 0, page .. " forced fallback has " .. #all .. " findings")
	end })
	table.insert(tests, { name = "Tome fallback: the " .. page .. " page keeps its room picture, clears the Go tab and passes the layout audit at 1920x1080, 1404x1080, 1280x720, 844x390, 390x844, 1024x768 and 1366x1024", fn = function()
		if not (io and io.open) then return end
		local all, seen = sweep(page, false)
		if #all > 0 then print(page .. " findings (" .. #all .. "):\n" .. table.concat(all, "\n")) end
		expectTrue(seen > 10, page .. ": the sweep read " .. seen .. " labels")
		expectEqual(#all, 0, page .. " has " .. #all .. " fallback findings")
	end })
end

-- ===== Calm / Reduce motion: the fallback pages create no tweens =====
for _, page in ipairs({ "legend", "flair", "stats", "cardsets" }) do
	table.insert(tests, { name = "Tome fallback: the " .. page .. " page in Calm mode (Reduce motion) creates no tween when it lays out and when its pieces are picked, painted and forced", fn = function()
		if not (io and io.open) then return end
		for _, size in ipairs({ { 1404, 1080 }, { 844, 390 }, { 390, 844 } }) do
			for _, force in ipairs({ false, true }) do
				local run = function() return M.check(page, size, true) end
				local _, _, tweens
				if force then _, _, tweens = M.forced(page, run) else _, _, tweens = run() end
				expectEqual(tweens, 0, page .. " " .. tag(size) .. (force and " forced" or "") .. " made " .. tostring(tweens) .. " tweens in Calm mode")
			end
		end
	end })
end

-- ===== the pure fallback maths, at the same sizes, without the fake Roblox =====
table.insert(tests, { name = "TomeFallback: the Go tab strip is 60 px wide over the middle of every window and the room picture is cover fitted, never stretched", fn = function()
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2]
		local go = TomeFallback.goTab(w, h)
		expectEqual(go.x, 0, "the Go tab hugs the left edge at " .. tag(size))
		expectEqual(go.w, TomeFallback.GO_CLEAR, "the strip is GO_CLEAR wide at " .. tag(size))
		expectTrue(go.y + go.h / 2 == math.floor(h / 2 - TomeFallback.GO_TAB_H / 2) + TomeFallback.GO_TAB_H / 2 and go.y >= 0 and go.y + go.h <= h, "the strip is centred and on screen at " .. tag(size))
		for _, img in ipairs({ { 1024, 1024 }, { 1536, 1024 } }) do
			local r = TomeFallback.cover(img[1], img[2], w, h)
			expectTrue(r.x <= 0.001 and r.y <= 0.001 and r.x + r.w >= w - 0.001 and r.y + r.h >= h - 0.001, "the picture covers " .. tag(size))
			expectTrue(math.abs(r.w / r.h - img[1] / img[2]) < 0.001, "the picture keeps its own shape at " .. tag(size))
		end
	end
	expectTrue(TomeFallback.DIM <= 0.35 and TomeFallback.IMAGE_COLOR[1] >= 255 * (1 - 0.35) - 1, "the backdrop dim is 0.35 at most")
end })

table.insert(tests, { name = "Legend column: at every size the crown medal, Show off plate and ten tier rows clear the Go tab, stay inside the window and never overlap", fn = function()
	local L = require(Engine.LegendCompactLayout)
	local view = require(Engine.Legend).view({ legendPoints = 3, highestStakeUnlocked = 8 })
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2] - 82
		local D = L.layout(w, h, { hint = view.hint, rewards = #view.rewards })
		local t = tag(size)
		for _, key in ipairs({ "hint", "banner", "crown", "bannerText", "show" }) do
			local r = D[key]
			expectTrue(r.x >= TomeFallback.GO_CLEAR - 0.5 and r.x + r.w <= w, key .. " clears the Go tab and fits the width at " .. t)
		end
		expectEqual(#D.rows, 10, "ten tier rows at " .. t)
		expectEqual(D.cols, (w - TomeFallback.GO_CLEAR - L.PAD >= L.TWO_COL_W) and 2 or 1, "two columns only on a wide window at " .. t)
		for i, R in ipairs(D.rows) do
			expectTrue(R.row.x >= TomeFallback.GO_CLEAR - 0.5 and R.row.x + R.row.w <= w, "row " .. i .. " inside the width at " .. t)
			expectTrue(R.medal.w >= 44 and R.text.x + R.text.w <= R.row.x + R.row.w, "row " .. i .. " medal 44 px, words inside the plate at " .. t)
			expectTrue(L.lines(view.rewards[i].text, 15, R.text.w) <= 2, "reward " .. i .. " name fits two lines at " .. t)
			for j = 1, i - 1 do
				local A, B = R.row, D.rows[j].row
				local hit = A.x < B.x + B.w and B.x < A.x + A.w and A.y < B.y + B.h and B.y < A.y + A.h
				expectTrue(not hit, "rows " .. j .. " and " .. i .. " apart at " .. t)
			end
		end
		expectTrue(D.crown.x >= D.banner.x and D.bannerText.x >= D.crown.x + D.crown.w, "the crown medal and the level words do not share area at " .. t)
		expectTrue(D.guide.h >= 44 and D.guide.x >= TomeFallback.GO_CLEAR - 0.5 and D.guide.x + D.guide.w <= w, "the Marks and boons plate is 44 px and clear of the Go tab at " .. t)
	end
end })

table.insert(tests, { name = "Stats column: the plaques, four ledger plates and six shelves clear the Go tab, fit the width and never overlap at every size", fn = function()
	local SL = require(Engine.StatsSceneLayout)
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2] - 82
		local t = tag(size)
		local D = SL.column(w, h, { ledger = 7, runs = 8, hall = 7, bests = 3 })
		local list = {}
		for i, r in ipairs(D.plaques) do list[#list + 1] = { "plaque " .. i, r } end
		for _, name in ipairs(SL.COLUMN_ORDER) do list[#list + 1] = { name, D.sections[name] } end
		for i, r in ipairs(D.shelves) do list[#list + 1] = { "shelf " .. i, r } end
		for i, a in ipairs(list) do
			local r = a[2]
			expectTrue(r.x >= TomeFallback.GO_CLEAR - 0.5 and r.x + r.w <= w and r.y >= 0 and r.y + r.h <= D.canvasH, a[1] .. " inside the page and clear of the Go tab at " .. t)
			for j = 1, i - 1 do
				local B = list[j][2]
				expectTrue(not (r.x < B.x + B.w and B.x < r.x + r.w and r.y < B.y + B.h and B.y < r.y + r.h), a[1] .. " and " .. list[j][1] .. " apart at " .. t)
			end
		end
		expectTrue(D.scroll.y >= SL.TOP and D.scroll.y + D.scroll.h <= h - SL.BOTTOM + 0.5, "the scroll edge is on screen between the title strip and the footer at " .. t)
		local cols = SL.rowCols(D.sections.ledger.inner.w)
		expectTrue(cols.labelW + 4 <= cols.valueX and cols.valueX + cols.valueW <= D.sections.ledger.inner.w, "a ledger label and its value never share area at " .. t)
	end
end })

table.insert(tests, { name = "Flair plain layout: tabs, grid, preview plate and detail card clear the Go tab and stay inside the panel at every size, tabs wrap to two 44 px rows on a phone", fn = function()
	local FL = require(Engine.FlairRoomLayout)
	local function hit(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2] - 82
		local t = tag(size)
		local r = FL.rects(w, h, TomeFallback.GO_CLEAR, 4)
		for _, key in ipairs({ "tabs", "grid", "plate", "mirror", "detail" }) do
			local q = r[key]
			expectTrue(q.x >= TomeFallback.GO_CLEAR - 0.5 and q.x + q.w <= w and q.y >= r.topH - 0.5 and q.y + q.h <= h - r.bottomH + 0.5, key .. " clear of the Go tab, inside the panel and between the header and footer at " .. t)
		end
		expectTrue(r.mirror.y + r.mirror.h <= r.detail.y and r.detail.y + r.detail.h <= r.plate.y + r.plate.h, "the glass, the detail card and the plate stack without overlap at " .. t)
		expectTrue(not hit(r.tabs, r.grid) and not hit(r.grid, r.plate) and not hit(r.tabs, r.plate), "tabs, grid and plate apart at " .. t)
		for i, tab in ipairs(FL.tabRects(r.tabs, 4, r.narrow)) do
			expectTrue(tab.h >= 44 or not r.narrow, "tab " .. i .. " is 44 px tall on a phone at " .. t)
			expectTrue(tab.w >= (r.narrow and 44 or 120) and tab.x >= r.tabs.x and tab.x + tab.w <= r.tabs.x + r.tabs.w + 0.5, "tab " .. i .. " inside its strip at " .. t)
		end
		local parts = FL.detailParts({ w = r.detail.w, h = r.detail.h }, true, 3)
		for i, b in ipairs(parts.buttons) do expectTrue(b.h >= 44 or r.detail.h < 80, "card button " .. i .. " is 44 px at " .. t) end
	end
	expectEqual(FL.tabGrid(330, 4, true).rows, 2, "four tabs on a 330 px phone take two rows")
	expectEqual(FL.tabGrid(700, 4, true).rows, 1, "four tabs on a 700 px strip keep one row")
end })

table.insert(tests, { name = "Card Sets list: the plain list clears the Go tab on a phone and a tablet and the painted shelf keeps tiles wide enough for two name lines", fn = function()
	local LL = require(Engine.CardSetsListLayout)
	local SS = require(Engine.CardSetsSceneLayout)
	for _, compact in ipairs({ true, false }) do
		local r = LL.scrollRect(compact, TomeFallback.GO_CLEAR)
		expectTrue(r.x >= TomeFallback.GO_CLEAR, "the list starts right of the Go tab strip (compact " .. tostring(compact) .. ")")
		expectTrue(r.w <= -(r.x + 8), "the list keeps a margin on the right (compact " .. tostring(compact) .. ")")
	end
	for _, size in ipairs(M.SIZES) do
		local pw, ph = SS.roomPanel(size[1], size[2])
		local p = SS.room(pw, ph - SS.TOP - SS.BOTTOM, 20, 1)
		if p.ok then expectTrue(p.cells[1].tile.w >= SS.TILE_MIN, "tiles are " .. SS.TILE_MIN .. " px or wider at " .. tag(size)) end
	end
end })

-- ===== the Collection hub: the gallery room is painted at every shape =====
table.insert(tests, { name = "Tome fallback: the Collection hub is the painted gallery room at the seven sizes (the room picture behind the six hotspots, nothing under the Go tab)", fn = function()
	if not (io and io.open) then return end
	local CS = require(script.Parent.CollectionScene)
	local id = require(Engine.ContentArt).getImageId("collection_scene", "collection_room")
	expectTrue(id ~= nil, "the gallery room has a recorded picture")
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local c = CS.build({ fullScreen = true })
		c.resize(size[1], size[2])
		c.open()
		local W, H = c.panel.AbsoluteSize.X, c.panel.AbsoluteSize.Y
		c.env.workspace.CurrentCamera.ViewportSize = { X = size[1], Y = size[2] }
		c.gui.AbsoluteSize = { X = size[1], Y = size[2] }
		c.backdrop.AbsoluteSize = { X = size[1], Y = size[2] }
		c.panel.AbsolutePosition = { X = 0, Y = 82 }
		require(script.Parent.FakeGui).layout(c.gui, size[1], size[2])
		local pics = pictures(c.backdrop, id)
		if #pics == 0 then found[#found + 1] = tag(size) .. " no visible room picture" end
		for _, f in ipairs(underGoTab(c.backdrop, size[1], size[2])) do found[#found + 1] = tag(size) .. " under the Go tab: " .. f end
		seen = seen + #pics
	end
	if #found > 0 then print("Collection hub findings:\n" .. table.concat(found, "\n")) end
	expectEqual(#found, 0, "the Collection hub has " .. #found .. " fallback findings")
end })


-- ===== Flair detail card and header, Legend footer: read from the REAL pages at the seven sizes =====
-- PanelFullScreen.heal can make a panel taller than the window shows (Studio hides the bottom of the ScreenGui): the page lays out for the
-- height without that extra, so the tests open each page with no extra and with 50 px of it.
local STRIP_BOTTOM = PanelLayout.STRIP_BOTTOM
local function withExtra(o, extra)
	if extra <= 0 then return end
	local size = o.size
	o.panel:SetAttribute("FullScreenExtra", extra)
	o.panel.Size = o.env.UDim2.new(1, 0, 1, -(size[2] - o.rect.h) + extra)
	o.FakeGui.layout(o.gui, size[1], size[2])
	o.FakeGui.layout(o.gui, size[1], size[2])
end
local function descendantsNamed(root, name)
	local out = {}
	for _, i in ipairs(root:GetDescendants()) do if i.Name == name then out[#out + 1] = i end end
	return out
end
local function hit(a, b) return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01 and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01 end

-- the findings for Flair: the card and its words inside the visible page, the header under the tab strip
local function flairFindings(size, extra, forced)
	local run = function()
		local o = M.open("flair", size)
		o.size = size
		withExtra(o, extra)
		local found = {}
		local pr = Sweep.realRect(o.panel)
		local visibleBottom = pr.y + pr.h - extra
		local function check(label)
			local card = descendantsNamed(o.panel, "DetailCard")[1]
			if card and shown(card) then
				local c = Sweep.realRect(card)
				if c.y + c.h > visibleBottom - 8 + 0.5 then found[#found + 1] = label .. ": the detail card ends at " .. math.floor(c.y + c.h) .. ", past " .. math.floor(visibleBottom - 8) end
				local name = card:FindFirstChild("CardName") or card:GetChildren()[1]
				for _, ch in ipairs(card:GetChildren()) do
					if (ch.ClassName == "TextLabel" or ch.ClassName == "TextButton") and shown(ch) and ch.AbsoluteSize.X > 0 then
						local r = Sweep.realRect(ch)
						if r.x < c.x - 0.5 or r.y < c.y - 0.5 or r.x + r.w > c.x + c.w + 0.5 or r.y + r.h > c.y + c.h + 0.5 then
							found[#found + 1] = label .. ": " .. ch.Name .. " sticks out of the detail card"
						end
						if ch.ClassName == "TextLabel" and ch.Text ~= "" and r.y < c.y + math.floor(c.h * 0.25) - 0.5 and ch.Name ~= "StatusLabel" then
							found[#found + 1] = label .. ": " .. ch.Name .. " sits on the parchment's top curl"
						end
					end
				end
			else
				found[#found + 1] = label .. ": no visible detail card"
			end
			local title = o.panel:FindFirstChild("TitleBox")
			if title then
				local t = Sweep.realRect(title)
				if t.y - 3 < STRIP_BOTTOM + 8 then found[#found + 1] = label .. ": the title plate starts " .. math.floor(t.y - 3 - STRIP_BOTTOM) .. " px under the tab strip" end
				local bundle = o.panel:FindFirstChild("FlairBundle")
				if bundle and shown(bundle) then
					local b = Sweep.realRect(bundle)
					if hit({ x = t.x, y = t.y, w = t.w, h = t.h }, b) then found[#found + 1] = label .. ": the title and the Flair Bundle chip overlap" end
					if b.y < STRIP_BOTTOM + 8 then found[#found + 1] = label .. ": the Flair Bundle chip touches the tab strip" end
					if b.x + b.w > pr.x + pr.w - 52 then found[#found + 1] = label .. ": the Flair Bundle chip runs under the close X" end
				end
			end
		end
		check("first look")
		local tabs = o.panel:FindFirstChild("CategoryTabs")
		for t, tab in ipairs(tabs and tabs:GetChildren() or {}) do
			if tab.Name:sub(1, 4) == "Tab_" then
				tab.MouseButton1Click:Fire()
				o.FakeGui.layout(o.gui, size[1], size[2])
				check("tab " .. t)
			end
		end
		return found
	end
	if forced then return M.forced("flair", run) end
	return run()
end

table.insert(tests, { name = "Flair page: the detail card and its buttons end 8 px or more above the page bottom, words clear the parchment's curl, and the title plate clears the tab strip, Bundle chip and close X at the seven sizes (painted, plain and with 50 px of heal height)", fn = function()
	if not (io and io.open) then return end
	local all = {}
	for _, size in ipairs(M.SIZES) do
		for _, extra in ipairs({ 0, 50 }) do
			for _, forced in ipairs({ false, true }) do
				for _, f in ipairs(flairFindings(size, extra, forced)) do all[#all + 1] = tag(size) .. (forced and " plain" or "") .. (extra > 0 and " +heal" or "") .. " " .. f end
			end
		end
	end
	if #all > 0 then print("Flair card findings (" .. #all .. "):\n" .. table.concat(all, "\n")) end
	expectEqual(#all, 0, "Flair card and header have " .. #all .. " findings")
end })

table.insert(tests, { name = "FlairRoomLayout.rects: the preview plate and detail card end 8 px above the page bottom, the title box starts 10 px down, the card text starts under the curl, at the seven sizes", fn = function()
	local FL = require(Engine.FlairRoomLayout)
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2] - (STRIP_BOTTOM + 2)
		for _, goClear in ipairs({ 0, TomeFallback.GO_CLEAR }) do
			local r = FL.rects(w, h, goClear, 4)
			local t = tag(size)
			expectTrue(r.detail.y + r.detail.h <= h - 8, "the detail card ends 8 px or more above the page bottom at " .. t)
			expectTrue(r.plate.y + r.plate.h <= h - r.bottomH, "the plate ends above the footer line at " .. t)
			expectTrue(r.mirror.y + r.mirror.h <= r.detail.y, "the preview ends above the card at " .. t)
			expectTrue(r.title.y - 3 + (STRIP_BOTTOM + 2) >= STRIP_BOTTOM + 8, "the title plate clears the tab strip by 8 px at " .. t)
			expectTrue(r.bundle.y >= r.title.y and not hit(r.title, r.bundle) and r.bundle.x + r.bundle.w <= w - 52, "the Bundle chip clears the title and the close X at " .. t)
			expectTrue(r.title.y + r.title.h <= r.topH and r.bundle.y + r.bundle.h <= r.topH, "the header stays above the columns at " .. t)
			local p = FL.detailParts({ w = r.detail.w, h = r.detail.h }, true, 3)
			expectTrue(p.name.y >= math.floor(r.detail.h * 0.25), "the card name starts under the parchment's top curl at " .. t)
			expectTrue(p.name.y + p.name.h + 4 <= p.buttons[1].y + 0.5 or r.detail.h < 96, "the card name ends 4 px or more above its buttons at " .. t)
			for i, b in ipairs(p.buttons) do expectTrue(b.y + b.h <= r.detail.h - 6, "card button " .. i .. " ends inside the parchment's bottom edge at " .. t) end
		end
	end
end })

-- the findings for Legend: the footer plate and the scrolling list never overlap, the last row is reachable by scrolling
local function legendFindings(size, extra, forced)
	local run = function()
		local o = M.open("legend", size)
		o.size = size
		withExtra(o, extra)
		local found = {}
		local pr = Sweep.realRect(o.panel)
		local visibleBottom = pr.y + pr.h - extra
		local guide = o.panel:FindFirstChild("GuideButton")
		local col = o.panel:FindFirstChild("CompactColumn")
		if not guide or not shown(guide) then return { "no visible Marks and boons plate" } end
		local g = Sweep.realRect(guide)
		if g.h < 44 - 0.01 then found[#found + 1] = "the Marks and boons plate is " .. math.floor(g.h) .. " px tall" end
		if g.y + g.h > visibleBottom + 0.5 then found[#found + 1] = "the Marks and boons plate runs past the page bottom" end
		if col and shown(col) then
			local c = Sweep.realRect(col)
			if hit(c, g) then found[#found + 1] = "the scroll list (ends " .. math.floor(c.y + c.h) .. ") overlaps the Marks and boons plate (starts " .. math.floor(g.y) .. ")" end
			if c.y + c.h > g.y - 8 + 0.5 then found[#found + 1] = "the scroll list ends less than 8 px above the Marks and boons plate" end
			local last = 0
			for _, i in ipairs(col:GetChildren()) do
				if i.Name:sub(1, 9) == "RowPlate" .. "" or i.Name:sub(1, 8) == "RowPlate" then
					last = math.max(last, i.Position.Y.Offset + i.Size.Y.Offset)
				end
			end
			if last > 0 and col.CanvasSize.Y.Offset < last then found[#found + 1] = "the last tier row cannot be scrolled fully into view" end
			if last == 0 then found[#found + 1] = "no tier rows read back" end
		end
		return found
	end
	if forced then return M.forced("legend", run) end
	return run()
end

table.insert(tests, { name = "Legend page: the Marks and boons footer plate (44 px) never overlaps the scrolling tier list and the last row scrolls into view at the seven sizes (painted, plain and with 50 px of heal height)", fn = function()
	if not (io and io.open) then return end
	local all = {}
	for _, size in ipairs(M.SIZES) do
		for _, extra in ipairs({ 0, 50 }) do
			for _, forced in ipairs({ false, true }) do
				for _, f in ipairs(legendFindings(size, extra, forced)) do all[#all + 1] = tag(size) .. (forced and " plain" or "") .. (extra > 0 and " +heal" or "") .. " " .. f end
			end
		end
	end
	if #all > 0 then print("Legend footer findings (" .. #all .. "):\n" .. table.concat(all, "\n")) end
	expectEqual(#all, 0, "Legend footer has " .. #all .. " findings")
end })

table.insert(tests, { name = "LegendCompactLayout: the scroll list ends 8 px or more above the 44 px Marks and boons plate and the plate ends above the page bottom at the seven sizes", fn = function()
	local L = require(Engine.LegendCompactLayout)
	local view = require(Engine.Legend).view({ legendPoints = 3, highestStakeUnlocked = 8 })
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2] - (STRIP_BOTTOM + 2)
		local D = L.layout(w, h, { hint = view.hint, rewards = #view.rewards })
		local t = tag(size)
		expectTrue(D.guide.h >= 44, "the plate is 44 px tall at " .. t)
		expectTrue(D.scroll.y + D.scroll.h <= D.guide.y - 8, "the list ends 8 px above the plate at " .. t)
		expectTrue(D.guide.y + D.guide.h <= h - 8, "the plate ends 8 px above the page bottom at " .. t)
		expectTrue(D.canvasH >= D.rows[#D.rows].row.y + D.rows[#D.rows].row.h, "the canvas holds the last row at " .. t)
	end
end })

M.tests = tests
return setmetatable(tests, { __index = M })
