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
	local D = require(script.Parent.GuideDecor) -- tavern noticeboard pieces: parchment cards, wax seals, ribbon, banner, motion
	local INK, NAME_INK = D.INK, D.NAME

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
	local function addPicture(parent, rect, tab, key, emoji, z, pick)
		local holder = newFrame(parent, rect, nil, z, "Picture")
		local emojiLabel = newLabel(holder, { x = 0, y = 0, w = rect.w, h = rect.h }, emoji or "?",
			math.max(24, math.floor(rect.h * 0.6)), CREAM, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, z)
		emojiLabel.TextWrapped = false
		local artId = pick and ContentArt.getImageId("guide_picks", pick) or (key and ContentArt.getImageId(tab, key))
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

	-- The "Best when" / "Best with" ribbon along the bottom of a cell (GuideLayout.tipRect says whether the plan has room for it).
	local function bottomTip(cell, w, bottom, it, m)
		if not m.tipH or m.tipH <= 0 then return end
		local th = GuideLayout.tipH(it, w, m.tips)
		if th > 0 then
			D.tipTag(cell, { x = PAD, y = bottom - th - 6, w = w, h = th }, it, m.tips, Z + 3)
		end
	end

	-- ===== state =====
	local built = false
	local view, cur = nil, 1
	local page, indexHost, titleLabel, indicator, scrim
	local backBtn, nextBtn, replayBtn
	local topicButtons = {}
	local glowedPages = {} -- pages whose After glow has played this time the guide was opened
	local banner, finderSlot
	local finderView, jumpedFrom -- the open "Lost?" finder; the page a finder jump came from (Back returns there)
	local openFinder, closeFinder, refreshNav
	local showPage

	-- ===== page drawers (each draws one page into `host`, sized by L.body) =====
	local drawers = {}

	function drawers.tiles(host, p, L)
		local m = p.plan.m
		for i, step in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local tile = D.parchment(host, r, "Tile", Z)
			addPicture(tile, { x = math.floor((r.w - m.icon) / 2), y = 8, w = m.icon, h = m.icon }, step.iconKey and "guide_icons" or "tutorial_icons", step.iconKey or step.key, step.icon, Z + 2, step.iconKey)
			if step.step then D.seal(tile, { x = 4, y = 4, w = 24, h = 24 }, step.step, Z + 4) end -- Your First Night: numbered wax seals
			bottomTip(tile, r.w - 2 * PAD, r.h, step, m)
			local y = 8 + m.icon + 4
			local th = GuideLayout.textH(step.title, GuideLayout.NAME_SIZE, m.textW)
			newLabel(tile, { x = PAD, y = y, w = m.textW, h = th }, step.title, GuideLayout.NAME_SIZE, NAME_INK, true, Enum.TextXAlignment.Center, Enum.TextYAlignment.Top, Z + 2)
			newLabel(tile, { x = PAD, y = y + th, w = m.textW, h = m.textH - th + 4 }, step.text, GuideLayout.MIN_TEXT, INK, false, Enum.TextXAlignment.Center, Enum.TextYAlignment.Top, Z + 2)
		end
	end

	function drawers.hands(host, p, L, GuideCard)
		local m = p.plan.m
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local row = D.parchment(host, r, "HandRow", Z)
			local top = math.floor((m.mainH - m.cardH) / 2)
			for ci, c in ipairs(it.cards) do
				GuideCard.make(row, c, m.cardW, m.cardH, Z + 2).Position = UDim2.fromOffset(PAD + (ci - 1) * (m.cardW + m.gap), top)
			end
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, m.textW)
			local sh = GuideLayout.textH(it.score, GuideLayout.MIN_TEXT, m.textW)
			local y = math.floor((m.mainH - nh - sh) / 2)
			bottomTip(row, r.w - 2 * PAD, r.h, it, m)
			newLabel(row, { x = m.textX, y = y, w = m.textW, h = nh }, it.name, GuideLayout.NAME_SIZE, NAME_INK, true, nil, nil, Z + 2)
			newLabel(row, { x = m.textX, y = y + nh, w = m.textW, h = sh }, it.score, GuideLayout.MIN_TEXT, INK, false, nil, nil, Z + 2)
		end
	end

	function drawers.pairs(host, p, L, GuideCard)
		local m = p.plan.m
		local SEAL = GuideLayout.SEAL
		local firstView = not glowedPages[cur]
		glowedPages[cur] = true
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local cell = D.parchment(host, r, "PairRow", Z)
			local top = math.floor((m.mainH - m.cardH) / 2)
			GuideCard.make(cell, it.before, m.cardW, m.cardH, Z + 3, { name = "BeforeCard" }).Position = UDim2.fromOffset(GuideLayout.PAD, top)
			D.arrow(cell, { x = GuideLayout.PAD + m.cardW, y = top, w = GuideLayout.ARROW_W, h = m.cardH }, Z + 3)
			local afterX = GuideLayout.PAD + m.cardW + GuideLayout.ARROW_W
			if firstView then D.afterGlow(cell, { x = afterX, y = top, w = m.cardW, h = m.cardH }, Z + 2) end -- one soft glow per page, none in Calm mode
			GuideCard.make(cell, it.after, m.cardW, m.cardH, Z + 3, { name = "AfterCard", gold = true }).Position = UDim2.fromOffset(afterX, top)
			D.sparkle(cell, afterX + m.cardW - 12, math.max(0, top - 6), Z + 8)
			local nameW = m.textW - SEAL - 4
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, nameW)
			local lh = GuideLayout.textH(it.line, GuideLayout.MIN_TEXT, m.textW)
			local nameRow = math.max(nh, SEAL)
			local sideH = m.sideTipH or 0 -- short windows: the tip ribbon sits in the text column under the line
			local y = math.max(2, math.floor((m.mainH - nameRow - lh - 4 - (sideH > 0 and sideH + 4 or 0)) / 2))
			D.seal(cell, { x = m.textX, y = y, w = SEAL, h = SEAL }, (p.n - 1) * p.plan.perPage + i, Z + 3)
			newLabel(cell, { x = m.textX + SEAL + 4, y = y, w = nameW, h = nameRow }, it.name, GuideLayout.NAME_SIZE, NAME_INK, true, nil, Enum.TextYAlignment.Center, Z + 3)
			newLabel(cell, { x = m.textX, y = y + nameRow + 4, w = m.textW, h = lh }, it.line, GuideLayout.MIN_TEXT, INK, false, nil, nil, Z + 3)
			bottomTip(cell, r.w - 2 * PAD, r.h, it, m)
			if sideH > 0 then
				local th = GuideLayout.tipH(it, m.textW, m.tips)
				if th > 0 then D.tipTag(cell, { x = m.textX, y = y + nameRow + 4 + lh + 4, w = m.textW, h = th }, it, m.tips, Z + 3) end
			end
		end
	end

	function drawers.list(host, p)
		local m = p.plan.m
		for i, it in ipairs(p.items) do
			local r = GuideLayout.cellRect(p.plan, i)
			local cell = D.parchment(host, r, "ListRow", Z)
			addPicture(cell, { x = PAD, y = math.floor((m.mainH - m.pic) / 2), w = m.pic, h = m.pic }, it.art and it.art[1], it.art and it.art[2], it.icon, Z + 2)
			local nh = GuideLayout.textH(it.name, GuideLayout.NAME_SIZE, m.textW)
			local lh = GuideLayout.textH(it.line, GuideLayout.MIN_TEXT, m.textW)
			local y = math.max(2, math.floor((m.mainH - nh - lh - 4) / 2))
			bottomTip(cell, r.w - 2 * PAD, r.h, it, m)
			newLabel(cell, { x = m.textX, y = y, w = m.textW, h = nh }, it.name, GuideLayout.NAME_SIZE, NAME_INK, true, nil, nil, Z + 2)
			newLabel(cell, { x = m.textX, y = y + nh + 4, w = m.textW, h = lh }, it.line, GuideLayout.MIN_TEXT, INK, false, nil, nil, Z + 2)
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
		if sc.tip then D.tipTag(host, sc.tip, data, nil, Z + 2) end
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
		if sc.tip then D.tipTag(host, sc.tip, data, nil, Z + 2) end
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
		if sc.tip then D.tipTag(host, sc.tip, data, nil, Z + 2) end
		newLabel(host, sc.caption, data.caption, GuideLayout.MIN_TEXT, CREAM, true, Enum.TextXAlignment.Center, nil, Z + 1)
		for i, row in ipairs(sc.rows) do
			local t = data.tags[i]
			local f = D.parchment(host, row, "TagRow", Z)
			addPicture(f, row.icon, t.art and t.art[1], t.art and t.art[2], t.icon, Z + 2)
			local nh = GuideLayout.textH(t.name, GuideLayout.NAME_SIZE, row.text.w)
			newLabel(f, { x = row.text.x, y = row.text.y, w = row.text.w, h = nh }, t.name, GuideLayout.NAME_SIZE, NAME_INK, true, nil, nil, Z + 2)
			newLabel(f, { x = row.text.x, y = row.text.y + nh, w = row.text.w, h = row.text.h - nh }, t.short, GuideLayout.MIN_TEXT, INK, false, nil, nil, Z + 2)
		end
	end

	function drawers.keys(host, p, L)
		local m = p.plan.m
		local colX = { keyboard = 0, gamepad = m.colW + GAP }
		for _, dev in ipairs({ "keyboard", "gamepad" }) do
			local x0 = colX[dev]
			local col = D.parchment(host, { x = x0, y = 0, w = m.colW, h = L.body.h }, dev == "keyboard" and "KeyboardColumn" or "GamepadColumn", Z)
			newLabel(col, { x = PAD, y = 0, w = m.colW - 2 * PAD, h = m.head }, dev == "keyboard" and "Keyboard" or "Gamepad", 18, NAME_INK, true,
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
					newLabel(col, { x = PAD + kr.labelX, y = y, w = kr.labelW, h = m.rowH }, row.label, GuideLayout.MIN_TEXT, INK, false,
						Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, Z + 2)
				end
			end
		end
	end

	-- ===== topic index (a tavern noticeboard of wooden plaques; a strip of small tags on phones) =====
	local function styleTopicButton(b, active)
		D.paintPlaque(b, active)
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
			list.VerticalAlignment = Enum.VerticalAlignment.Top
		end
		local labels = {}
		for i, topic in ipairs(GuideTopics.Topics) do labels[i] = topic.label end
		local tiles = GuideLayout.indexTiles(view.layout, labels)
		for i, topic in ipairs(GuideTopics.Topics) do
			local b = D.plaque(host, tiles[i], topic.id, topic.label, Z + 2)
			b.LayoutOrder = i
			addButtonHoverScale(b)
			styleTopicButton(b, false)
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

	refreshNav = function()
		if finderView then
			backBtn.Visible, nextBtn.Visible, replayBtn.Visible = true, false, false
			return
		end
		backBtn.Visible = cur > 1 or jumpedFrom ~= nil
		nextBtn.Visible = true
		replayBtn.Visible = (cur == #view.pages) and replayTutorial ~= nil
	end

	closeFinder = function()
		if finderView then finderView:Destroy(); finderView = nil end
		if view then refreshNav() end
	end

	openFinder = function()
		playClickSfx()
		closeFinder()
		local L = view.layout
		local v = newFrame(howToPlayPanel, GuideLayout.finderArea(L), Color3.fromRGB(40, 30, 22), Z + 10, "GuideFinderView")
		roundCorner(v, 8)
		v.Active = true -- taps never fall through to the page
		local okF, Finder = pcall(function() return require(script.Parent.GuideFinder) end)
		if okF then
			local okB, root = pcall(Finder.build, v, { onPick = function(topicId, _, pg)
				local from = cur
				closeFinder()
				local first = view.firstPage[topicId]
				if not first then return end
				showPage(math.min(first + (pg or 1) - 1, view.firstPage[topicId] + view.pages[first].of - 1), true)
				if cur ~= from then jumpedFrom = from end
				refreshNav()
			end })
			if okB and root then -- the screen draws with ZIndexBehavior.Global: lift the finder's own low ZIndex values above the panel
				local function lift(o) if o:IsA("GuiObject") then task.defer(function() if o.Parent then o.ZIndex = o.ZIndex + Z + 10 end end) end end
				for _, o in ipairs(root:GetDescendants()) do lift(o) end
				root.DescendantAdded:Connect(lift)
				lift(root)
			else
				warn("[HowToPlay] finder failed: " .. tostring(root))
			end
		end
		finderView = v
		refreshNav()
	end

	local function placeChrome()
		local L = view.layout
		howToPlayPanel.Size = UDim2.fromOffset(L.panel.w, L.panel.h)
		scrim.Position = UDim2.fromOffset(PAD, L.title.h)
		scrim.Size = UDim2.fromOffset(L.panel.w - 2 * PAD, L.nav.y - L.title.h)
		local nav = GuideLayout.navRects(L)
		for btn, r in pairs({ [backBtn] = nav.back, [nextBtn] = nav.next, [replayBtn] = nav.replay }) do
			btn.Size = UDim2.fromOffset(r.w, r.h)
			btn.Position = UDim2.fromOffset(r.x, r.y)
		end
		titleLabel.TextSize = L.narrow and 20 or 24
		page.Position = UDim2.fromOffset(L.body.x, L.body.y)
		page.Size = UDim2.fromOffset(L.body.w, L.body.h)
		if banner then banner.frame:Destroy(); banner = nil end
		if finderSlot then finderSlot:Destroy(); finderSlot = nil end
		if L.banner then banner = D.banner(howToPlayPanel, L.banner, Z + 1) end
		-- GUIDE FINDER SLOT: the "Lost? Tap what confuses you" button (GuideLayout.FINDER_SLOT reserves L.finder). Tapping it opens
		-- Client/GuideFinder over the page; picking a card jumps to that topic page, and Back returns to the page you left.
		if L.finder then
			finderSlot = newFrame(howToPlayPanel, L.finder, nil, Z + 2, "GuideFinderSlot")
			local fb = Instance.new("TextButton")
			fb.Name = "FinderButton"
			fb.Size = UDim2.fromScale(1, 1)
			fb.Font = Enum.Font.GothamBold
			fb.TextSize = GuideLayout.MIN_TEXT
			fb.TextWrapped = true
			fb.Text = L.wide and "Lost? Tap what confuses you" or "❓ Lost?"
			fb.BackgroundColor3 = D.WAX
			fb.TextColor3 = Color3.fromRGB(255, 240, 220)
			fb.ZIndex = Z + 3
			fb.Parent = finderSlot
			polishButton(fb, 10)
			addButtonHoverScale(fb)
			fb.MouseButton1Click:Connect(function() openFinder() end)
		end
	end

	local function compute()
		local vp = screenGui.AbsoluteSize
		view = GuideTopics.pages(math.max(320, vp.X), math.max(320, vp.Y))
	end

	showPage = function(n, keepReturn)
		local pages = view.pages
		cur = math.clamp(n, 1, #pages)
		if not keepReturn then jumpedFrom = nil end
		local p = pages[cur]
		local L = view.layout
		page:ClearAllChildren()
		local ok, err = pcall(function()
			local GuideCard = require(script.Parent.GuideCard)
			local draw = drawers[p.kind]
			if draw then draw(page, p, L, GuideCard) end
		end)
		if not ok then warn("[HowToPlay] page failed: " .. tostring(err)) end
		-- header: banner scene, parchment ribbon, page dots; the title band names the topic only when there is no banner
		local head = GuideLayout.headRects(L, p.title, p.of)
		for _, nm in ipairs({ "GuideRibbon", "GuideDots" }) do
			local o = howToPlayPanel:FindFirstChild(nm)
			if o then o:Destroy() end
		end
		titleLabel.Position = UDim2.fromOffset(head.title.x, head.title.y)
		titleLabel.Size = UDim2.fromOffset(head.title.w, head.title.h)
		indicator.Position = UDim2.fromOffset(head.indicator.x, head.indicator.y)
		indicator.Size = UDim2.fromOffset(head.indicator.w, head.indicator.h)
		D.dots(howToPlayPanel, head.dots, p.of, p.n, Z + 7)
		if banner and head.ribbon then
			banner.set(p.topic)
			D.ribbon(howToPlayPanel, head.ribbon, p.title .. ((p.of > 1 and head.ribbonCount) and string.format("  %d/%d", p.n, p.of) or ""), Z + 7, head.ribbonSize)
			titleLabel.Text = "How to Play"
		else
			titleLabel.Text = p.title .. (p.of > 1 and string.format("  %d/%d", p.n, p.of) or "")
		end
		indicator.Text = string.format("Page %d of %d", cur, #pages)
		nextBtn.Text = (cur == #pages) and "Got it" or "Next"
		refreshNav()
		for id, b in pairs(topicButtons) do styleTopicButton(b, id == p.topic) end
		scrollIndexTo(p.topic)
		D.pageTurn(page, UDim2.fromOffset(L.body.x, L.body.y)) -- 0.18 s slide and fade, none in Calm mode
	end

	-- Rebuild everything for the current screen size, staying on the same topic and page.
	local function relayout()
		local topic, n = nil, 1
		if view and view.pages[cur] then topic, n = view.pages[cur].topic, view.pages[cur].n end
		closeFinder()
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

		page = Instance.new("CanvasGroup") -- one GroupTransparency fades the whole page for the page turn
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
			if finderView then closeFinder(); return end -- Back from the finder: the page you left
			if jumpedFrom then showPage(jumpedFrom); return end -- Back after a finder jump: the page you left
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
		-- the guide's own pictures (small icons and the topic scene banners) load now, when the guide opens: never at startup, not in the preload plan
		task.spawn(function() pcall(function() ContentArt.preload({ { "guide_icons" }, { "guide_scenes" }, { "guide_picks" }, { "mark_badges" } }, "guide") end) end)
		cur = 1
		jumpedFrom = nil
		glowedPages = {}
		relayout() -- sized for the screen as it is now (the window may have changed since the last open); shows page 1
		popIn(howToPlayBackdrop, howToPlayPanel)
	end

	menuHowToPlayButton.MouseButton1Click:Connect(openHowToPlay)
	helpButton.MouseButton1Click:Connect(openHowToPlay)
	OverlayManager.registerOpener("howToPlay", openHowToPlay) -- the gear menu's How to play row

	return {}
end
