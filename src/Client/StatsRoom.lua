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

	local room = { on = false, page = 1, pageCount = 4, spread = true }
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
		local step = room.spread and 2 or 1
		local nextPage = math.max(1, math.min(room.pageCount or 4, room.page + dir * step))
		if room.spread and nextPage % 2 == 0 then nextPage = nextPage - 1 end
		if nextPage == room.page then return end
		room.page = nextPage
		room.layout() -- a phone pans the one picture to the new page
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
		-- the picture runs under the footer to the panel bottom (scene.showCover over the whole panel, area.h + Layout.BOTTOM included): one book, no flat band
		local B = placed
		local compact = B.pages[1].w < 250
		local c = Layout.content(stats, state.login, titleDef and titleDef.title or nil, patron and patron.name or nil, compact)
		local Pages = require(Engine:WaitForChild("LedgerPages"))

		-- the three plaques: wood plates over the picture's brass (or a strip of three where the book is cropped); the number big in cream with a soft shadow
		local C = Layout.COLORS
		local shadow = { TextColor3 = Color3.fromRGB(C.plaqueInk[1], C.plaqueInk[2], C.plaqueInk[3]),
			TextStrokeColor3 = Color3.fromRGB(C.plaqueShadow[1], C.plaqueShadow[2], C.plaqueShadow[3]), TextStrokeTransparency = 0.35 }
		for i, h in ipairs(c.headline) do
			local pl = B.plaques[i]
			if pl then
				plate(layer, pl, "wood")
				local big = pl.h >= 68
				local numH, capH = big and 34 or 24, big and 20 or 18
				local top = pl.y + math.floor((pl.h - numH - capH) / 2)
				local size = math.max(15, math.min(big and 30 or 22, math.floor((pl.w - 12) / (math.max(1, #h.value) * 0.62))))
				local numProps = { Text = h.value, TextSize = size, TextWrapped = false }
				local capProps = { Text = h.caption, Font = Enum.Font.GothamBold, TextWrapped = false }
				for k, v in pairs(shadow) do numProps[k] = v; capProps[k] = v end
				text(layer, { x = pl.x + 6, y = top, w = pl.w - 12, h = numH }, numProps)
				text(layer, { x = pl.x + 6, y = top + numH, w = pl.w - 12, h = capH }, capProps)
			end
		end

		-- the pages of the ledger: 1 The Ledger, 2 Recent Runs, 3 Hall of Fame, 4 Best Runs, 5 the cubbies (only where no room is left for them)
		local hall = Pages.hall(stats, titleDef and titleDef.title or nil)
		local hallRows = {}
		for _, l in ipairs(hall.life) do hallRows[#hallRows + 1] = { label = l.label, value = l.value } end
		hallRows[#hallRows + 1] = { label = "Most played", value = patron and patron.name or "None yet" }
		local bestLines = {}
		for _, e in ipairs(hall.bests) do
			bestLines[#bestLines + 1] = { text = string.format("%s  Night %d  %s", e.won and "Won" or "Lost", math.max(0, math.floor(tonumber(e.night) or 0)), Pages.fmt(e.score)), won = e.won == true }
		end
		local shelfRows = {}
		for _, sh in ipairs(c.shelves) do shelfRows[#shelfRows + 1] = { label = sh.title, value = (string.gsub(sh.value, "\n", ", ")) } end
		local defs = {
			{ kind = "rows", head = "The Ledger", list = c.rows },
			{ kind = "lines", head = "Recent Runs", list = c.runs, empty = require(Engine:WaitForChild("EmptyStates")).screenLine("ledgerRuns") },
			{ kind = "rows", head = "Hall of Fame", list = hallRows },
			{ kind = "lines", head = "Best Runs", list = bestLines, empty = "Finish a run and your best ones are kept here." },
			{ kind = "stack", head = "On the Shelves", list = shelfRows },
		}
		local RH = Layout.ROW_H
		for k, pg in ipairs(B.pages) do
			local def = defs[pg.id]
			local pt = Layout.pageText(pg)
			text(layer, pt.head, { Text = def.head, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
			local sc = Instance.new("ScrollingFrame") -- clipped to the page: the rows that do not fit scroll inside it
			sc.Name = "PageScroll_" .. pg.id
			sc.BackgroundTransparency = 1
			sc.BorderSizePixel = 0
			sc.ScrollBarThickness = 4
			sc.ScrollBarImageColor3 = INK
			sc.ScrollingDirection = Enum.ScrollingDirection.Y
			sc.ClipsDescendants = true
			sc.Position, sc.Size = UDim2.fromOffset(pt.scroll.x, pt.scroll.y), UDim2.fromOffset(pt.scroll.w, pt.scroll.h)
			sc.ZIndex = 44
			sc.Parent = layer
			local innerW = pt.scroll.w - 8 -- clear of the scroll bar
			local n = #def.list
			local canvasH = math.max(n, def.kind == "lines" and n == 0 and 3 or 0) * RH * (def.kind == "stack" and 2 or 1)
			sc.CanvasSize = UDim2.fromOffset(0, canvasH)
			local trunc = Enum.TextTruncate.AtEnd
			if def.kind == "rows" then
				for i, row in ipairs(def.list) do
					local cols = Layout.rowCols(innerW, row.label, row.value)
					text(sc, { x = 0, y = (i - 1) * RH, w = cols.labelW, h = RH }, { Text = row.label, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = trunc })
					text(sc, { x = cols.valueX, y = (i - 1) * RH, w = cols.valueW, h = RH }, { Text = row.value, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false, TextTruncate = trunc })
				end
			elseif def.kind == "stack" then
				for i, row in ipairs(def.list) do
					text(sc, { x = 0, y = (i - 1) * 2 * RH, w = innerW, h = RH }, { Text = row.label, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = trunc })
					text(sc, { x = 0, y = (i - 1) * 2 * RH + RH, w = innerW, h = RH }, { Text = row.value, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = trunc })
				end
			else
				if n == 0 then
					text(sc, { x = 0, y = 0, w = innerW, h = RH * 3 }, { Text = def.empty, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
				end
				for i, line in ipairs(def.list) do
					text(sc, { x = 0, y = (i - 1) * RH, w = innerW, h = RH }, { Text = line.text, TextColor3 = line.won and WIN_INK or LOSS_INK, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false, TextTruncate = trunc })
				end
			end
		end

		-- the ribbon: previous, "n of N", next; wood plates with 44 px taps (arrow keys turn too)
		local function ribbonButton(name, r, label, dir, enabled)
			plate(layer, r, "wood")
			local b = Instance.new("TextButton")
			b.Name = name
			b.Text = label
			b.Font = Enum.Font.GothamBold
			b.TextSize = 22
			b.TextColor3 = enabled and CREAM or Color3.fromRGB(150, 130, 100)
			b.AutoButtonColor = false
			b.BackgroundTransparency = 1
			b.BorderSizePixel = 0
			b.Position, b.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
			b.ZIndex = 46
			b.Parent = layer
			b.MouseButton1Click:Connect(function() if enabled then room.turn(dir) end end)
		end
		local step = B.mode == "spread" and 2 or 1
		ribbonButton("TurnPrev", B.nav.prev, "<", -1, B.page > 1)
		ribbonButton("TurnNext", B.nav.next, ">", 1, B.page + step <= B.pageCount)
		if B.nav.label then
			local shown = B.mode == "spread" and math.ceil(B.page / 2) or B.page
			local total = B.mode == "spread" and math.ceil(B.pageCount / 2) or B.pageCount
			text(layer, B.nav.label, { Text = string.format("%d of %d", shown, total), Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
		end

		-- the cubbies: a gold title and the value in cream, whole text (on the picture's niches, or on wood plates where the book is cropped)
		for i, sh in ipairs(c.shelves) do
			local r = B.shelves[i]
			if r and B.shelfPlates then plate(layer, r, "wood") end
			if r then
				local titleSize = r.w >= 110 and 17 or 15
				local titleH = titleSize + 4
				local titleText = (r.w < 110 and sh.short) or sh.title
				text(layer, { x = r.x + 6, y = r.y + 6, w = r.w - 12, h = titleH }, { Text = titleText, TextSize = titleSize, TextColor3 = GOLD, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Top })
				text(layer, { x = r.x + 6, y = r.y + 8 + titleH, w = r.w - 12, h = math.max(30, r.h - titleH - 12) }, { Text = sh.value, Font = Enum.Font.GothamMedium, TextColor3 = CREAM, TextYAlignment = Enum.TextYAlignment.Top })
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
		-- the page is ALWAYS the painted room, and the room is ONE book picture: cover fitted over the whole panel, the ledger written on its pages
		-- (both pages on a wide window, one page at a time on a phone, the picture panned to it). Only a page under 120 px wide keeps the emergency column.
		local clearL = math.max(0, require(Engine:WaitForChild("TomeFallback")).GO_CLEAR - rect.x)
		local B = scene.id and Layout.book(rect.w, rect.h, { clearL = clearL, page = room.page }) or nil
		local desk = B ~= nil and B.ok == true
		room.column = not desk
		room.on = true
		placed = nil
		FullScreen.setRect(ctx.panel, UDim2.new(0, rect.w, 0, rect.h), UDim2.new(0, rect.x, 0.5, 0))
		local p
		if desk then
			placed = B
			room.page, room.pageCount, room.spread = B.page, B.pageCount, B.mode == "spread"
			room.shelfPlates = B.shelfPlates
			scene.showCover({ x = 0, y = 0, w = rect.w, h = rect.h }, B.image)
			p = { image = { x = B.image.x, y = B.image.y - Layout.TOP, w = B.image.w, h = B.image.h } } -- the lights add TOP below
		else
			placed = { areaW = rect.w, areaH = rect.h - Layout.TOP - Layout.BOTTOM }
			scene.showBackdrop({ x = 0, y = 0, w = rect.w, h = rect.h })
		end
		-- header and footer are solid dark wood (the world no longer shows through them) and the backdrop is darker behind the room
		local fc = Layout.COLORS.frame
		ctx.panel.BackgroundColor3 = Color3.fromRGB(fc[1], fc[2], fc[3])
		ctx.panel.BackgroundTransparency = 0
		if ctx.backdrop then ctx.backdrop.BackgroundTransparency = 0.2 end
		layer.Visible = room.on
		lights.place(desk and { x = p.image.x, y = p.image.y + Layout.TOP, w = p.image.w, h = p.image.h } or nil)
		do local sh = ctx.panel.Parent and ctx.panel.Parent:FindFirstChild("Shadow"); if sh then sh.Visible = not room.on end -- the sibling drop shadow keeps the plain size and showed as a stray lighter rectangle behind the room
		end
		if ctx.onMode then ctx.onMode(room.on) end
		for _, g in ipairs(ctx.hide) do g.Visible = not room.on end
		if RunService:IsStudio() then
			local key = rect.w .. "x" .. rect.h .. (desk and "on" or "off") .. (desk and B.mode or "")
			if key ~= lastKey then
				lastKey = key
				local fit = require(Engine:WaitForChild("PanelLayout")).fitFullScreen(vp.Y, rect.h)
				print(string.format("[PanelFit] stats screen=%dx%d panel=%dx%d top=%d bottom=%d fits=%s", vp.X, vp.Y, rect.w, rect.h, fit.top, fit.bottom, tostring(fit.fits)))
				print(string.format("[StatsRoom] %s slots=%d (plaques %d, pages %d, shelves %d) panel %dx%d", desk and ("book " .. B.mode) or "column",
					desk and (#B.plaques + #B.pages + #B.shelves) or 0, desk and #B.plaques or 0, desk and #B.pages or 0, desk and #B.shelves or 0, rect.w, rect.h))
			end
		end
		return room.on
	end

	return room
end

return StatsRoom
