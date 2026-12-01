--[[
	Client/StatsRoom.lua
	The painted ledger desk (stats_room_a) behind the Stats panel (Client/StatsPanel.lua), used when the window is big enough; the old open
	leather ledger book (Client/LedgerBook.lua) stays for small windows and a missing Image id. Slots and the text for them come from the
	tested Engine/StatsSceneLayout.lua: three brass plaques hold the headline numbers (Runs won, Best Night, Best hand), the left page holds
	the lifetime ledger lines, the right page the newest runs (ink on paper, rows that do not fit are left out, never cut), and the six
	recessed shelf slots hold the login streak, the three best runs, the favourite Patron and the Quick Run best.

	StatsRoom.new(ctx) -> room
	  ctx = { panel, screenGui, hide = { gui, ... } (the book layer), getState = fn, plainRect = fn() -> { x, y, w, h }, roundCorner }
	room.layout() -> true when the painted room is on (sizes and draws the picture), false restores the plain panel rect
	room.paint()  rebuilds the texts from the latest state
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local FullScreen = require(script.Parent.PanelFullScreen)

local StatsRoom = {}

local INK = Color3.fromRGB(50, 35, 20) -- dark ink on the paper, every word (no pale labels)
local INK_DIM = INK
local WIN_INK = Color3.fromRGB(122, 26, 22)
local LOSS_INK = Color3.fromRGB(28, 52, 104)
local CREAM = Color3.fromRGB(250, 236, 204)
local GOLD = Color3.fromRGB(236, 196, 112)

function StatsRoom.new(ctx)
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local Layout = require(Engine:WaitForChild("StatsSceneLayout"))
	local Patrons = require(Engine:WaitForChild("Patrons"))
	local Achievements = require(Engine:WaitForChild("Achievements"))
	local PanelScene = require(script.Parent.PanelScene)
	local scene = PanelScene.new(ctx.panel, { artKey = Layout.ART_KEY, def = Layout.DEF, z = 41 })
	local layer = Instance.new("Frame")
	layer.Name = "RoomLayer"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.Active = false
	layer.Visible = false
	layer.ZIndex = 42
	layer.Parent = ctx.panel

	local room = { on = false, page = 1 }
	-- the lights live in their own layer: room.paint() clears RoomLayer's children on every repaint
	local lightLayer = Instance.new("Frame")
	lightLayer.Name = "LightLayer"
	lightLayer.BackgroundTransparency = 1
	lightLayer.Size = UDim2.fromScale(1, 1)
	lightLayer.Active = false
	lightLayer.ZIndex = 42
	lightLayer.Parent = ctx.panel
	local lights = require(script.Parent.RoomLights).attach(lightLayer, { room = "stats", zIndex = 42, visible = function() return layer.Visible and (not ctx.backdrop or ctx.backdrop.Visible) end })
	local placed = nil
	local lastKey = nil

	local function text(parent, rect, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextSize = 15
		l.TextColor3 = INK
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.TextWrapped = true
		l.ZIndex = 44
		l.Position, l.Size = UDim2.fromOffset(rect.x, rect.y), UDim2.fromOffset(rect.w, rect.h)
		for k, v in pairs(props or {}) do l[k] = v end
		l.Parent = parent
		return l
	end

	function room.turn(dir)
		local nextPage = math.max(1, math.min(2, room.page + dir))
		if nextPage == room.page then return end
		room.page = nextPage
		room.paint()
	end
	if ctx.backdrop then -- a fresh open starts on the first spread
		ctx.backdrop:GetPropertyChangedSignal("Visible"):Connect(function()
			if not ctx.backdrop.Visible and room.page ~= 1 then room.page = 1 end
		end)
	end
	do -- Left and Right arrow keys turn the page while the painted desk is open
		local UIS = game:GetService("UserInputService")
		UIS.InputBegan:Connect(function(input, processed)
			if processed or not room.on or not ctx.backdrop or not ctx.backdrop.Visible then return end
			if input.KeyCode == Enum.KeyCode.Right then room.turn(1) elseif input.KeyCode == Enum.KeyCode.Left then room.turn(-1) end
		end)
	end

	-- ===== the column: the ledger as one scrolling page over the room picture, for every window the painted desk does not fit =====
	-- (a phone, a short window, a tablet whose picture cannot keep the props under the pages); painted plates, clear of the Go tab, 15 px words
	local function plate(parent, rect, kind)
		local f = Instance.new("Frame")
		f.Name = "Plate_" .. kind
		f.Position, f.Size = UDim2.fromOffset(rect.x, rect.y), UDim2.fromOffset(rect.w, rect.h)
		f.BorderSizePixel = 0
		f.Active = false
		f.ZIndex = 43
		if kind == "parchment" then
			f.BackgroundColor3 = Color3.fromRGB(238, 222, 186) -- flat stand-in until the scroll picture loads
			f:SetAttribute("NeutralTint", Color3.fromRGB(255, 255, 255)) -- the scroll keeps its own paper colour (never the Card Set's hue, never darkened)
		else
			f.BackgroundColor3 = Color3.fromRGB(46, 32, 22)
		end
		f.BackgroundTransparency = 0.08
		f.Parent = parent
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = f
		pcall(function() require(script.Parent.TavernKit).painted(f, kind == "parchment" and "parchment" or "wood_plate") end)
		return f
	end
	room.column = false
	room.scrollY = 0
	function room.paintColumn(state, stats, titleDef, patron)
		local Pages = require(Engine:WaitForChild("LedgerPages"))
		local compact = placed.areaW < 480
		local c = Layout.content(stats, state.login, titleDef and titleDef.title or nil, patron and patron.name or nil, compact)
		local hall = Pages.hall(stats, titleDef and titleDef.title or nil)
		local hallRows = {}
		for _, l in ipairs(hall.life) do hallRows[#hallRows + 1] = { label = l.label, value = l.value } end
		hallRows[#hallRows + 1] = { label = "Most played", value = patron and patron.name or "None yet" }
		local bests = {}
		for _, e in ipairs(hall.bests) do
			bests[#bests + 1] = { text = string.format("%s  Night %d  %s", e.won and "Won" or "Lost", math.max(0, math.floor(tonumber(e.night) or 0)), Pages.fmt(e.score)), won = e.won == true }
		end
		local emptyRuns = require(Engine:WaitForChild("EmptyStates")).screenLine("ledgerRuns")
		local emptyBests = "Finish a run and your best ones are kept here."
		local counts = { ledger = #c.rows, runs = #c.runs > 0 and #c.runs or 3, hall = #hallRows, bests = #bests > 0 and #bests or 3 }
		local L = Layout.column(placed.areaW, placed.areaH + Layout.TOP + Layout.BOTTOM, counts) -- the whole panel height: the scroll runs from under the title strip to above the footer
		placed.column = L
		local scroll = Instance.new("ScrollingFrame")
		scroll.Name = "StatsColumn"
		scroll.BackgroundTransparency = 1
		scroll.BorderSizePixel = 0
		scroll.ScrollBarThickness = 6
		scroll.ScrollBarImageColor3 = GOLD
		scroll.ScrollingDirection = Enum.ScrollingDirection.Y
		scroll.Position, scroll.Size = UDim2.fromOffset(L.scroll.x, L.scroll.y), UDim2.fromOffset(L.scroll.w, L.scroll.h)
		scroll.CanvasSize = UDim2.fromOffset(0, L.canvasH)
		scroll.ZIndex = 43
		scroll.Parent = layer
		scroll.CanvasPosition = Vector2.new(0, math.min(room.scrollY, math.max(0, L.canvasH - L.scroll.h)))
		scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function() room.scrollY = scroll.CanvasPosition.Y end)
		local C = Layout.COLORS
		local plaqueInk = Color3.fromRGB(C.plaqueInk[1], C.plaqueInk[2], C.plaqueInk[3])
		for i, h in ipairs(c.headline) do
			local r = L.plaques[i]
			plate(scroll, r, "wood")
			text(scroll, { x = r.x + 6, y = r.y + 8, w = r.w - 12, h = 40 }, { Text = h.value, TextSize = 28, TextColor3 = plaqueInk, TextWrapped = false })
			text(scroll, { x = r.x + 6, y = r.y + 50, w = r.w - 12, h = 24 }, { Text = h.caption, TextColor3 = GOLD, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
		end
		local function head(sec, name)
			local r = Layout.columnHead(sec)
			text(scroll, r, { Text = name, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
		end
		local function rows(name, title, list)
			local sec = L.sections[name]
			plate(scroll, sec, "parchment")
			head(sec, title)
			for i, row in ipairs(list) do
				local r = Layout.columnRow(sec, i)
				local cols = Layout.rowCols(r.w, row.label, row.value)
				text(scroll, { x = r.x, y = r.y, w = cols.labelW, h = r.h }, { Text = row.label, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
				text(scroll, { x = r.x + cols.valueX, y = r.y, w = cols.valueW, h = r.h }, { Text = row.value, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
			end
		end
		local function lines(name, title, list, empty)
			local sec = L.sections[name]
			plate(scroll, sec, "parchment")
			head(sec, title)
			if #list == 0 then
				local r = Layout.columnRow(sec, 1)
				text(scroll, { x = r.x, y = r.y, w = r.w, h = r.h * 3 }, { Text = empty, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
			end
			for i, line in ipairs(list) do
				local r = Layout.columnRow(sec, i)
				text(scroll, r, { Text = line.text, TextColor3 = line.won and WIN_INK or LOSS_INK, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
			end
		end
		rows("ledger", "The Ledger", c.rows)
		lines("runs", "Recent Runs", c.runs, emptyRuns)
		rows("hall", "Hall of Fame", hallRows)
		lines("bests", "Best Runs", bests, emptyBests)
		for i, sh in ipairs(c.shelves) do
			local r = L.shelves[i]
			plate(scroll, r, "wood")
			text(scroll, { x = r.x + 8, y = r.y + 6, w = r.w - 16, h = 22 }, { Text = sh.title, TextSize = 17, TextColor3 = GOLD, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Top })
			text(scroll, { x = r.x + 8, y = r.y + 30, w = r.w - 16, h = r.h - 36 }, { Text = sh.value, Font = Enum.Font.GothamMedium, TextColor3 = CREAM, TextYAlignment = Enum.TextYAlignment.Top })
		end
	end

	function room.paint()
		for _, ch in ipairs(layer:GetChildren()) do ch:Destroy() end
		if not room.on or not placed then return end
		local state = ctx.getState()
		local stats = state and state.runStats
		if not stats then return end
		local titleDef = state.equippedTitleId and Achievements.getById(state.equippedTitleId)
		local fav = stats.favoritePatron
		local patron = fav and Patrons.getById(fav.id)
		if room.column then return room.paintColumn(state, stats, titleDef, patron) end
		local c = Layout.content(stats, state.login, titleDef and titleDef.title or nil, patron and patron.name or nil, placed.pages[1].w < Layout.COMPACT_PAGE_W)

		-- brass plaques: the number big, its caption under it, cream with a soft dark shadow (dark ink on the brass was brown on brown)
		local C = Layout.COLORS
		local shadow = { TextColor3 = Color3.fromRGB(C.plaqueInk[1], C.plaqueInk[2], C.plaqueInk[3]),
			TextStrokeColor3 = Color3.fromRGB(C.plaqueShadow[1], C.plaqueShadow[2], C.plaqueShadow[3]), TextStrokeTransparency = 0.35 }
		for i, h in ipairs(c.headline) do
			local pl = placed.plaques[i]
			if pl then
				local numH = math.max(28, math.floor(pl.h * 0.5))
				local numProps = { Text = h.value, TextSize = math.clamp(math.floor(numH * 0.9), 22, 44), TextWrapped = false }
				local capProps = { Text = h.caption, Font = Enum.Font.GothamBold, TextWrapped = false }
				for k, v in pairs(shadow) do numProps[k] = v; capProps[k] = v end
				text(layer, { x = pl.x + 8, y = pl.y + math.floor(pl.h * 0.14), w = pl.w - 16, h = numH }, numProps)
				text(layer, { x = pl.x + 8, y = pl.y + math.floor(pl.h * 0.14) + numH, w = pl.w - 16, h = 20 }, capProps)
			end
		end

		-- Two spreads, turned by clicking a page (or the arrow keys): 1 = The Ledger | Recent Runs, 2 = Hall of Fame | Best Runs.
		-- A page is a real button, so a click on the paper turns it and never falls through to the dim area (which closes the panel).
		local lp, rp = placed.pages[1], placed.pages[2]
		local function runText(e)
			return string.format("%s  Night %d  %s", e.won and "Won" or "Lost", math.max(0, math.floor(tonumber(e.night) or 0)), require(Engine:WaitForChild("LedgerPages")).fmt(e.score))
		end
		local function pageRows(page, heading, rows)
			local inset = Layout.inset(page.w)
			local innerW = page.w - 2 * inset
			local fit = Layout.rowsFit(page.h - 52, Layout.ROW_H)
			text(layer, { x = page.x + inset, y = page.y + 4, w = innerW, h = 24 }, { Text = heading, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
			for i = 1, math.min(fit, #rows) do
				local y = page.y + 30 + (i - 1) * Layout.ROW_H
				local cols = Layout.rowCols(innerW) -- label and value never share area
				text(layer, { x = page.x + inset, y = y, w = cols.labelW, h = Layout.ROW_H }, { Text = rows[i].label, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
				text(layer, { x = page.x + inset + cols.valueX, y = y, w = cols.valueW, h = Layout.ROW_H }, { Text = rows[i].value, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
			end
		end
		local function pageLines(page, heading, lines, emptyText)
			local inset = Layout.inset(page.w)
			local innerW = page.w - 2 * inset
			local fit = Layout.rowsFit(page.h - 52, Layout.ROW_H)
			text(layer, { x = page.x + inset, y = page.y + 4, w = innerW, h = 24 }, { Text = heading, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
			if #lines == 0 then
				text(layer, { x = page.x + inset, y = page.y + 34, w = innerW, h = 48 }, { Text = emptyText, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left })
			end
			for i = 1, math.min(fit, #lines) do
				text(layer, { x = page.x + inset, y = page.y + 30 + (i - 1) * Layout.ROW_H, w = innerW, h = Layout.ROW_H },
					{ Text = lines[i].text, TextColor3 = lines[i].won and WIN_INK or LOSS_INK, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
			end
		end
		local function turnButton(page, name, dir)
			local hit = Instance.new("TextButton")
			hit.Name = name
			hit.Text = ""
			hit.AutoButtonColor = false
			hit.BackgroundTransparency = 1
			hit.BorderSizePixel = 0
			hit.Position, hit.Size = UDim2.fromOffset(page.x, page.y), UDim2.fromOffset(page.w, page.h)
			hit.ZIndex = 43
			hit.Parent = layer
			hit.MouseButton1Click:Connect(function() room.turn(dir) end)
			return hit
		end
		local PAGES = 2
		if room.page == 1 then
			if lp then pageRows(lp, "The Ledger", c.rows) end
			if rp then pageLines(rp, "Recent Runs", c.runs, require(Engine:WaitForChild("EmptyStates")).screenLine("ledgerRuns")) end
		else
			local hall = require(Engine:WaitForChild("LedgerPages")).hall(stats, titleDef and titleDef.title or nil)
			local rows = {}
			for _, l in ipairs(hall.life) do rows[#rows + 1] = { label = l.label, value = l.value } end
			rows[#rows + 1] = { label = "Most played", value = patron and patron.name or "None yet" }
			if lp then pageRows(lp, "Hall of Fame", rows) end
			local best = {}
			for _, e in ipairs(hall.bests) do best[#best + 1] = { text = runText(e), won = e.won == true } end
			if rp then pageLines(rp, "Best Runs", best, "Finish a run and your best ones are kept here.") end
		end
		-- page turners over each page; a faint hint at the foot of the page says which way
		if rp and room.page < PAGES then turnButton(rp, "TurnNext", 1) end
		if lp and room.page > 1 then turnButton(lp, "TurnPrev", -1) end
		if not (lp and room.page > 1) and lp then turnButton(lp, "PageSink", 0) end
		if not (rp and room.page < PAGES) and rp then turnButton(rp, "PageSink2", 0) end
		local function hint(page, txt, align)
			text(layer, { x = page.x + 8, y = page.y + page.h - 22, w = page.w - 16, h = 18 }, { Text = txt, Font = Enum.Font.GothamMedium, TextSize = 15, TextColor3 = INK_DIM, TextXAlignment = align, TextWrapped = false })
		end
		if rp and room.page < PAGES then hint(rp, "Turn page  >", Enum.TextXAlignment.Right) end
		if lp and room.page > 1 then hint(lp, "<  Turn back", Enum.TextXAlignment.Left) end

		-- shelves: a gold title and the value in cream, wrapping on up to two lines each (whole text, no dots)
		for i, sh in ipairs(c.shelves) do
			local r = placed.shelves[i]
			if r and room.shelfPlates then plate(layer, r, "wood") end -- the crop removed the painted niches: a wood plate holds the words instead
			if r then
				local titleSize = r.w >= 110 and 17 or 15 -- slightly larger titles where the niche is wide enough, 15 in the narrowest
				local titleH = titleSize + 4 -- titles are one short line; the value takes up to three
				local titleText = (r.w < 110 and sh.short) or sh.title -- a narrow niche takes the one-word title (it must fit at 15 px)
				text(layer, { x = r.x + 6, y = r.y + 6, w = r.w - 12, h = titleH }, { Text = titleText, TextSize = titleSize, TextColor3 = GOLD, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Top })
				text(layer, { x = r.x + 6, y = r.y + 8 + titleH, w = r.w - 12, h = math.max(52, r.h - titleH - 12) }, { Text = sh.value, Font = Enum.Font.GothamMedium, TextColor3 = CREAM, TextYAlignment = Enum.TextYAlignment.Top })
			end
		end
	end

	function room.layout()
		local vp = FullScreen.screenSize(ctx.panel, workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)) -- the backdrop, which scale:WxH shrinks
		local rect = Layout.panel(vp.X, vp.Y)
		do -- a full screen panel: the real screen below the tab strip
			local fw, fh = FullScreen.fit(ctx.panel, rect.w, rect.h, vp.X, vp.Y)
			if fw ~= rect.w or fh ~= rect.h then rect = { x = 0, y = rect.y, w = fw, h = fh } end
		end
		local area = { x = 0, y = Layout.TOP, w = rect.w, h = rect.h - Layout.TOP - Layout.BOTTOM }
		local p = scene.id and Layout.place(area.w, area.h + Layout.BOTTOM) or nil -- the painting fills the footer strip too
		local desk = p ~= nil and p.ok
		-- a window wider than the desk: ONE picture cover fitted over the whole panel (no smaller copy on a dimmed bigger one); the slots go through it
		local cover = nil
		if desk then
			local ah = area.h + Layout.BOTTOM
			local gap = p.image.x > 0.5 or p.image.x + p.image.w < area.w - 0.5 or p.image.y > 0.5 or p.image.y + p.image.h < ah - 0.5
			if gap then
				local c = Layout.cover(rect.w, rect.h)
				if c.ok then cover = c else desk = false end
			end
		end
		-- the page is ALWAYS the painted room: the desk where the picture keeps its props under the pages, else the same picture cover fitted
		-- behind a scrolling column of painted plates (Layout.column), so a phone or a tablet never gets a flat page
		room.column = not desk
		room.on = true
		placed = nil
		if cover then
			placed = cover
			room.shelfPlates = cover.shelfPlates
			FullScreen.setRect(ctx.panel, UDim2.new(0, rect.w, 0, rect.h), UDim2.new(0, rect.x, 0.5, 0))
			scene.showCover({ x = 0, y = 0, w = rect.w, h = rect.h }, cover.image)
			p = { image = cover.image, plaques = cover.plaques, pages = cover.pages, shelves = cover.shelves }
			p.image = { x = cover.image.x, y = cover.image.y - Layout.TOP, w = cover.image.w, h = cover.image.h } -- the lights add TOP below
		elseif desk then
			room.shelfPlates = false
			placed = p
			for _, group in ipairs({ p.plaques, p.pages, p.shelves }) do
				for _, r in ipairs(group) do r.y = r.y + Layout.TOP end
			end
			FullScreen.setRect(ctx.panel, UDim2.new(0, rect.w, 0, rect.h), UDim2.new(0, rect.x, 0.5, 0))
			scene.show({ x = area.x, y = area.y, w = area.w, h = area.h + Layout.BOTTOM }, p, area.y) -- the painting runs up to the panel top and runs under the footer to the panel bottom
		else
			placed = { areaW = area.w, areaH = area.h }
			FullScreen.setRect(ctx.panel, UDim2.new(0, rect.w, 0, rect.h), UDim2.new(0, rect.x, 0.5, 0))
			scene.showBackdrop({ x = 0, y = 0, w = rect.w, h = rect.h })
		end
		-- header and footer are solid dark wood (the world no longer shows through them) and the backdrop is darker behind the room
		local fc = Layout.COLORS.frame
		ctx.panel.BackgroundColor3 = Color3.fromRGB(fc[1], fc[2], fc[3])
		ctx.panel.BackgroundTransparency = 0
		if ctx.backdrop then ctx.backdrop.BackgroundTransparency = 0.2 end
		layer.Visible = room.on
		desk = desk or cover ~= nil
		lights.place(desk and { x = p.image.x, y = p.image.y + Layout.TOP, w = p.image.w, h = p.image.h } or nil)
		do local sh = ctx.panel.Parent and ctx.panel.Parent:FindFirstChild("Shadow"); if sh then sh.Visible = not room.on end -- the sibling drop shadow keeps the plain size and showed as a stray lighter rectangle behind the room
		end
		if ctx.onMode then ctx.onMode(room.on) end
		for _, g in ipairs(ctx.hide) do g.Visible = not room.on end
		if RunService:IsStudio() then
			local key = rect.w .. "x" .. rect.h .. (desk and "on" or "off")
			if key ~= lastKey then
				lastKey = key
				local fit = require(Engine:WaitForChild("PanelLayout")).fitFullScreen(vp.Y, rect.h)
				print(string.format("[PanelFit] stats screen=%dx%d panel=%dx%d top=%d bottom=%d fits=%s", vp.X, vp.Y, rect.w, rect.h, fit.top, fit.bottom, tostring(fit.fits)))
				print(string.format("[StatsRoom] %s slots=%d (plaques %d, pages %d, shelves %d) panel %dx%d", desk and "painted" or "column",
					desk and (#p.plaques + #p.pages + #p.shelves) or 0, desk and #p.plaques or 0, desk and #p.pages or 0, desk and #p.shelves or 0, rect.w, rect.h))
			end
		end
		return room.on
	end

	return room
end

return StatsRoom
