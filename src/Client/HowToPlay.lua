--[[
	Client/HowToPlay.lua
	The "How to Play" guide: a full-screen backdrop and one panel with a TOPIC INDEX (Basics, Hand Rankings, Garnishes,
	Specials, Stamps, Patrons, Recipes, The Counter, Boss Rounds, Tags and Skipping, Controls) and the pages of the chosen
	topic. Pictures first, one short line of words per picture. Reachable from the main menu's "How to Play" button, the
	Settings panel's "How to Play" button and the gear menu.

	  * Index: a vertical list on the left when the panel is 700 px or wider, a horizontally scrolling strip on top on
	    narrow phones. Tapping a topic jumps to its first page; the current topic stays highlighted.
	  * Next and Back page through everything in order; the last page shows "Replay tutorial" and "Got it".
	  * Garnish, Special and Stamp pages show a BEFORE card, an arrow and the AFTER card, drawn by the game's own
	    CardFace.build (Client/GuideCard), so the pictures always match the table.

	ALL content lives in Shared/Engine/GuideTopics (one table; add a topic there) and ALL geometry in Shared/Engine/GuideLayout
	(tested at 1920x1080, 1280x720, 844x390 and 390x844). This file only draws those numbers.

	deps fields:
		screenGui, polishPanel, polishButton, roundCorner, addSoftShadow, playClickSfx, popIn, popOut, addButtonHoverScale,
		menuHowToPlayButton (main menu), helpButton (Settings), replayTutorial (optional function)
	Returns: {}
]]

return function(deps)
	local screenGui = deps.screenGui
	local polishPanel = deps.polishPanel
	local polishButton = deps.polishButton
	local roundCorner = deps.roundCorner
	local addSoftShadow = deps.addSoftShadow
	local playClickSfx = deps.playClickSfx
	local menuHowToPlayButton = deps.menuHowToPlayButton
	local helpButton = deps.helpButton
	local popIn = deps.popIn
	local popOut = deps.popOut
	local addButtonHoverScale = deps.addButtonHoverScale
	local replayTutorial = deps.replayTutorial -- optional function()
	-- BUGFIX (overlapping overlays): see Client/OverlayManager.lua's own header comment for the full story.
	local OverlayManager = require(script.Parent.OverlayManager)

	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
	local ContentArt = require(Engine:WaitForChild("ContentArt"))
	local GuideTopics = require(Engine:WaitForChild("GuideTopics"))
	local GuideLayout = require(Engine:WaitForChild("GuideLayout"))

	local GOLD = Color3.fromRGB(255, 214, 130)
	local CREAM = Color3.fromRGB(250, 240, 220)
	local SOFT = Color3.fromRGB(235, 225, 210)
	local TILE_BG = Color3.fromRGB(60, 45, 32)
	local WOOD = Color3.fromRGB(90, 60, 30)
	local BRASS = Color3.fromRGB(214, 172, 88)
	local Z = 61
	local PAD = GuideLayout.PAD
	local GAP = GuideLayout.GAP

	-- Full-screen dim backdrop. Active = true so clicks never reach the game.
	local howToPlayBackdrop = Instance.new("Frame")
	howToPlayBackdrop.Name = "HowToPlayBackdrop"
	howToPlayBackdrop.Size = UDim2.fromScale(1, 1)
	howToPlayBackdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	howToPlayBackdrop.BackgroundTransparency = 0.45
	howToPlayBackdrop.Active = true
	howToPlayBackdrop.Visible = false
	howToPlayBackdrop.ZIndex = 60 -- above the shop Boss scout chip (ZIndex 40) so the guide is never cut across
	howToPlayBackdrop.Parent = screenGui

	local howToPlayPanel = Instance.new("Frame")
	howToPlayPanel.Name = "HowToPlayPanel"
	howToPlayPanel.Size = UDim2.new(0, 760, 0, 560)
	howToPlayPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	howToPlayPanel.Position = UDim2.fromScale(0.5, 0.5)
	howToPlayPanel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	howToPlayPanel.ZIndex = Z
	howToPlayPanel.Parent = howToPlayBackdrop
	require(script.Parent.TitleBand).attach(howToPlayPanel, { height = 40 })
	polishPanel(howToPlayPanel, 16, "parchment")
	addSoftShadow(howToPlayPanel, 18)
	-- Notice-board art; our own dark scrim (resized with the layout) keeps cream text readable.
	require(script.Parent.PanelArt).add(howToPlayPanel, { key = "how_to_play_bg" })

	-- ===== small builders =====
	local function newFrame(parent, rect, color, z, name)
		local f = Instance.new("Frame")
		if name then f.Name = name end
		f.Position = UDim2.fromOffset(rect.x, rect.y)
		f.Size = UDim2.fromOffset(rect.w, rect.h)
		if color then f.BackgroundColor3 = color else f.BackgroundTransparency = 1 end
		f.BorderSizePixel = 0
		f.ZIndex = z
		f.Parent = parent
		return f
	end

	local function newLabel(parent, rect, text, size, color, bold, xAlign, yAlign, z)
		local l = Instance.new("TextLabel")
		l.Position = UDim2.fromOffset(rect.x, rect.y)
		l.Size = UDim2.fromOffset(rect.w, rect.h)
		l.BackgroundTransparency = 1
		l.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
		l.TextSize = size
		l.TextColor3 = color
		l.TextWrapped = true
		l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
		l.TextYAlignment = yAlign or Enum.TextYAlignment.Top
		l.Text = text
		l.ZIndex = z
		l.Parent = parent
		return l
	end

	-- A painted picture with its emoji underneath: the emoji only shows until (or unless) the art loads.
	local function addPicture(parent, rect, tab, key, emoji, z)
		local holder = newFrame(parent, rect, nil, z, "Picture")
		local emojiLabel = newLabel(holder, { x = 0, y = 0, w = rect.w, h = rect.h }, emoji or "?",
			math.max(24, math.floor(rect.h * 0.6)), CREAM, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, z)
		emojiLabel.TextWrapped = false
		local artId = key and ContentArt.getImageId(tab, key)
		if type(artId) == "string" and artId ~= "" then
			local img = Instance.new("ImageLabel")
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.Image = artId
			img.ScaleType = Enum.ScaleType.Fit
			img.ZIndex = z + 1
			img.Parent = holder
			roundCorner(img, 8)
			local function sync()
				if img.IsLoaded then emojiLabel.Visible = false end
			end
			img:GetPropertyChangedSignal("IsLoaded"):Connect(sync)
			sync()
		end
		return holder
	end

	-- ===== state =====
	local built = false
	local view, cur = nil, 1
	local page, indexHost, titleLabel, indicator, scrim
	local backBtn, nextBtn, replayBtn
	local topicButtons = {}
	local showPage

	-- ===== page drawers (each draws one page into `host`, sized by L.body) =====
	local drawers = {}

	function drawers.tiles(host, p, L)
		local m = p.plan.m
		for i, step in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local tile = newFrame(host, r, TILE_BG, Z + 1, "Tile")
			polishPanel(tile, 10)
			addPicture(tile, { x = math.floor((r.w - m.icon) / 2), y = 8, w = m.icon, h = m.icon }, "tutorial_icons", step.key, step.icon, Z + 2)
			local y = 8 + m.icon + 4
			local th = GuideLayout.textH(step.title, GuideLayout.NAME_SIZE, m.textW)
			newLabel(tile, { x = PAD, y = y, w = m.textW, h = th }, step.title, GuideLayout.NAME_SIZE, GOLD, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Top, Z + 2)
			newLabel(tile, { x = PAD, y = y + th, w = m.textW, h = r.h - y - th - 4 }, step.text, GuideLayout.MIN_TEXT, SOFT, false, Enum.TextXAlignment.Center, Enum.TextYAlignment.Top, Z + 2)
		end
	end

	function drawers.hands(host, p, L, GuideCard)
		local m = p.plan.m
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local row = newFrame(host, r, TILE_BG, Z + 1, "HandRow")
			polishPanel(row, 10)
			local top = math.floor((r.h - m.cardH) / 2)
			for ci, c in ipairs(it.cards) do
				GuideCard.make(row, c, m.cardW, m.cardH, Z + 2).Position = UDim2.fromOffset(PAD + (ci - 1) * (m.cardW + m.gap), top)
			end
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, m.textW)
			local sh = GuideLayout.textH(it.score, GuideLayout.MIN_TEXT, m.textW)
			local y = math.floor((r.h - nh - sh) / 2)
			newLabel(row, { x = m.textX, y = y, w = m.textW, h = nh }, it.name, GuideLayout.NAME_SIZE, GOLD, true, nil, nil, Z + 2)
			newLabel(row, { x = m.textX, y = y + nh, w = m.textW, h = sh }, it.score, GuideLayout.MIN_TEXT, SOFT, false, nil, nil, Z + 2)
		end
	end

	function drawers.pairs(host, p, L, GuideCard)
		local m = p.plan.m
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local cell = newFrame(host, r, TILE_BG, Z + 1, "PairRow")
			polishPanel(cell, 10)
			local top = math.floor((r.h - m.cardH) / 2)
			GuideCard.make(cell, it.before, m.cardW, m.cardH, Z + 2, { name = "BeforeCard" }).Position = UDim2.fromOffset(PAD, top)
			local arrow = newLabel(cell, { x = PAD + m.cardW, y = top, w = GuideLayout.ARROW_W, h = m.cardH }, "→", 26, GOLD, true,
				Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 2)
			arrow.Name = "Arrow"
			arrow.TextWrapped = false
			GuideCard.make(cell, it.after, m.cardW, m.cardH, Z + 2, { name = "AfterCard" }).Position = UDim2.fromOffset(PAD + m.cardW + GuideLayout.ARROW_W, top)
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, m.textW)
			local lh = GuideLayout.textH(it.line, GuideLayout.MIN_TEXT, m.textW)
			local bh = GuideLayout.textH(it.best, GuideLayout.MIN_TEXT, m.textW)
			local y = math.max(2, math.floor((r.h - nh - lh - bh - 8) / 2))
			newLabel(cell, { x = m.textX, y = y, w = m.textW, h = nh }, it.name, GuideLayout.NAME_SIZE, GOLD, true, nil, nil, Z + 2)
			newLabel(cell, { x = m.textX, y = y + nh + 4, w = m.textW, h = lh }, it.line, GuideLayout.MIN_TEXT, CREAM, false, nil, nil, Z + 2)
			newLabel(cell, { x = m.textX, y = y + nh + lh + 8, w = m.textW, h = bh }, it.best, GuideLayout.MIN_TEXT, Color3.fromRGB(190, 230, 170), false, nil, nil, Z + 2)
		end
	end

	function drawers.list(host, p)
		local m = p.plan.m
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local cell = newFrame(host, r, TILE_BG, Z + 1, "ListRow")
			polishPanel(cell, 10)
			addPicture(cell, { x = PAD, y = math.floor((r.h - m.pic) / 2), w = m.pic, h = m.pic }, it.art and it.art[1], it.art and it.art[2], it.icon, Z + 2)
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, m.textW)
			local lh = GuideLayout.textH(it.line, GuideLayout.MIN_TEXT, m.textW)
			local y = math.max(2, math.floor((r.h - nh - lh - 4) / 2))
			newLabel(cell, { x = m.textX, y = y, w = m.textW, h = nh }, it.name, GuideLayout.NAME_SIZE, GOLD, true, nil, nil, Z + 2)
			newLabel(cell, { x = m.textX, y = y + nh + 4, w = m.textW, h = lh }, it.line, GuideLayout.MIN_TEXT, CREAM, false, nil, nil, Z + 2)
		end
	end

	function drawers.patrons(host, p, L)
		local data = p.items[1]
		local sc = GuideLayout.scene("patrons", L, data)
		for i, seat in ipairs(sc.seats) do
			local f = newFrame(host, seat, Color3.fromRGB(46, 34, 24), Z + 1, "Seat" .. i)
			roundCorner(f, 8)
			local stroke = Instance.new("UIStroke")
			stroke.Color = BRASS
			stroke.Thickness = 2
			stroke.Transparency = i == 1 and 0 or 0.5
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = f
			if i == 1 and data.patron then
				local nameH = 36
				addPicture(f, { x = 3, y = 3, w = seat.w - 6, h = seat.h - nameH - 3 }, "patrons", data.patron.id, data.patron.icon, Z + 2)
				newLabel(f, { x = 2, y = seat.h - nameH, w = seat.w - 4, h = nameH }, data.patron.name, GuideLayout.MIN_TEXT, GOLD, true,
					Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 2)
			else
				newLabel(f, { x = 0, y = 0, w = seat.w, h = seat.h }, "+", 28, Color3.fromRGB(150, 130, 100), true,
					Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 2)
			end
		end
		for i, row in ipairs(sc.rows) do
			local e = data.explain[i]
			local pill = newFrame(host, row.pill, Color3.fromRGB(e.color[1], e.color[2], e.color[3]), Z + 1, "Pill" .. e.key)
			roundCorner(pill, 8)
			newLabel(pill, { x = 0, y = 0, w = row.pill.w, h = row.pill.h }, e.key, 17, Color3.fromRGB(255, 255, 255), true,
				Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 2)
			newLabel(host, row.text, e.text, GuideLayout.MIN_TEXT, CREAM, false, nil, Enum.TextYAlignment.Center, Z + 1)
		end
	end

	function drawers.boss(host, p, L)
		local data = p.items[1]
		local sc = GuideLayout.scene("boss", L, data)
		local frame = newFrame(host, sc.portrait, Color3.fromRGB(46, 34, 24), Z + 1, "BossPortrait")
		roundCorner(frame, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Color = BRASS
		stroke.Thickness = 3
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
		addPicture(frame, { x = 4, y = 4, w = sc.portrait.w - 8, h = sc.portrait.h - 8 }, "boss_rounds", data.boss and data.boss.id, "👑", Z + 2)
		local t = sc.text
		local y = t.y
		local nh = GuideLayout.textH(data.boss.name, 20, t.w)
		newLabel(host, { x = t.x, y = y, w = t.w, h = nh }, data.boss.name, 20, GOLD, true, nil, nil, Z + 1)
		y = y + nh + 6
		local rh = GuideLayout.textH(data.boss.rule, GuideLayout.MIN_TEXT, t.w)
		newLabel(host, { x = t.x, y = y, w = t.w, h = rh }, data.boss.rule, GuideLayout.MIN_TEXT, SOFT, false, nil, nil, Z + 1)
		y = y + rh + 12
		local lh = GuideLayout.textH(data.line, GuideLayout.MIN_TEXT, t.w)
		newLabel(host, { x = t.x, y = y, w = t.w, h = lh }, data.line, GuideLayout.MIN_TEXT, Color3.fromRGB(190, 230, 170), true, nil, nil, Z + 1)
	end

	function drawers.tags(host, p, L)
		local data = p.items[1]
		local sc = GuideLayout.scene("tags", L, data)
		-- a picture of the Skip plate (not a button): the same wood and brass the Round Select plate wears
		local skip = newFrame(host, sc.skip, WOOD, Z + 1, "SkipPicture")
		roundCorner(skip, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Color = BRASS
		stroke.Thickness = 2
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = skip
		-- the painted plate (wood with a forward arrow on its right) sits over the drawn one; the word stays real text on its plain left half
		local skipArt = data.skipArt and ContentArt.getImageId(data.skipArt[1], data.skipArt[2])
		if skipArt then
			skip.BackgroundTransparency = 1
			stroke.Enabled = false
			local pic = Instance.new("ImageLabel")
			pic.Name = "SkipPlateArt"
			pic.Size = UDim2.fromScale(1, 1)
			pic.BackgroundTransparency = 1
			pic.Image = skipArt
			pic.ScaleType = Enum.ScaleType.Fit
			pic.ZIndex = Z + 2
			pic.Parent = skip
			newLabel(skip, { x = 0, y = 0, w = math.floor(sc.skip.w * 0.58), h = sc.skip.h }, data.skipLabel, 20, CREAM, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 3)
		else
			newLabel(skip, { x = 0, y = 0, w = sc.skip.w, h = sc.skip.h }, data.skipLabel, 20, CREAM, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 2)
		end
		local arrow = newLabel(host, sc.arrow, "→", 34, GOLD, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 1)
		arrow.TextWrapped = false
		local plate = newFrame(host, sc.plate, TILE_BG, Z + 1, "TagPicture")
		roundCorner(plate, 12)
		local ps = Instance.new("UIStroke")
		ps.Color = GOLD
		ps.Thickness = 2
		ps.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ps.Parent = plate
		addPicture(plate, { x = 6, y = 6, w = sc.plate.w - 12, h = sc.plate.h - 12 }, data.tagArt and data.tagArt[1], data.tagArt and data.tagArt[2], data.tagIcon, Z + 2)
		newLabel(host, sc.caption, data.caption, GuideLayout.MIN_TEXT, CREAM, true, Enum.TextXAlignment.Center, nil, Z + 1)
		for i, row in ipairs(sc.rows) do
			local t = data.tags[i]
			local f = newFrame(host, row, TILE_BG, Z + 1, "TagRow")
			polishPanel(f, 8)
			addPicture(f, row.icon, t.art and t.art[1], t.art and t.art[2], t.icon, Z + 2)
			local nh = GuideLayout.textH(t.name, GuideLayout.NAME_SIZE, row.text.w)
			newLabel(f, { x = row.text.x, y = row.text.y, w = row.text.w, h = nh }, t.name, GuideLayout.NAME_SIZE, GOLD, true, nil, nil, Z + 2)
			newLabel(f, { x = row.text.x, y = row.text.y + nh, w = row.text.w, h = row.text.h - nh }, t.short, GuideLayout.MIN_TEXT, SOFT, false, nil, nil, Z + 2)
		end
	end

	function drawers.keys(host, p, L)
		local m = p.plan.m
		local colX = { keyboard = 0, gamepad = m.colW + GAP }
		for _, dev in ipairs({ "keyboard", "gamepad" }) do
			local x0 = colX[dev]
			local col = newFrame(host, { x = x0, y = 0, w = m.colW, h = L.body.h }, TILE_BG, Z + 1, dev == "keyboard" and "KeyboardColumn" or "GamepadColumn")
			polishPanel(col, 10)
			newLabel(col, { x = PAD, y = 0, w = m.colW - 2 * PAD, h = m.head }, dev == "keyboard" and "Keyboard" or "Gamepad", 18, GOLD, true,
				Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, Z + 2)
			for i, it in ipairs(p.items) do
				local row = it[dev]
				if row then
					local y = m.head + GAP + (i - 1) * m.rowH
					local kr = GuideLayout.keyRow(row, m.colW - 2 * PAD, m.capH)
					for _, c in ipairs(kr.caps) do
						local cap = newFrame(col, { x = PAD + c.x, y = y + 4, w = c.w, h = m.capH }, Color3.fromRGB(240, 232, 215), Z + 2, "KeyCap")
						roundCorner(cap, 7)
						local cs = Instance.new("UIStroke")
						cs.Color = Color3.fromRGB(120, 90, 55)
						cs.Thickness = 2
						cs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
						cs.Parent = cap
						local capLabel = newLabel(cap, { x = 0, y = 0, w = c.w, h = m.capH }, c.text, GuideLayout.MIN_TEXT, Color3.fromRGB(50, 34, 20), true,
							Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, Z + 3)
						capLabel.TextWrapped = false
					end
					newLabel(col, { x = PAD + kr.labelX, y = y, w = kr.labelW, h = m.rowH }, row.label, GuideLayout.MIN_TEXT, CREAM, false,
						Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, Z + 2)
				end
			end
		end
	end

	-- ===== topic index =====
	local function styleTopicButton(b, active)
		b.BackgroundColor3 = active and BRASS or WOOD
		b.TextColor3 = active and Color3.fromRGB(40, 28, 16) or CREAM
	end

	local function scrollIndexTo(topicId)
		local b = topicButtons[topicId]
		if not b or not indexHost then return end
		task.defer(function()
			if not b.Parent then return end
			local vertical = view.layout.index.vertical
			local pos = vertical and (b.AbsolutePosition.Y - indexHost.AbsolutePosition.Y + indexHost.CanvasPosition.Y)
				or (b.AbsolutePosition.X - indexHost.AbsolutePosition.X + indexHost.CanvasPosition.X)
			if vertical then
				indexHost.CanvasPosition = Vector2.new(0, math.max(0, pos - 40))
			else
				indexHost.CanvasPosition = Vector2.new(math.max(0, pos - 40), 0)
			end
		end)
	end

	local function buildIndex()
		if indexHost then indexHost:Destroy() end
		topicButtons = {}
		local r = view.layout.index
		local host = Instance.new("ScrollingFrame")
		host.Name = "TopicIndex"
		host.Position = UDim2.fromOffset(r.x, r.y)
		host.Size = UDim2.fromOffset(r.w, r.h)
		host.BackgroundTransparency = 1
		host.BorderSizePixel = 0
		host.ScrollBarThickness = 5
		host.ScrollBarImageColor3 = BRASS
		host.ZIndex = Z + 1
		host.Parent = howToPlayPanel
		local list = Instance.new("UIListLayout")
		list.SortOrder = Enum.SortOrder.LayoutOrder
		list.Padding = UDim.new(0, 6)
		list.Parent = host
		if r.vertical then
			host.ScrollingDirection = Enum.ScrollingDirection.Y
			host.CanvasSize = UDim2.new()
			host.AutomaticCanvasSize = Enum.AutomaticSize.Y
			list.FillDirection = Enum.FillDirection.Vertical
		else
			host.ScrollingDirection = Enum.ScrollingDirection.X
			host.CanvasSize = UDim2.new()
			host.AutomaticCanvasSize = Enum.AutomaticSize.X
			list.FillDirection = Enum.FillDirection.Horizontal
			list.VerticalAlignment = Enum.VerticalAlignment.Center
		end
		for i, topic in ipairs(GuideTopics.Topics) do
			local b = Instance.new("TextButton")
			b.Name = "Topic_" .. topic.id
			b.LayoutOrder = i
			b.Size = r.vertical and UDim2.new(1, -10, 0, GuideLayout.BTN) or UDim2.fromOffset(GuideLayout.stripButtonW(topic.label), GuideLayout.BTN)
			b.AutoButtonColor = false
			b.Font = Enum.Font.GothamBold
			b.TextSize = 16
			b.TextWrapped = true
			b.Text = topic.label
			b.ZIndex = Z + 2
			b.Parent = host
			roundCorner(b, 10)
			styleTopicButton(b, false)
			addButtonHoverScale(b)
			b.MouseButton1Click:Connect(function()
				playClickSfx()
				showPage(view.firstPage[topic.id])
			end)
			topicButtons[topic.id] = b
		end
		indexHost = host
	end

	-- ===== layout and paging =====
	local function makeNavButton(text, kind)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(120, GuideLayout.BTN)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 18
		b.Text = text
		b.BackgroundColor3 = WOOD
		b.TextColor3 = CREAM
		b.ZIndex = Z + 2
		b.Parent = howToPlayPanel
		polishButton(b, 10)
		addButtonHoverScale(b)
		-- the equipped Card Set's plate (Next green, Back and Replay dark); classic keeps the flat buttons
		if pcall(function() return require(script.Parent.TavernKit).setPlateButton(b, kind) end) and b:GetAttribute("BasePiece") then b.TextColor3 = CREAM end
		task.defer(function() -- no plate was drawn (classic): the flat wood face stays solid, never a bare word on the busy room
			if b.Parent and not b:GetAttribute("BasePiece") and b.BackgroundTransparency >= 0.99 and not b:FindFirstChildWhichIsA("ImageLabel") then
				b.BackgroundTransparency = 0
			end
		end)
		return b
	end

	local function placeChrome()
		local L = view.layout
		howToPlayPanel.Size = UDim2.fromOffset(L.panel.w, L.panel.h)
		scrim.Position = UDim2.fromOffset(PAD, L.title.h)
		scrim.Size = UDim2.fromOffset(L.panel.w - 2 * PAD, L.nav.y - L.title.h)
		local pw = L.panel.w
		titleLabel.Position = UDim2.fromOffset(PAD + 4, 0)
		titleLabel.Size = UDim2.fromOffset(pw - 2 * PAD - 120, L.title.h)
		titleLabel.TextSize = L.narrow and 20 or 24
		indicator.Position = UDim2.fromOffset(pw - PAD - 116, 0)
		indicator.Size = UDim2.fromOffset(100, L.title.h)
		local btnW, replayW = L.narrow and 84 or 120, L.narrow and 150 or 190
		local navY = L.nav.y + math.floor((L.nav.h - GuideLayout.BTN) / 2)
		backBtn.Size = UDim2.fromOffset(btnW, GuideLayout.BTN)
		backBtn.Position = UDim2.fromOffset(PAD, navY)
		nextBtn.Size = UDim2.fromOffset(btnW, GuideLayout.BTN)
		nextBtn.Position = UDim2.fromOffset(pw - PAD - btnW, navY)
		replayBtn.Size = UDim2.fromOffset(replayW, GuideLayout.BTN)
		replayBtn.Position = UDim2.fromOffset(pw - PAD - btnW - GAP - replayW, navY)
		page.Position = UDim2.fromOffset(L.body.x, L.body.y)
		page.Size = UDim2.fromOffset(L.body.w, L.body.h)
	end

	local function compute()
		local vp = screenGui.AbsoluteSize
		view = GuideTopics.pages(math.max(320, vp.X), math.max(320, vp.Y))
	end

	showPage = function(n)
		local pages = view.pages
		cur = math.clamp(n, 1, #pages)
		local p = pages[cur]
		page:ClearAllChildren()
		local ok, err = pcall(function()
			local GuideCard = require(script.Parent.GuideCard)
			local draw = drawers[p.kind]
			if draw then draw(page, p, view.layout, GuideCard) end
		end)
		if not ok then warn("[HowToPlay] page failed: " .. tostring(err)) end
		titleLabel.Text = p.title .. (p.of > 1 and string.format("  %d/%d", p.n, p.of) or "")
		indicator.Text = string.format("Page %d of %d", cur, #pages)
		backBtn.Visible = cur > 1
		replayBtn.Visible = (cur == #pages) and replayTutorial ~= nil
		nextBtn.Text = (cur == #pages) and "Got it" or "Next"
		for id, b in pairs(topicButtons) do styleTopicButton(b, id == p.topic) end
		scrollIndexTo(p.topic)
	end

	-- Rebuild everything for the current screen size, staying on the same topic and page.
	local function relayout()
		local topic, n = nil, 1
		if view and view.pages[cur] then topic, n = view.pages[cur].topic, view.pages[cur].n end
		compute()
		placeChrome()
		buildIndex()
		local first = topic and view.firstPage[topic] or 1
		showPage(first + math.min(n, view.pages[first].of) - 1)
	end

	local function build()
		if built then return end
		built = true
		compute()

		scrim = Instance.new("Frame")
		scrim.Name = "BodyScrim"
		scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		scrim.BackgroundTransparency = 0.3
		scrim.BorderSizePixel = 0
		scrim.Active = false
		scrim.ZIndex = Z
		scrim.Parent = howToPlayPanel
		roundCorner(scrim, 8)

		titleLabel = Instance.new("TextLabel")
		titleLabel.Name = "GuideTitle"
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextSize = 24
		titleLabel.TextColor3 = CREAM
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.ZIndex = Z + 1
		titleLabel.Parent = howToPlayPanel

		indicator = Instance.new("TextLabel")
		indicator.Name = "PageIndicator"
		indicator.BackgroundTransparency = 1
		indicator.Font = Enum.Font.Gotham
		indicator.TextSize = 15
		indicator.TextColor3 = SOFT
		indicator.TextXAlignment = Enum.TextXAlignment.Right
		indicator.ZIndex = Z + 1
		indicator.Parent = howToPlayPanel

		page = Instance.new("Frame")
		page.Name = "GuidePage"
		page.BackgroundTransparency = 1
		page.ZIndex = Z + 1
		page.Parent = howToPlayPanel

		backBtn = makeNavButton("Back", "secondary")
		nextBtn = makeNavButton("Next", "primary") -- becomes "Got it" on the last page
		replayBtn = makeNavButton("Replay tutorial", "secondary")
		replayBtn.Visible = false

		-- panel fill, title and page line wear the equipped Card Set (7:1 ink); classic keeps its colours
		require(script.Parent.HintSkin).bind(howToPlayPanel, nil, { titleLabel, indicator }, { plate = Color3.fromRGB(40, 30, 22), edge = GOLD, ink = CREAM })

		replayBtn.MouseButton1Click:Connect(function()
			playClickSfx()
			popOut(howToPlayBackdrop, howToPlayPanel)
			if replayTutorial then
				replayTutorial()
			end
		end)
		backBtn.MouseButton1Click:Connect(function()
			playClickSfx()
			showPage(cur - 1)
		end)
		nextBtn.MouseButton1Click:Connect(function()
			playClickSfx()
			if cur < #view.pages then
				showPage(cur + 1)
			else
				popOut(howToPlayBackdrop, howToPlayPanel)
			end
		end)

		placeChrome()
		buildIndex()
		showPage(1)
		screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if howToPlayBackdrop.Visible then relayout() end
		end)
	end

	OverlayManager.register("howToPlay", function()
		popOut(howToPlayBackdrop, howToPlayPanel)
	end)
	-- Escape and a click on the dark area close it at any page (Client/PopupDismiss).
	require(script.Parent.PopupDismiss).attach(howToPlayBackdrop, { id = "howToPlay", panel = howToPlayPanel, button = true })

	-- Hide the dark menu title/shadow/ribbon while How to Play is open (they bled through above the panel).
	local menuRoot = menuHowToPlayButton:FindFirstAncestor("MenuRoot")
	howToPlayBackdrop:GetPropertyChangedSignal("Visible"):Connect(function()
		if not menuRoot then return end
		for _, n in ipairs({ "MenuTitle", "MenuTitleShadow", "MenuRibbon" }) do
			local o = menuRoot:FindFirstChild(n)
			if o then o.Visible = not howToPlayBackdrop.Visible end
		end
	end)

	local function openHowToPlay()
		playClickSfx()
		OverlayManager.closeAllExcept("howToPlay")
		build()
		-- the guide's own pictures (6 small images) load now, when the guide opens: never at startup, not in the preload plan
		task.spawn(function() pcall(function() ContentArt.preload({ { "guide_icons" }, { "mark_badges" } }, "guide") end) end)
		cur = 1
		relayout() -- sized for the screen as it is now (the window may have changed since the last open)
		showPage(1)
		popIn(howToPlayBackdrop, howToPlayPanel)
	end

	menuHowToPlayButton.MouseButton1Click:Connect(openHowToPlay)
	helpButton.MouseButton1Click:Connect(openHowToPlay)
	OverlayManager.registerOpener("howToPlay", openHowToPlay) -- the gear menu's How to play row

	return {}
end
