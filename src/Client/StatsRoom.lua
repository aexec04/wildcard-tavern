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

local INK = Color3.fromRGB(58, 36, 18)
local INK_DIM = Color3.fromRGB(104, 76, 46)
local WIN_INK = Color3.fromRGB(150, 40, 34)
local LOSS_INK = Color3.fromRGB(58, 82, 132)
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

	function room.paint()
		for _, ch in ipairs(layer:GetChildren()) do ch:Destroy() end
		if not room.on or not placed then return end
		local state = ctx.getState()
		local stats = state and state.runStats
		if not stats then return end
		local titleDef = state.equippedTitleId and Achievements.getById(state.equippedTitleId)
		local fav = stats.favoritePatron
		local patron = fav and Patrons.getById(fav.id)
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
				text(layer, { x = page.x + inset, y = y, w = math.floor(innerW * 0.62), h = Layout.ROW_H }, { Text = rows[i].label, Font = Enum.Font.GothamMedium, TextColor3 = INK_DIM, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = false })
				text(layer, { x = page.x + inset + math.floor(innerW * 0.5), y = y, w = innerW - math.floor(innerW * 0.5), h = Layout.ROW_H }, { Text = rows[i].value, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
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
			if r then
				local titleSize = r.w >= 110 and 17 or 14 -- slightly larger titles where the niche is wide enough, 14 in the narrowest
				local titleH = titleSize + 4 -- titles are one short line; the value takes up to three
				text(layer, { x = r.x + 6, y = r.y + 6, w = r.w - 12, h = titleH }, { Text = sh.title, TextSize = titleSize, TextColor3 = GOLD, TextWrapped = false, TextYAlignment = Enum.TextYAlignment.Top })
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
		room.on = p ~= nil and p.ok
		placed = nil
		if room.on then
			placed = p
			for _, group in ipairs({ p.plaques, p.pages, p.shelves }) do
				for _, r in ipairs(group) do r.y = r.y + Layout.TOP end
			end
			FullScreen.setRect(ctx.panel, UDim2.new(0, rect.w, 0, rect.h), UDim2.new(0, rect.x, 0.5, 0))
			scene.show({ x = area.x, y = area.y, w = area.w, h = area.h + Layout.BOTTOM }, p, area.y) -- the painting runs up to the panel top and runs under the footer to the panel bottom
			-- header and footer are solid dark wood (the world no longer shows through them) and the backdrop is darker behind the room
			local fc = Layout.COLORS.frame
			ctx.panel.BackgroundColor3 = Color3.fromRGB(fc[1], fc[2], fc[3])
			ctx.panel.BackgroundTransparency = 0
			if ctx.backdrop then ctx.backdrop.BackgroundTransparency = 0.2 end
		else
			ctx.panel.BackgroundTransparency = 1
			if ctx.backdrop then ctx.backdrop.BackgroundTransparency = 0.4 end
			local r = ctx.plainRect()
			FullScreen.setRect(ctx.panel, UDim2.new(0, r.w, 0, r.h), UDim2.new(0, r.x, 0.5, 0))
			scene.hide()
		end
		layer.Visible = room.on
		lights.place(room.on and { x = p.image.x, y = p.image.y + Layout.TOP, w = p.image.w, h = p.image.h } or nil)
		do local sh = ctx.panel.Parent and ctx.panel.Parent:FindFirstChild("Shadow"); if sh then sh.Visible = not room.on end -- the sibling drop shadow keeps the plain size and showed as a stray lighter rectangle behind the room
		end
		if ctx.onMode then ctx.onMode(room.on) end
		for _, g in ipairs(ctx.hide) do g.Visible = not room.on end
		if RunService:IsStudio() then
			local key = rect.w .. "x" .. rect.h .. (room.on and "on" or "off")
			if key ~= lastKey then
				lastKey = key
				local fit = require(Engine:WaitForChild("PanelLayout")).fitFullScreen(vp.Y, rect.h)
				print(string.format("[PanelFit] stats screen=%dx%d panel=%dx%d top=%d bottom=%d fits=%s", vp.X, vp.Y, rect.w, rect.h, fit.top, fit.bottom, tostring(fit.fits)))
				print(string.format("[StatsRoom] %s slots=%d (plaques %d, pages %d, shelves %d) panel %dx%d", room.on and "painted" or "plain",
					room.on and (#p.plaques + #p.pages + #p.shelves) or 0, room.on and #p.plaques or 0, room.on and #p.pages or 0, room.on and #p.shelves or 0, rect.w, rect.h))
			end
		end
		return room.on
	end

	return room
end

return StatsRoom
