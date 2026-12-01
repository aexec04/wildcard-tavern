--[[
	Shared/Tests/LayoutSweep.lua
	The phone and window sweep for the Tome and account screens: Settings, Gear menu, Daily Quests, Card Sets and Card Backs, Flair, Legend,
	Badges, Stats, the Tome tabs and the Tutorial overlay. Each screen is built (the REAL Client module on FakeGui where it can be, the pure
	Engine layout otherwise) at 360x640, 640x360, 1280x720 and 1920x1080 and read back for:
	  text      15 px or larger (after any UIScale)
	  buttons   44 px or larger in both directions
	  inside    nothing leaves the screen, and a label or button stays inside the parent that holds it
	  overlap   no two sibling labels or buttons share area (a nested frame is not overlap)
	  long text the longest Patron, Recipe, Card Set and Boss names fit their plates
	FakeGui lays out Position and Size only (no UIListLayout), so a parent with a list or grid layout is not checked for sibling overlap.
	The file returns a list of tests the way EngineTests builds its own; EngineTests appends them.
	Tests that read Client source files stop at once when there is no io library (the Studio run).
]]

local TestRunner = require(script.Parent.TestRunner)
local Engine = script.Parent.Parent.Engine
local PanelLayout = require(Engine.PanelLayout)
local expectTrue, expectEqual = TestRunner.expectTrue, TestRunner.expectEqual

local M = {}
M.DEBUG = os and os.getenv and os.getenv("SWEEP_DEBUG") ~= nil
local tests = {}

M.SIZES = { { 360, 640 }, { 640, 360 }, { 1280, 720 }, { 1920, 1080 } }
M.MIN_TEXT, M.MIN_TOUCH = 15, 44
local TOL = 1.5

local LISTS = { UIListLayout = true, UIGridLayout = true, UIPageLayout = true, UITableLayout = true }
local TEXTS = { TextLabel = true, TextButton = true }
local BUTTONS = { TextButton = true, ImageButton = true }
local GUIS = { Frame = true, TextLabel = true, TextButton = true, ImageLabel = true, ImageButton = true, ScrollingFrame = true, CanvasGroup = true }

local function shown(i)
	local p = i
	while p do
		if p.Visible == false then return false end
		p = p.Parent
	end
	return true
end

local function kids(i, class)
	local out = {}
	for _, c in ipairs(i:GetChildren()) do
		if c.ClassName == class then out[#out + 1] = c end
	end
	return out
end

-- a UIScale grows a frame around its anchor point; FakeGui lays everything out unscaled, so apply every scale up the tree
local function realRect(i)
	local x, y = i.AbsolutePosition.X, i.AbsolutePosition.Y
	local w, h = i.AbsoluteSize.X, i.AbsoluteSize.Y
	local k = 1
	local p = i
	while p do
		for _, c in ipairs(kids(p, "UIScale")) do
			local ks = c.Scale or 1
			if ks ~= 1 and p.AbsolutePosition and p.AbsoluteSize then
				local a = p.AnchorPoint or { X = 0, Y = 0 }
				local px, py, pw, ph = p.AbsolutePosition.X, p.AbsolutePosition.Y, p.AbsoluteSize.X, p.AbsoluteSize.Y
				x = px + a.X * pw * (1 - ks) + (x - px) * ks
				y = py + a.Y * ph * (1 - ks) + (y - py) * ks
				w, h = w * ks, h * ks
				k = k * ks
			end
		end
		p = p.Parent
	end
	return { x = x, y = y, w = w, h = h }, k
end
M.realRect = realRect

local function path(i)
	local parts, p = {}, i
	while p and p.Parent do
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return table.concat(parts, ".")
end

-- width of a text: ASCII 0.56 em, a symbol or emoji one em, tags and variation selectors free
local function lineWidth(text, size)
	local total = 0
	for _, cp in utf8.codes(text) do
		if cp < 128 then total = total + size * 0.56
		elseif cp ~= 0xFE0F and cp ~= 0x200D then total = total + size end
	end
	return total
end
local function textWidth(text, size)
	text = text:gsub("<[^>]*>", "")
	local widest = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do widest = math.max(widest, lineWidth(line, size)) end
	return widest
end
M.textWidth = textWidth

-- number of lines a wrapped text needs in w px
local function wrapLines(text, size, w)
	text = text:gsub("<[^>]*>", "")
	local n = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do
		local cur, lines = 0, 1
		for word in line:gmatch("%S+") do
			local ww = lineWidth(word, size)
			local sp = lineWidth(" ", size)
			if cur > 0 and cur + sp + ww > w then lines = lines + 1; cur = ww else cur = cur + (cur > 0 and sp or 0) + ww end
		end
		n = n + lines
	end
	return n
end

local function overlap(a, b)
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return w > TOL and h > TOL and w * h or 0
end
local function holds(a, b)
	return a.x <= b.x + TOL and a.y <= b.y + TOL and a.x + a.w >= b.x + b.w - TOL and a.y + a.h >= b.y + b.h - TOL
end

-- Read a built screen. opts.skip(inst) leaves an instance out, opts.truncOk lets an ellipsis label run past its width, opts.canvas = true when the root scrolls (rects may run below the window).
function M.audit(root, w, h, opts)
	opts = opts or {}
	local out = { seen = 0, buttons = 0 }
	local function add(i, why) out[#out + 1] = path(i) .. ": " .. why end
	local function skip(i) return opts.skip and opts.skip(i) end
	local list = root:GetDescendants()
	table.insert(list, 1, root)
	local rects = {}
	for _, i in ipairs(list) do
		if GUIS[i.ClassName] and i.AbsoluteSize and i.AbsoluteSize.X > 0 and i.AbsoluteSize.Y > 0 and shown(i) and not skip(i) then
			local r, k = realRect(i)
			rects[i] = r
			local isText = TEXTS[i.ClassName] and (i.Text or "") ~= "" and (i.TextTransparency or 0) < 1
			local isBtn = BUTTONS[i.ClassName] and i.Active ~= false
			if isText then
				out.seen = out.seen + 1
				if not i.TextScaled then
					local px = i.TextSize * k
					if px < M.MIN_TEXT - 0.01 then add(i, string.format("text %.1f px (at scale %.2f), %d needed", px, k, M.MIN_TEXT)) end
					local need = textWidth(i.Text, i.TextSize) * k
					-- opts.truncOk: a one line label that ends in an ellipsis (TextTruncate AtEnd) is meant to be shorter than its text
					if not i.TextWrapped and need > r.w + 2 and not (opts.truncOk and tostring(i.TextTruncate):find("AtEnd", 1, true)) then
						add(i, string.format("text \"%s\" needs about %.0f px, the label is %.0f", i.Text:sub(1, 40), need, r.w))
					elseif i.TextWrapped then
						local lines = wrapLines(i.Text, i.TextSize * k, r.w)
						local hh = lines * (i.TextSize * k + 2)
						if hh > r.h + 4 and not opts.wrapOk then
							add(i, string.format("wrapped text \"%s\" needs %d lines (%.0f px), the label is %.0f tall", i.Text:sub(1, 40), lines, hh, r.h))
						end
					end
				end
			end
			if isBtn then
				out.buttons = out.buttons + 1
				if (r.w < M.MIN_TOUCH - 0.5 or r.h < M.MIN_TOUCH - 0.5) and i.Name ~= "CloseX" then
					add(i, string.format("button %.0fx%.0f, %d needed", r.w, r.h, M.MIN_TOUCH))
				elseif i.Name == "CloseX" and (r.w < M.MIN_TOUCH - 0.5 or r.h < M.MIN_TOUCH - 0.5) then
					add(i, string.format("close button %.0fx%.0f, %d needed", r.w, r.h, M.MIN_TOUCH))
				end
			end
			if isText or isBtn then
				local maxY = h
				if opts.canvas then maxY = math.huge end
				-- a rect inside a ScrollingFrame is reached by scrolling
				local scrolled = false
				local p = i.Parent
				while p do
					if p.ClassName == "ScrollingFrame" then scrolled = true end
					p = p.Parent
				end
				if not scrolled and (r.x < -TOL or r.y < -TOL or r.x + r.w > w + TOL or r.y + r.h > maxY + TOL) then
					add(i, string.format("off screen (%.0f,%.0f %.0fx%.0f in %dx%d)", r.x, r.y, r.w, r.h, w, h))
				end
			end
		end
	end
	-- an invisible hit area (a transparent button with no words) may be bigger than what it covers and may lie over it
	local function hitArea(i) return BUTTONS[i.ClassName] and (i.Text or "") == "" and (i.BackgroundTransparency or 0) >= 0.99 end
	-- a glyph chip (a lock, a check or a stamp: one or two symbols) is meant to sit on the medal or card it marks
	local function chip(i) return TEXTS[i.ClassName] and (i.Text or "") ~= "" and (utf8.len(i.Text) or 99) <= 2 and (i.Name == "LockChip" or i.Name == "Tick" or #i.Text > 0 and not i.Text:match("^[%w]")) end
	-- a label or button stays inside the frame that holds it (a scrolling parent holds its canvas, not its window)
	for i, r in pairs(rects) do
		local isText = TEXTS[i.ClassName] and (i.Text or "") ~= ""
		local isBtn = BUTTONS[i.ClassName]
		local par = i.Parent
		if (isText or isBtn) and par and rects[par] and par.ClassName ~= "ScrollingFrame" and not skip(par) and not hitArea(i) and not (opts.mayHang and opts.mayHang(i)) then
			local pr = rects[par]
			local ov = 4 -- a corner chip may hang 4 px past its holder
			if r.x < pr.x - ov or r.y < pr.y - ov or r.x + r.w > pr.x + pr.w + ov or r.y + r.h > pr.y + pr.h + ov then
				if not (par.ClassName == "Frame" and (par.Size.X.Scale == 1 and par.Size.Y.Scale == 1) and par.Parent and par.Parent.ClassName == "ScreenGui") then
					add(i, string.format("leaves its parent %s (%.0f,%.0f %.0fx%.0f vs %.0f,%.0f %.0fx%.0f)", par.Name, r.x, r.y, r.w, r.h, pr.x, pr.y, pr.w, pr.h))
				end
			end
		end
	end
	-- two sibling labels or buttons never share area (a parent with a list or grid layout is placed by Roblox, which FakeGui does not run)
	local function sibs(node)
		local hasList = false
		for _, c in ipairs(node:GetChildren()) do
			if LISTS[c.ClassName] then hasList = true end
		end
		if not hasList then
			local pool = {}
			for _, c in ipairs(node:GetChildren()) do
				if rects[c] and (BUTTONS[c.ClassName] or (TEXTS[c.ClassName] and (c.Text or "") ~= "")) and not skip(c) and not hitArea(c) and not chip(c) then pool[#pool + 1] = c end
			end
			for a = 1, #pool do
				for b = a + 1, #pool do
					local A, B = pool[a], pool[b]
					local ra, rb = rects[A], rects[B]
					if not holds(ra, rb) and not holds(rb, ra) and overlap(ra, rb) > 0 then
						add(A, string.format("overlaps its sibling %s by about %.0f px", B.Name, overlap(ra, rb) ^ 0.5))
					end
				end
			end
		end
		for _, c in ipairs(node:GetChildren()) do sibs(c) end
	end
	sibs(root)
	return out
end


-- Known findings per page and size (see reportBudget). Counts only go down.
M.BUDGETS = {
	cardSets = {},
	-- The real Card Sets & Backs page: its plain list was built for desktop widths. Measured on the fake Roblox first, then fixed.
	cardSetsPage = {},
}

-- ===== shared rig =====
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
local function report(name, found, seen, minSeen)
	if #found > 0 then print(name .. " findings:\n" .. table.concat(found, "\n")) end
	expectTrue(seen >= (minSeen or 1), name .. ": the sweep read " .. seen .. " labels")
	expectEqual(#found, 0, name .. " has " .. #found .. " layout findings")
end

-- Pages whose plain (non painted) fallback was never laid out for a phone keep a per size budget of known findings: 1280x720 and 1920x1080 must be
-- clean, the phone sizes may not get worse. Every budget below is a live Studio look plus a design call, not a pass.
local function reportBudget(name, found, seen, budgets, minSeen)
	local count, over = {}, {}
	local function keyOf(f) return f:match("^(%a+ %d+x%d+)") or f:match("^(%d+x%d+)") end
	for _, f in ipairs(found) do
		local sz = keyOf(f)
		count[sz] = (count[sz] or 0) + 1
	end
	for _, f in ipairs(found) do
		local sz = keyOf(f)
		if (budgets[sz] or 0) == 0 then over[#over + 1] = f end
	end
	for sz, n in pairs(count) do
		if (budgets[sz] or 0) > 0 and n > budgets[sz] then
			over[#over + 1] = name .. " at " .. sz .. " has " .. n .. " findings, the budget is " .. budgets[sz]
		end
	end
	if M.DEBUG then for sz, n in pairs(count) do print(name, sz, "findings", n, "budget", budgets[sz] or 0) end if os.getenv("SWEEP_DEBUG") == "2" then print(table.concat(found, "\n")) end end
	if #over > 0 then print(name .. " findings over budget:\n" .. table.concat(over, "\n")) end
	expectTrue(seen >= (minSeen or 1), name .. ": the sweep read " .. seen .. " labels")
	expectEqual(#over, 0, name .. " has " .. #over .. " findings over its budget")
end

table.insert(tests, { name = "Layout sweep: Card Sets and Card Backs rooms at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local stubs = { ClientSettings = { get = function() return false end }, PanelFullScreen = { fit = function(_, w, h) return w, h end, screenSize = function(_, fallback) return fallback end, setRect = function(panel, size) panel.Size = size end }, Tooltip = { new = function() return lazy() end },
		TavernKit = lazy(), NewRibbon = { attach = function() end }, SetSkin = lazy() }
	local FakeGui, env = newEnv(stubs)
	local CardSetsRoom = FakeGui.load("src/Client/CardSetsRoom.lua", env)
	local CosmeticSets, CardBacks = require(Engine.CosmeticSets), require(Engine.CardBacks)
	local found, seen = {}, 0
	for _, tab in ipairs({ "sets", "backs" }) do
		for _, size in ipairs(M.SIZES) do
			local gui, panel = FakeGui.new("ScreenGui"), FakeGui.new("Frame")
			panel.Parent = gui
			gui.AbsoluteSize = { X = size[1], Y = size[2] }
			panel.Size = env.UDim2.fromOffset(size[1], size[2]); panel.AbsolutePosition = { X = 0, Y = 0 }; panel.AbsoluteSize = { X = size[1], Y = size[2] }
			local room = CardSetsRoom.new({ panel = panel, screenGui = gui, roundCorner = function() end, playClickSfx = function() end,
				label = function() return FakeGui.new("TextLabel") end, isOpen = function() return true end, hide = {},
				CosmeticSets = CosmeticSets, CardBacks = CardBacks, CardBackView = { thumb = function(parent) local f = FakeGui.new("Frame"); f.Parent = parent; return f end }, SetSkin = stubs.SetSkin,
				getState = function() return { cosmetics = { equippedSetId = "classic_tavern", unlockedSetIds = { "classic_tavern" } } } end,
				actions = { equipSet = function() end, buySet = function() end, equipBack = function() end, preview = function() end }, backHint = function() return "Win a run" end })
			room.layout(); room.paint()
			if tab == "backs" and room.on then
				local function find(node) for _, k in ipairs(node:GetChildren()) do if k.ClassName == "TextButton" and k.Text == "Card Backs" then return k end local r = find(k) if r then return r end end end
				local b = find(panel)
				if b then b.MouseButton1Click:Fire() end
			end
			FakeGui.layout(gui, size[1], size[2])
			local res = M.audit(panel, size[1], size[2])
			seen = seen + res.seen; if M.DEBUG then print(tab, size[1], size[2], "labels", res.seen, "buttons", res.buttons) end
			for _, f in ipairs(res) do found[#found + 1] = tab .. " " .. size[1] .. "x" .. size[2] .. " " .. f end
		end
	end
	reportBudget("Card Sets room", found, seen, M.BUDGETS.cardSets, 5)
end })

table.insert(tests, { name = "Layout sweep: Daily Rewards and Daily Quests scroll at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local noop = function() end
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local stubs = {
			OverlayManager = { closeAllExcept = noop, register = noop, registerOpener = noop },
			MenuTitleHider = { bind = noop }, TitleBand = { attach = noop }, PanelTabs = { attach = noop },
			RowSkin = { get = function() return nil end }, ArtIcon = { apply = noop },
			ClientSettings = { get = function() return false end },
			TavernKit = { ringColor = function(c) return c end, plateSetId = function() return "classic_tavern" end },
		}
		local FakeGui, env, st = newEnv(stubs)
		st.services.TweenService = { Create = function() return { Play = noop } end }
		local QuestsPanel = FakeGui.load("src/Client/QuestsPanel.lua", env)
		stubs.QuestsPanel = QuestsPanel
		local DailyRewardsPanel = FakeGui.load("src/Client/DailyRewardsPanel.lua", env)
		local gui = FakeGui.new("ScreenGui")
		gui.AbsoluteSize = { X = size[1], Y = size[2] }
		local LoginStreak, Quests = require(Engine.LoginStreak), require(Engine.Quests)
		local login = LoginStreak.view({ loginStreak = 3 })
		login.secondsToNextDay = 3600
		local view = Quests.view({}, 20000, 18000)
		view.quests[1].done, view.quests[1].progress = true, view.quests[1].goal
		local state = { login = login, dailyQuests = view }
		local deps = { screenGui = gui, openButton = FakeGui.new("TextButton"), polishPanel = noop, polishButton = noop, roundCorner = noop,
			playClickSfx = noop, popIn = noop, popOut = noop, getLatestState = function() return state end }
		QuestsPanel.init(deps)
		DailyRewardsPanel.init(deps)
		for _, p in ipairs({ { QuestsPanel, "QuestsBackdrop" }, { DailyRewardsPanel, "DailyRewardsBackdrop" } }) do
			local backdrop = gui:FindFirstChild(p[2])
			backdrop.Visible = true
			p[1].update({})
			FakeGui.layout(gui, size[1], size[2])
			-- a gift emoji is a stand-in for the painted reward icon (ArtIcon covers it), not text to read
			local res = M.audit(backdrop, size[1], size[2], { skip = function(i) return i.ClassName == "TextLabel" and (i.Text or ""):byte(1) ~= nil and (i.Text or ""):byte(1) >= 240 end })
			seen = seen + res.seen
			if M.DEBUG then print(p[2], size[1], size[2], "labels", res.seen, "buttons", res.buttons) end
			for _, f in ipairs(res) do found[#found + 1] = p[2] .. " " .. size[1] .. "x" .. size[2] .. " " .. f end
		end
	end
	report("Daily Rewards and Quests", found, seen, 12)
end })

table.insert(tests, { name = "Layout sweep: Badges trophy room and zoomed wall at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local BS = require(script.Parent.BadgeScene)
	local FakeGui = require(script.Parent.FakeGui)
	local Badges = require(Engine.Badges)
	local ids = {}
	for _, c in ipairs(Badges.Chips or {}) do ids[#ids + 1] = c.id end
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local scene = BS.build({ badgeIds = {} })
		scene.resize(size[1], size[2])
		scene.panel:SetAttribute("FullScreenPanel", true) -- the live Tome page is owned by PanelFullScreen: the panel never resizes itself
		for _, view in ipairs({ "room", "wall" }) do
			scene.open() -- opening first: the panel sizes itself, then the full screen rect below replaces that size and the room lays out again
			if view == "wall" then scene.pick("Roads") end
			-- a Tome page is a full screen scene: the panel fills the window below the tab strip (PanelFullScreen)
			local rect = PanelLayout.fullScreenRect(size[1], size[2])
			scene.panel.AnchorPoint = { X = 0, Y = 0 }
			scene.panel.Position = scene.env.UDim2.fromOffset(rect.x, rect.y)
			scene.panel.Size = scene.env.UDim2.fromOffset(rect.w, rect.h)
			FakeGui.layout(scene.gui, size[1], size[2])
			FakeGui.layout(scene.gui, size[1], size[2])
			local res = M.audit(scene.panel, size[1], size[2])
			seen = seen + res.seen
			if M.DEBUG then print("badges", view, size[1], size[2], "labels", res.seen, "buttons", res.buttons) end
			for _, f in ipairs(res) do found[#found + 1] = view .. " " .. size[1] .. "x" .. size[2] .. " " .. f end
		end
	end
	report("Badges", found, seen, 3)
end })

table.insert(tests, { name = "Badge wall on a phone: when the furniture leaves medals under 40 px the wall is a scrolling grid of 64 px medals with readable plates", fn = function()
	if not (io and io.open) then return end
	local BS = require(script.Parent.BadgeScene)
	local FakeGui = require(script.Parent.FakeGui)
	local W, BRL = require(Engine.BadgeWallLayout), require(Engine.BadgeRoomLayout)
	local grids, seen = 0, 0
	for _, size in ipairs({ { 360, 640 }, { 640, 360 }, { 1280, 720 }, { 1920, 1080 } }) do
		local rect = PanelLayout.fullScreenRect(size[1], size[2])
		local bw, bh = rect.w - 2 * BRL.SIDE, rect.h - (BRL.AREA_TOP + BRL.FOOTER)
		for _, chip in ipairs({ "Roads", "Masters", "Night", "Special" }) do
			local scene = BS.build({ badgeIds = { "wins_1" } })
			scene.open()
			scene.resize(size[1], size[2])
			scene.board.AbsoluteSize = { X = bw, Y = bh } -- the real board of a full screen page
			scene.pick(chip)
			scene.panel.AnchorPoint = { X = 0, Y = 0 }
			scene.panel.Position = scene.env.UDim2.fromOffset(rect.x, rect.y)
			scene.panel.Size = scene.env.UDim2.fromOffset(rect.w, rect.h)
			FakeGui.layout(scene.gui, size[1], size[2])
			local where = " (" .. chip .. " at " .. size[1] .. "x" .. size[2] .. ")"
			local drawn = W.layout(chip, nil, bw, bh)
			local tiny = W.isPhoneBoard(bw, bh) and W.minSize(drawn.items) < W.PHONE_MIN
			local gridFrame = scene.board:FindFirstChild("PhoneGrid")
			if tiny then
				grids = grids + 1
				expectTrue(gridFrame ~= nil, "the wall scrolls a grid when its medals would be tiny" .. where)
				local pg = W.phoneGrid(chip, nil, bw)
				expectTrue(pg.canvasH > 0 and #pg.items == #W.members(chip), "a medal for every badge" .. where)
				for i, it in ipairs(pg.items) do
					local pr = W.plateRect(it)
					local plateLeft, plateRight = it.x + pr.x, it.x + pr.x + pr.w
					expectTrue(it.size >= 44 and plateLeft >= 0 and plateRight <= bw, "medal and plate inside the board width" .. where)
					expectTrue(W.plateLines(W.plateText(require(Engine.Badges).getById(it.id), false), pr.w, 15) <= 2, it.id .. " name fits its two line plate" .. where)
					for j = i + 1, #pg.items do
						local o = pg.items[j]
						local a = { x = it.x, y = it.y, w = it.size, h = it.size + W.NAMEPLATE_H }
						local b = { x = o.x, y = o.y, w = o.size, h = o.size + W.NAMEPLATE_H }
						expectEqual(overlap(a, b), 0, it.id .. " and " .. o.id .. " do not overlap" .. where)
					end
				end
				-- every medal the live wall hung is at least the grid size and on its canvas
				local n = 0
				for _, d in ipairs(gridFrame:GetChildren()) do
					if d.Name:sub(1, 6) == "Badge_" then n = n + 1; expectTrue(d.Size.X.Offset >= W.GRID_MEDAL, "live medal is " .. W.GRID_MEDAL .. " px" .. where) end
				end
				expectEqual(n, #pg.items, "every badge hangs on the grid" .. where)
				local res = M.audit(scene.board, size[1], size[2], {})
				seen = seen + res.seen
				for _, f in ipairs(res) do if not f:find("Badge_") then expectTrue(false, "badge grid finding" .. where .. ": " .. f) end end
			else
				expectTrue(gridFrame == nil, "a roomy wall keeps its furniture" .. where)
			end
		end
	end
	expectTrue(grids >= 4, "the phone sizes use the grid for several walls (" .. grids .. ")")
end })

-- The Tome page header (Client/TomeHeaderPlate) with plain numbers: the same Engine/TomeHeader rects and the same 36 px kept clear of the round X
local function off(x, y) return { X = { Scale = 0, Offset = x }, Y = { Scale = 0, Offset = y } } end
function M.tomeHeaderStub()
	local TomeHeader = require(Engine.TomeHeader)
	return { attach = function(panel, pageId, titleLabel, subLabel, opts)
		local function relayout()
			local sz = panel.AbsoluteSize
			if sz.X < 100 or (opts and (opts.follow or opts.hug)) then return end
			local L = TomeHeader.layout(sz.X, sz.Y, subLabel ~= nil)
			for _, r in ipairs({ L.title, L.sub }) do if r then r.x, r.w = r.x + 36, math.max(0, r.w - 72) end end
			local tr = TomeHeader.textRect(L.title)
			titleLabel.Position, titleLabel.Size = off(tr.x, tr.y), off(tr.w, tr.h)
			if subLabel and L.sub then
				local sr = TomeHeader.textRect(L.sub)
				subLabel.Position, subLabel.Size = off(sr.x, sr.y), off(sr.w, sr.h)
			end
		end
		panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
		relayout()
		return { plates = {}, relayout = relayout }
	end }
end

-- A rig that loads the REAL Client modules a screen needs: any module that is not stubbed is loaded from src/Client on the same fake
-- Roblox (cycles and modules that cannot load on it fall back to an inert stand-in).
local function liveRig(extra, size)
	local noop = function() end
	local stubs = { PanelFullScreen = { fit = function(_, w, h) return w, h end, screenSize = function(_, fallback) return fallback end, setRect = function(panel, size, pos) if size then panel.Size = size end if pos then panel.Position = pos end return true end, owns = function() return false end, apply = noop }, TomeHeaderPlate = M.tomeHeaderStub() }
	for k, v in pairs(extra or {}) do stubs[k] = v end
	local FakeGui, env, st = newEnv(stubs)
	st.services.TweenService = { Create = function() return { Play = noop, Cancel = noop, Completed = FakeGui.signal() } end }
	size = size or { 1280, 720 }
	env.workspace = { CurrentCamera = { ViewportSize = { X = size[1], Y = size[2] }, GetPropertyChangedSignal = function() return FakeGui.signal() end } }
	local loading, failed = {}, {}
	setmetatable(stubs, { __index = function(t, name)
		if loading[name] then return lazy() end
		loading[name] = true
		local ok, mod = pcall(FakeGui.load, "src/Client/" .. name .. ".lua", env)
		loading[name] = nil
		if not ok then failed[name] = tostring(mod); mod = lazy() end
		rawset(t, name, mod)
		return mod
	end })
	return FakeGui, env, st, stubs, failed
end
local function baseDeps(FakeGui, env, gui, size, state)
	local noop = function() end
	return {
		screenGui = gui, openButton = FakeGui.new("TextButton"), polishPanel = noop, polishButton = noop, addSoftShadow = noop,
		roundCorner = function(inst) local c = FakeGui.new("UICorner"); c.Parent = inst end,
		playClickSfx = noop, addButtonHoverScale = noop, addTooltip = noop,
		popIn = function(backdrop) backdrop.Visible = true end, popOut = function(backdrop) backdrop.Visible = false end,
		getLatestState = function() return state end, StateUpdatedRemote = { OnClientEvent = FakeGui.signal() },
	}
end
-- full screen Tome page: the panel fills the window below the tab strip (PanelFullScreen.apply)
local function fillScreen(FakeGui, env, gui, backdrop, panel, size)
	local rect = PanelLayout.fullScreenRect(size[1], size[2])
	gui.AbsoluteSize = { X = size[1], Y = size[2] }
	backdrop.Size = env.UDim2.fromOffset(size[1], size[2])
	panel.AnchorPoint = { X = 0, Y = 0 }
	panel.Position = env.UDim2.fromOffset(rect.x, rect.y)
	panel.Size = env.UDim2.fromOffset(rect.w, rect.h)
	FakeGui.layout(gui, size[1], size[2])
	FakeGui.layout(gui, size[1], size[2])
end

table.insert(tests, { name = "Layout sweep: Legend hall at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local FakeGui, env, st, stubs, failed = liveRig({ ClientSettings = { get = function() return false end }, PanelTabs = { attach = function() end, setStep = function() end } }, size)
		local gui = FakeGui.new("ScreenGui")
		gui.AbsoluteSize = { X = size[1], Y = size[2] }
		local state = { legend = require(Engine.Legend).view({ legendPoints = 3, highestStakeUnlocked = 8 }) }
		local Legend = FakeGui.load("src/Client/LegendPanel.lua", env)
		local ok, err = pcall(Legend.init, baseDeps(FakeGui, env, gui, size, state))
		if not ok then error("LegendPanel on the fake Roblox: " .. tostring(err), 0) end
		local backdrop = gui:FindFirstChild("LegendBackdrop") or gui:GetChildren()[1]
		backdrop.Visible = true
		local panel = backdrop:GetChildren()[1]
		fillScreen(FakeGui, env, gui, backdrop, panel, size)
		local res = M.audit(backdrop, size[1], size[2])
		seen = seen + res.seen
		if M.DEBUG then for n, e in pairs(failed) do print("could not load", n, e:sub(1, 120)) end print("legend", size[1], size[2], "labels", res.seen, "buttons", res.buttons) end
		for _, f in ipairs(res) do found[#found + 1] = size[1] .. "x" .. size[2] .. " " .. f end
	end
	report("Legend", found, seen, 3)
end })

table.insert(tests, { name = "Legend phone column: below 640x520 the page is one scrolling column that scrolls, never wider than the window, with 44 px Marks and boons", fn = function()
	local L = require(Engine.LegendCompactLayout)
	expectTrue(L.isCompact(360, 578) and L.isCompact(640, 298) and L.isCompact(639, 900) and L.isCompact(900, 519), "phone and short windows get the column")
	expectTrue(not L.isCompact(640, 520) and not L.isCompact(1218, 658), "640x520 and up keep the plain hall or the painted room")
	local view = require(Engine.Legend).view({ legendPoints = 3, highestStakeUnlocked = 8 })
	for _, size in ipairs({ { 360, 578 }, { 640, 298 }, { 320, 480 } }) do
		local w, h = size[1], size[2]
		local D = L.layout(w, h, { hint = view.hint, rewards = #view.rewards })
		expectEqual(#D.rows, 10, "ten reward rows at " .. w)
		expectTrue(D.canvasH > D.scroll.h, "the column scrolls at " .. w .. "x" .. h)
		for _, key in ipairs({ "hint", "banner", "show" }) do
			expectTrue(D[key].x >= 0 and D[key].x + D[key].w <= w, key .. " inside the width at " .. w)
		end
		expectTrue(D.guide.h >= 44 and D.guide.w >= 44 and D.guide.x >= 0 and D.guide.x + D.guide.w <= w and D.guide.y + D.guide.h <= h, "the Marks and boons plate is 44 px and on screen at " .. w)
		for i, R in ipairs(D.rows) do
			expectTrue(R.text.x + R.text.w <= w and R.medal.w >= 44, "row " .. i .. " inside the width at " .. w)
			if i > 1 then expectTrue(R.row.y >= D.rows[i - 1].row.y + D.rows[i - 1].row.h, "rows do not overlap at " .. w) end
			expectTrue(L.lines(view.rewards[i].text, 15, R.text.w) <= 2, "reward " .. i .. " name fits two lines at " .. w)
		end
		local S = D.showParts
		expectTrue(S.back.x + S.back.w <= S.preview.x, "the Show off text stops before the card back at " .. w)
	end
end })

table.insert(tests, { name = "Layout sweep: the real Card Sets & Backs page (plain list on a phone, painted room when big) at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local noop = function() end
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		local FakeGui, env, st, stubs, failed = liveRig({ ClientSettings = { get = function() return false end }, PanelTabs = { attach = noop, setStep = noop },
			OverlayManager = { register = noop, registerOpener = noop, closeAllExcept = noop, close = noop, open = noop }, PopupDismiss = { attach = noop }, PreviewMode = lazy() }, size)
		local gui = FakeGui.new("ScreenGui")
		gui.AbsoluteSize = { X = size[1], Y = size[2] }
		local state = { cosmetics = { equippedSetId = "classic_tavern", unlockedSetIds = { "classic_tavern" }, unlockedCardBackIds = { "classic" } }, tips = 50 }
		local mod = FakeGui.load("src/Client/CosmeticSetsPanel.lua", env)
		local deps = baseDeps(FakeGui, env, gui, size, state)
		local ok, err = pcall(mod, deps)
		if not ok then error("CosmeticSetsPanel on the fake Roblox: " .. tostring(err), 0) end
		local backdrop = gui:FindFirstChild("CosmeticSetsBackdrop")
		backdrop.Visible = true
		local panel = backdrop:GetChildren()[1]
		fillScreen(FakeGui, env, gui, backdrop, panel, size)
		local res = M.audit(backdrop, size[1], size[2], {})
		seen = seen + res.seen
		if M.DEBUG then for n, e in pairs(failed) do print("could not load", n, e:sub(1, 120)) end print("cardsets", size[1], size[2], "labels", res.seen, "buttons", res.buttons, "findings", #res) end
		for _, f in ipairs(res) do found[#found + 1] = size[1] .. "x" .. size[2] .. " " .. f end
	end
	reportBudget("Card Sets page", found, seen, M.BUDGETS.cardSetsPage, 5)
end })

table.insert(tests, { name = "Layout sweep: Stats ledger and Flair dressing room at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local found, seen = {}, 0
	local noopTabs = { attach = function() end, setStep = function() end }
	for _, page in ipairs({ "Stats", "Flair" }) do
		for _, size in ipairs(M.SIZES) do
			local FakeGui, env, st, stubs, failed = liveRig({ ClientSettings = { get = function() return false end }, PanelTabs = noopTabs }, size)
			local gui = FakeGui.new("ScreenGui")
			gui.AbsoluteSize = { X = size[1], Y = size[2] }
			local state = { runStats = require(Engine.RunHistory).view and require(Engine.RunHistory).view({}) or {}, flair = {}, cosmetics = {}, store = {} }
			local deps = baseDeps(FakeGui, env, gui, size, state)
			local mod = FakeGui.load("src/Client/" .. page .. "Panel.lua", env)
			local ok, err = pcall(function() if type(mod) == "function" then mod(deps) else mod.init(deps) end end)
			if not ok then error(page .. "Panel on the fake Roblox: " .. tostring(err), 0) end
			local backdrop = gui:FindFirstChild(page .. "Backdrop") or gui:GetChildren()[1]
			backdrop.Visible = true
			local panel = backdrop:GetChildren()[1]
			fillScreen(FakeGui, env, gui, backdrop, panel, size)
			local res = M.audit(backdrop, size[1], size[2], {
				-- the ledger's page-turn strips are drag zones (the page tabs and Close are the buttons), and its ribbon tabs stand out past the book's edge by design
				skip = function(i) return i.Name:sub(1, 5) == "Grab_" end,
				mayHang = function(i) return i.Name:sub(1, 4) == "Tab_" end,
			})
			seen = seen + res.seen
			if M.DEBUG then for n, e in pairs(failed) do print("could not load", n, e:sub(1, 120)) end print(page, size[1], size[2], "labels", res.seen, "buttons", res.buttons, "findings", #res) end
			for _, f in ipairs(res) do found[#found + 1] = page .. " " .. size[1] .. "x" .. size[2] .. " " .. f end
		end
	end
	report("Stats and Flair", found, seen, 3)
end })

table.insert(tests, { name = "Flair on a phone: the title and info line fit their rect (stacked on a portrait phone), the preview glass stacks caption, number and name without overlap", fn = function()
	local FL = require(Engine.FlairRoomLayout)
	for _, size in ipairs({ { 320, 520 }, { 336, 578 }, { 640, 298 }, { 1280, 658 }, { 1920, 1018 } }) do
		local W, H = size[1], size[2]
		local r = FL.rects(W, H)
		local tp = FL.titleParts(r.title.w, r.stacked)
		expectTrue(tp.titleSize >= 15 and tp.subSize >= 15, "title text 15 px or more at " .. W)
		expectTrue(textWidth(FL.TITLE_TEXT, tp.titleSize) <= r.title.w + 2, "the Flair title fits its rect at " .. W .. " (needs " .. textWidth(FL.TITLE_TEXT, tp.titleSize) .. " of " .. r.title.w .. ")")
		if tp.subWrapped then
			local lines = wrapLines(FL.SUB_TEXT, tp.subSize, r.title.w)
			expectTrue(lines * (tp.subSize + 2) <= tp.subH + 4 and tp.subY + tp.subH <= r.title.h, "the wrapped info line (" .. lines .. " lines) fits at " .. W)
		else
			expectTrue(textWidth(FL.SUB_TEXT, tp.subSize) <= r.title.w + 2, "the info line fits one line at " .. W)
		end
		expectEqual(r.stacked, W < 500, "only a portrait phone stacks the header")
		expectEqual(overlap(r.title, r.bundle), 0, "title and bundle plate apart at " .. W)
		expectTrue(r.bundle.h >= 44 or not r.narrow, "the bundle plate is 44 px on a phone")
		local mp = FL.mirrorParts(r.mirror.w, r.mirror.h)
		if mp.short then
			expectTrue(mp.score.y >= 24 and mp.name.y >= mp.score.y + mp.score.h and mp.name.y + mp.name.h <= r.mirror.h, "short glass: caption row, number, name stack inside " .. r.mirror.h .. " px at " .. W)
		end
	end
end })

table.insert(tests, { name = "Stats book on a phone: the three page tabs are 44 px plates (a row above the book, or a column beside it), 15 px words, clear of the title and the book", fn = function()
	local LL, Pages = require(Engine.LedgerLayout), require(Engine.LedgerPages)
	local slot = Pages.LAYOUT.bookCompact
	for _, size in ipairs({ { 320, 568 }, { 360, 578 }, { 390, 780 }, { 640, 298 }, { 568, 258 }, { 844, 330 } }) do
		local w, h = size[1], size[2]
		local T = LL.phoneTabs(w, h, slot, Pages.PAGES)
		local book = LL.bookRect(w, h, slot)
		expectEqual(#T.rects, #Pages.PAGES, "a tab for every page at " .. w .. "x" .. h)
		for i, r in ipairs(T.rects) do
			expectTrue(r.w >= 44 and r.h >= 44, "tab " .. i .. " is 44 px or more at " .. w .. "x" .. h .. " (" .. r.w .. "x" .. r.h .. ")")
			expectTrue(r.x >= 0 and r.x + r.w <= w and r.y >= LL.TAB_TOP_CLEAR - 0.5 and r.y + r.h <= h, "tab " .. i .. " on screen and under the title at " .. w .. "x" .. h)
			expectTrue(overlap(r, book) == 0, "tab " .. i .. " clear of the book at " .. w .. "x" .. h)
			if i > 1 then expectTrue(overlap(r, T.rects[i - 1]) == 0, "tabs apart at " .. w .. "x" .. h) end
		end
	end
	expectEqual(LL.phoneTabs(360, 578, slot, Pages.PAGES).mode, "strip", "portrait phones get a row above the book")
	expectEqual(LL.phoneTabs(640, 298, slot, Pages.PAGES).mode, "column", "a short landscape phone gets a column beside the book")
end })

table.insert(tests, { name = "Layout sweep: Settings board at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local found, seen = {}, 0
	local noop = function() end
	for _, size in ipairs(M.SIZES) do
		local FakeGui, env, st, stubs, failed = liveRig({ ClientSettings = { get = function() return false end, getRaw = function() return false end, set = noop, onChanged = noop }, OverlayManager = { registerOpener = noop, register = noop, closeAllExcept = noop, close = noop, open = noop },
			PopupDismiss = { attach = noop, openSettings = noop }, QuitConfirm = { install = noop, ask = noop }, ReplayConfirm = { install = noop }, MenuTitleHider = { bind = noop },
			PanelArt = { add = function() return nil end } }, size)
		st.studio = false -- the Studio-only account plate check reads Vector2 maths the fake does not have
		local gui = FakeGui.new("ScreenGui")
		gui.AbsoluteSize = { X = size[1], Y = size[2] }
		local deps = baseDeps(FakeGui, env, gui, size, {})
		deps.settingsButton = FakeGui.new("TextButton"); deps.root = FakeGui.new("Frame"); deps.menuFrame = FakeGui.new("Frame")
		local Settings = FakeGui.load("src/Client/Settings.lua", env)
		local ok, err = pcall(Settings, deps)
		if not ok then error("Settings on the fake Roblox: " .. tostring(err), 0) end
		local backdrop = gui:FindFirstChild("SettingsBackdrop")
		backdrop.Visible = true
		backdrop.Size = env.UDim2.fromOffset(size[1], size[2])
		FakeGui.layout(gui, size[1], size[2])
		local res = M.audit(backdrop, size[1], size[2])
		seen = seen + res.seen
		if M.DEBUG then for n, e in pairs(failed) do print("could not load", n, e:sub(1, 120)) end print("settings", size[1], size[2], "labels", res.seen, "buttons", res.buttons, "findings", #res) end
		for _, f in ipairs(res) do found[#found + 1] = size[1] .. "x" .. size[2] .. " " .. f end
	end
	report("Settings", found, seen, 3)
end })

table.insert(tests, { name = "Layout sweep: Tome tab strip (Back, group tabs, page tabs) at 360x640, 640x360, 1280x720 and 1920x1080", fn = function()
	if not (io and io.open) then return end
	local noop = function() end
	local PL = require(Engine.PanelLayout)
	local found, seen = {}, 0
	for _, size in ipairs(M.SIZES) do
		for _, page in ipairs({ "collection", "legend", "badges" }) do
			local FakeGui, env, st, stubs = liveRig({ OverlayManager = { register = noop, registerOpener = noop, closeAllExcept = noop, close = noop, open = noop },
				ClientSettings = { get = function() return false end }, SetSkin = { register = noop }, ArtIcon = { apply = noop }, CornerDock = { register = noop },
				PopupDismiss = { attach = noop } }, size)
			local PanelTabs = FakeGui.load("src/Client/PanelTabs.lua", env)
			local gui = FakeGui.new("ScreenGui")
			gui.AbsoluteSize = { X = size[1], Y = size[2] }
			local backdrop = FakeGui.new("Frame")
			backdrop.Size = env.UDim2.fromOffset(size[1], size[2])
			backdrop.Parent = gui
			PanelTabs.attach(backdrop, page, noop, FakeGui.new("Frame"))
			FakeGui.layout(gui, size[1], size[2])
			local strip = backdrop:FindFirstChild("PanelTabs")
			expectTrue(strip ~= nil, "the strip is built for " .. page)
			-- the strip is 90 percent of the window (at most 1100) and its two rows scroll sideways on a phone: only the first screenful is audited
			local res = M.audit(backdrop, size[1], size[2], {})
			seen = seen + res.seen
			local back = strip:FindFirstChild("Back")
			expectTrue(back ~= nil and back.AbsoluteSize.Y >= PL.BACK_H and back.AbsoluteSize.X >= 44, "Back is 44 px or more at " .. size[1])
			-- each painted group tab stays 34 px (the scene fit at 1280x720 is unchanged) and wears an invisible 44 px hit button that holds it
			expectEqual(PL.STRIP_BOTTOM, 81, "the strip still ends at y 81")
			local groups = strip:FindFirstChild("Groups")
			local nGroups = 0
			for _, g in ipairs(groups:GetChildren()) do
				if g.Name:sub(1, 6) == "Group_" then
					nGroups = nGroups + 1
					local hit = g:FindFirstChild("Hit")
					expectTrue(hit ~= nil, "group tab " .. g.Name .. " has a hit button")
					local gr, hr = M.realRect(g), M.realRect(hit)
					expectTrue(math.abs(gr.h - PL.GROUP_H) < 0.5, "the painted group tab stays " .. PL.GROUP_H .. " px at " .. size[1])
					expectTrue(hr.h >= 44 - 0.5 and hr.w >= gr.w - 0.5 and hr.y <= gr.y + 0.5 and hr.y + hr.h >= gr.y + gr.h - 0.5, "the hit button is 44 px and covers the painted tab at " .. size[1])
					expectTrue(hr.y + 3 >= -0.5 and (hit.Text or "") == "" and hit.BackgroundTransparency >= 0.99, "the hit button starts on screen (the row pads 3 px, FakeGui runs no UIPadding) and draws nothing")
				end
			end
			expectEqual(nGroups, 3, "three group tabs at " .. size[1])
			for _, f in ipairs(res) do found[#found + 1] = "tabs " .. size[1] .. "x" .. size[2] .. " " .. page .. " " .. f end
		end
	end
	report("Tome tabs", found, seen, 3)
end })

-- ===== pure tests: long names, Tutorial ribbon, Gear menu =====
table.insert(tests, { name = "Layout sweep: the longest Patron, Recipe, Card Set and Boss names fit their plates", fn = function()
	local TextFit, RoomGrid, NameFit = require(Engine.TextFit), require(Engine.RoomGrid), require(Engine.PatronNameFit)
	local Patrons, Recipes, Bosses, Sets = require(Engine.Patrons), require(Engine.Recipes), require(Engine.BossRounds), require(Engine.CosmeticSets)
	local function names(list) local out = {} for _, d in ipairs(list) do if d.name then out[#out + 1] = d.name end end return out end
	local function longest(list) local best = "" for _, n in ipairs(list) do if #n > #best then best = n end end return best end
	local patrons, recipes, bosses, sets = names(Patrons.Definitions), names(Recipes.HouseRecipes), names(Bosses.Definitions), names(Sets.Definitions)
	for _, secret in ipairs(names(Recipes.SecretRecipes)) do recipes[#recipes + 1] = secret end
	expectTrue(#patrons > 20 and #recipes > 10 and #bosses > 10 and #sets > 5, "the name lists were read")
	-- Patron plaque strips (96 px card and up): every name fits on one line at the minimum size, or wraps to two lines at the wrap size.
	for _, w in ipairs({ 96, 120, 160 }) do
		for _, n in ipairs(patrons) do
			local r = NameFit.rect(w)
			local oneLine = NameFit.textWidth(n, NameFit.MIN_SIZE) <= r.w
			local twoLines = NameFit.textWidth(n, NameFit.WRAP_SIZE) <= 2 * r.w
			expectTrue(oneLine or twoLines, "Patron name \"" .. n .. "\" fits a " .. w .. " px plaque")
		end
	end
	-- Card Set plates in the Card Sets room: the name and its count on one line at the plate size, inside the plate width.
	for _, n in ipairs(sets) do
		local plateW = RoomGrid.PLATE_MIN_W
		local text = RoomGrid.plateText(n, 12, 12)
		local size = RoomGrid.plateTextSize(plateW)
		expectTrue(size >= 15, "set plate text is 15 px or more")
		expectTrue(#text * size * 0.6 <= 2 * plateW or TextFit.lines(text, size, plateW - 2 * TextFit.SIDE) <= 2, "Card Set plate \"" .. text .. "\" fits its plate in two lines")
	end
	-- Recipe and Boss names on a 15 px card header 220 px wide: two lines at most.
	for _, n in ipairs({ longest(recipes), longest(bosses), longest(patrons) }) do
		expectTrue(TextFit.lines(n, 15, 220) <= 2, "\"" .. n .. "\" wraps to two lines at 15 px in 220 px")
	end
end })

table.insert(tests, { name = "Layout sweep: Tutorial ribbon and Skip button are 15 px or more, 44 px touch targets, on screen at every size", fn = function()
	local Steps, Start = require(Engine.TutorialSteps), require(Engine.TutorialStart)
	expectTrue(Steps.TEXT_SIZE >= 15, "ribbon text is 15 px or more")
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2]
		local sk = Start.skipLayout(w, h)
		expectTrue(sk.height >= 44 and sk.minTouch >= 44, "Skip is 44 px tall at " .. w .. "x" .. h)
		expectTrue(sk.width + sk.right <= w and sk.top + sk.height <= h, "Skip stays on screen at " .. w .. "x" .. h)
		local rs = Steps.ribbonSize("Tap the glowing card to play your hand and score some chips.", w)
		expectTrue(rs.w <= w and rs.h <= h, "the caption ribbon fits the screen at " .. w .. "x" .. h)
		expectTrue(rs.h >= Steps.TEXT_SIZE + 4, "the caption ribbon is tall enough for its text at " .. w .. "x" .. h)
		local put = Steps.placeCaption({ w = w, h = h }, { x = w * 0.4, y = h * 0.5, w = w * 0.2, h = h * 0.15 }, { w = rs.w, h = rs.h }, {})
		expectTrue(put.x >= 0 and put.y >= 0 and put.x + rs.w <= w and put.y + rs.h <= h, "the caption is placed on screen at " .. w .. "x" .. h)
	end
end })

table.insert(tests, { name = "Tutorial caption on a phone: every step line is placed on screen, off the lit target and off Skip and Play Hand at 360x640 and 640x360", fn = function()
	local Steps, Start = require(Engine.TutorialSteps), require(Engine.TutorialStart)
	for _, size in ipairs({ { 360, 640 }, { 640, 360 }, { 320, 568 } }) do
		local w, h = size[1], size[2]
		local sk = Start.skipLayout(w, h)
		local skip = { x = w - sk.right - sk.width, y = sk.top, w = sk.width, h = sk.height }
		local play = { x = w * 0.68, y = h * 0.8, w = w * 0.28, h = 48 }
		local targets = {
			{ name = "hand", r = { x = w * 0.1, y = h * 0.62, w = w * 0.8, h = h * 0.26 } },
			{ name = "centre", r = { x = w * 0.35, y = h * 0.4, w = w * 0.3, h = h * 0.15 } },
			{ name = "corner chip", r = { x = 8, y = 100, w = 140, h = 50 } },
			{ name = "shop row", r = { x = w * 0.05, y = h * 0.3, w = w * 0.9, h = h * 0.3 } },
			{ name = "play", r = play },
		}
		for _, step in ipairs(Steps.Steps) do
			local text = Steps.captionFor(step)
			local rs = Steps.ribbonSize(text, w)
			expectTrue(rs.w <= w - 16 and rs.h <= h * 0.45, "the ribbon for " .. tostring(step.id) .. " is " .. rs.w .. "x" .. rs.h .. " at " .. w .. "x" .. h)
			for _, t in ipairs(targets) do
				local put = Steps.placeCaption({ w = w, h = h }, t.r, { w = rs.w, h = rs.h }, { skip, play })
				local rect = { x = put.x, y = put.y, w = rs.w, h = rs.h }
				local where = " (" .. tostring(step.id) .. ", target " .. t.name .. " at " .. w .. "x" .. h .. ")"
				expectTrue(rect.x >= 0 and rect.y >= 0 and rect.x + rect.w <= w and rect.y + rect.h <= h, "the caption is on screen" .. where)
				expectEqual(overlap(rect, skip), 0, "the caption leaves Skip uncovered" .. where)
				if t.name ~= "play" then expectEqual(overlap(rect, t.r), 0, "the caption never covers the lit target" .. where) end
			end
		end
	end
end })

table.insert(tests, { name = "Layout sweep: Gear menu button and rows are 44 px, on screen and not overlapping at every size", fn = function()
	local Gear = require(Engine.GearMenu)
	for _, size in ipairs(M.SIZES) do
		local w, h = size[1], size[2]
		local g, m = Gear.gearRect(w, h), Gear.menuRect(w, h)
		expectTrue(g.w >= 44 and g.h >= 44, "the gear is 44 px at " .. w .. "x" .. h)
		expectTrue(g.x >= 0 and g.y >= 0 and g.x + g.w <= w and g.y + g.h <= h, "the gear is on screen at " .. w .. "x" .. h)
		expectTrue(m.x >= 0 and m.y >= 0 and m.x + m.w <= w and m.y + m.h <= h, "the menu is on screen at " .. w .. "x" .. h)
		local rows = Gear.rowRects(m)
		local prev
		for _, r in ipairs(rows) do
			expectTrue(r.h >= 44, "row " .. tostring(r.id) .. " is 44 px at " .. w .. "x" .. h)
			expectTrue(r.x >= 0 and r.x + r.w <= m.w, "row " .. tostring(r.id) .. " stays inside the menu width at " .. w .. "x" .. h)
			if prev then expectTrue(r.y >= prev.y + prev.h, "rows do not overlap at " .. w .. "x" .. h) end
			prev = r
		end
	end
end })

table.insert(tests, { name = "Layout sweep: the Restart Run confirm popup is 92 percent of the window capped at 440 px, and both buttons share its width", fn = function()
	if not (io and io.open) then return end
	local FakeGui, env = liveRig({ ClientSettings = { get = function() return false end } }, { 360, 640 })
	local gui = FakeGui.new("ScreenGui")
	gui.AbsoluteSize = { X = 360, Y = 640 }
	local RestartRun = FakeGui.load("src/Client/RestartRun.lua", env)
	local deps = baseDeps(FakeGui, env, gui, { 360, 640 }, {})
	deps.root, deps.parent = FakeGui.new("Frame"), FakeGui.new("Frame")
	RestartRun(deps)
	local backdrop = gui:FindFirstChild("RestartConfirmBackdrop")
	expectTrue(backdrop ~= nil, "the confirm backdrop exists")
	local panel = backdrop:GetChildren()[1]
	expectEqual(panel.Size.X.Offset, 0, "the popup width is not a fixed pixel size")
	expectTrue(math.abs(panel.Size.X.Scale - 0.92) < 0.001, "the popup is 92 percent of the window wide")
	local cap = panel:FindFirstChildOfClass("UISizeConstraint")
	expectTrue(cap ~= nil and cap.MaxSize.X == 440, "the popup is capped at 440 px")
	local fit = 0
	for _, c in ipairs(panel:GetChildren()) do
		if c:IsA("TextButton") then
			fit = fit + 1
			expectEqual(c.Size.X.Offset, -30, "the " .. c.Text .. " button is half the popup minus 30, so two fit at 360 wide")
		end
	end
	expectEqual(fit, 2, "Cancel and Hold to Restart")
end })

tests.audit = M.audit
tests.SIZES = M.SIZES
tests.realRect = M.realRect -- the Tome fallback tests (Tests/TomeRoomFallback.lua) read the same rects
tests.tomeHeaderStub = M.tomeHeaderStub
table.insert(tests, { name = "Run Over on a phone: below 480 px wide the More buttons are two per row, 44 px tall, every label fits its plate, nothing overlaps or leaves the panel", fn = function()
	local L = require(Engine.RunOverLayout)
	local labels = { "Share", "Challenge", "Invite", "Save Badge", "Win Card" }
	local function hit(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
	for _, size in ipairs({ { 360, 640 }, { 390, 844 }, { 420, 900 }, { 479, 800 }, { 480, 800 }, { 844, 390 } }) do
		for _, pills in ipairs({ true, false }) do
			local r = L.computeTouch(size[1], size[2], { factsH = 260, patrons = 4, primary = 2, more = #labels, bigPrimary = true, pills = pills, cardSeats = true })
			local tag = size[1] .. "x" .. size[2] .. (pills and " pills" or " plain")
			if size[1] < 480 then
				expectEqual(r.morePerRow, 2, tag .. ": two More buttons per row")
				expectEqual(r.more[#r.more].y - r.more[1].y > 0, true, tag .. ": the More block runs to a second row")
			end
			for i, c in ipairs(r.more) do
				expectTrue(c.h * r.scale >= 43.9, tag .. " More " .. i .. " is 44 px on screen")
				expectTrue(c.x >= 0 and c.x + c.w <= r.panel.w and c.y + c.h <= r.panel.h, tag .. " More " .. i .. " inside the panel")
				if size[1] < 480 then -- from 480 up three per row stays two rows and the live TextService width is below the safe estimate
					expectTrue(c.w >= L.buttonWidth(labels[i]), tag .. " " .. labels[i] .. " fits its plate on one line (" .. math.floor(c.w) .. " px for " .. L.buttonWidth(labels[i]) .. ")")
				end
				for j = i + 1, #r.more do expectTrue(not hit(c, r.more[j]), tag .. " More " .. i .. " and " .. j .. " do not overlap") end
				for j, pc in ipairs(r.primary) do expectTrue(not hit(c, pc), tag .. " More " .. i .. " clear of primary " .. j) end
			end
		end
	end
end })

return tests