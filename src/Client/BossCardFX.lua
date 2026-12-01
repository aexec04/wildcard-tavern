--[[
	Client/BossCardFX.lua
	Gameplay2 boss round presentation (rules in Engine/BossCard, tested): the Boss card at the left (portrait, name, rule), the boss name
	with a red health bar in the top scroll, a pulsing gold glow and crown on the Boss card and a soft gold edge on every Patron card.
	Health = Target minus Score, floored at 0, tweened 0.3 s (instant in Calm mode). Display only, except the Boss portrait: hover it (mouse) or tap it
	(touch) to open the boss tooltip (name, rule, "Beat it" reward; rules and rects in Engine/BossTooltipLayout). It is the one persistent place the
	boss rule is read on the table; a tap elsewhere closes it. The portrait wears a tiny "i" badge and a hover glow (no glow in Calm mode).

	update(layer, state, rects, viewW, viewH)   called from Gameplay2.update; hides everything when this is not a boss round
	hide()
	liveRect() -> the Boss card rect while shown (the round hints dodge it), else nil
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("BossCard"))
local Moments = require(Engine:WaitForChild("Gameplay2Moments"))
local ContentArt = require(Engine:WaitForChild("ContentArt"))
local ClientSettings = require(script.Parent.ClientSettings)
local TipLayout = require(Engine:WaitForChild("BossTooltipLayout"))
local UserInputService = game:GetService("UserInputService")

local M = {}
local GOLD = Color3.fromRGB(246, 196, 70)
local CREAM = Color3.fromRGB(250, 240, 220)
local card, seatCard, top, glowFrames, lastFill, lastBossId, seatBossId, pulseTweens, bannedKey
local tipGroup, tipHit, tipDismiss, tipGlow, tipHover, tipPinned, tipShown, tipTween

local function calm() return ClientSettings.get("reduceShake") == true end
local function fast() return ClientSettings.get("animSpeed") == "fast" end

-- The emblem for a boss with no portrait art: its painted rule glyph (Engine/BossRuleGlyphs) on a dark plate, else the serif letter icon.
local function setFace(face, hasArt, boss)
	local g = face:FindFirstChild("Glyph"); if g then g:Destroy() end
	face.BackgroundTransparency = 1
	face.Text = ""
	if hasArt then face.Visible = false; return end
	face.Visible = true
	local okG, drawn = pcall(function() return require(script.Parent.BossGlyph).apply(face, boss and boss.id, { 246, 196, 70 }) end)
	if not okG then warn("[BossCardFX] glyph failed: " .. tostring(drawn)) end
	if okG and drawn then face.BackgroundTransparency = 0; return end
	face.Text = Moments.bossIcon(boss and boss.rules)
end

local function stopPulse()
	for _, tw in ipairs(pulseTweens or {}) do tw:Cancel() end
	pulseTweens = nil
end

local function label(parent, name, font, color, z)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Font = font
	t.TextColor3 = color
	t.TextTransparency = 0
	t.TextStrokeTransparency = 1
	t.Active = false
	t.ZIndex = z
	t.Parent = parent
	return t
end

local function place(f, r) f.Position = UDim2.fromOffset(r.x, r.y); f.Size = UDim2.fromOffset(r.w, r.h) end

local function buildCard(layer)
	local f = Instance.new("Frame")
	f.Name = "BossCard"
	f.BackgroundColor3 = Color3.fromRGB(62, 38, 22) -- dark carved wood like the top plates
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 28
	f.Parent = layer
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = f
	local st = Instance.new("UIStroke"); st.Name = "Glow"; st.Color = GOLD; st.Thickness = 3; st.Parent = f
	local pf = Instance.new("Frame"); pf.Name = "Portrait"; pf.BackgroundColor3 = Color3.fromRGB(60, 22, 18); pf.BorderSizePixel = 0; pf.Active = false; pf.ZIndex = 29; pf.Parent = f
	local pc = Instance.new("UICorner"); pc.CornerRadius = UDim.new(0, 8); pc.Parent = pf
	local ps = Instance.new("UIStroke"); ps.Color = Color3.fromRGB(150, 38, 30); ps.Thickness = 2; ps.Parent = pf
	local face = label(pf, "Face", Enum.Font.GothamBold, CREAM, 30)
	face.AnchorPoint = Vector2.new(0.5, 0.5); face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromScale(1, 1); face.TextScaled = true; face.Text = "!"; face.Font = Enum.Font.Fondamento
	local fr = Instance.new("UIAspectRatioConstraint"); fr.AspectRatio = 1; fr.Parent = face -- the drawn glyph stays square
	local nm = label(f, "Title", Enum.Font.GothamBold, GOLD, 29) -- the name is small and gold above the rule text
	nm.TextXAlignment = Enum.TextXAlignment.Left; nm.TextYAlignment = Enum.TextYAlignment.Top; nm.TextTruncate = Enum.TextTruncate.AtEnd
	local rl = label(f, "Rule", Enum.Font.Gotham, CREAM, 29)
	rl.TextXAlignment = Enum.TextXAlignment.Left; rl.TextYAlignment = Enum.TextYAlignment.Top; rl.TextWrapped = true
	return f
end

-- soft candlelight: `n` stacked UIStroke rings, each `step` px thick, fading outward; parented to the card so they follow it (no picture needed)
local function addRings(f, n, step, radius, z)
	for i = 1, n do
		local d = (i - 1) * step
		local ring = Instance.new("Frame")
		ring.Name = "OuterGlow" .. i
		ring.BackgroundTransparency = 1
		ring.BorderSizePixel = 0
		ring.Active = false
		ring.ZIndex = z
		ring.Position = UDim2.fromOffset(-d, -d)
		ring.Size = UDim2.new(1, 2 * d, 1, 2 * d)
		ring.Parent = f
		local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, radius + d); rc.Parent = ring
		local rs = Instance.new("UIStroke"); rs.Name = "Ring"; rs.Color = GOLD; rs.Thickness = step; rs.Transparency = 0.5; rs.Parent = ring
	end
end

-- the Boss's own portrait beside the Round plate (never in a Patron seat): portrait filling it, a red BOSS tag on a roomy size
local function buildSeatCard(layer)
	local f = Instance.new("Frame")
	f.Name = "BossSeatCard"
	f.BackgroundColor3 = Color3.fromRGB(60, 22, 18)
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 28
	f.Parent = layer
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = f
	local st = Instance.new("UIStroke"); st.Name = "Glow"; st.Color = GOLD; st.Thickness = 3; st.Parent = f
	addRings(f, 3, 10, 8, 27)
	local art = Instance.new("Frame"); art.Name = "Art"; art.BackgroundTransparency = 1; art.BorderSizePixel = 0; art.Active = false
	art.Size = UDim2.fromScale(1, 1); art.ZIndex = 29; art.ClipsDescendants = true; art.Parent = f
	local face = label(art, "Face", Enum.Font.GothamBold, CREAM, 30)
	face.AnchorPoint = Vector2.new(0.5, 0.5); face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromScale(1, 1); face.TextScaled = true; face.Text = "!"; face.Font = Enum.Font.Fondamento
	local fr = Instance.new("UIAspectRatioConstraint"); fr.AspectRatio = 1; fr.Parent = face -- the drawn glyph stays square
	local strip = label(f, "Title", Enum.Font.GothamBold, CREAM, 32)
	strip.BackgroundTransparency = 0.2; strip.BackgroundColor3 = Color3.fromRGB(34, 16, 12)
	strip.AnchorPoint = Vector2.new(0, 1); strip.Position = UDim2.fromScale(0, 1); strip.Size = UDim2.new(1, 0, 0, 24)
	strip.TextScaled = true; strip.TextTruncate = Enum.TextTruncate.AtEnd
	local sc = Instance.new("UICorner"); sc.CornerRadius = UDim.new(0, 6); sc.Parent = strip
	local tag = label(f, "Tag", Enum.Font.GothamBold, CREAM, 33)
	tag.BackgroundTransparency = 0; tag.BackgroundColor3 = Color3.fromRGB(205, 40, 36)
	tag.Position = UDim2.fromOffset(6, 6); tag.Size = UDim2.fromOffset(46, 18); tag.Text = "BOSS"; tag.TextScaled = true
	local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 4); tc.Parent = tag
	local crown = label(f, "Crown", Enum.Font.GothamBold, GOLD, 34)
	crown.AnchorPoint = Vector2.new(0.5, 1); crown.Position = UDim2.new(0.5, 0, 0, 10); crown.Size = UDim2.fromOffset(34, 24)
	crown.Text = "\u{1F451}"; crown.TextScaled = true
	return f
end

local function buildTop(layer)
	local f = Instance.new("Frame")
	f.Name = "BossHealth"
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 8
	f.Parent = layer
	local plate = Instance.new("Frame") -- the taller boss plate behind the rows (hidden when the scroll itself carries them)
	plate.Name = "Plate"
	plate.BackgroundColor3 = Color3.fromRGB(62, 38, 22) -- dark carved wood like the other top plates
	plate.BorderSizePixel = 0
	plate.Active = false
	plate.ZIndex = 8
	plate.Visible = false
	plate.Parent = f
	local pcn = Instance.new("UICorner"); pcn.CornerRadius = UDim.new(0, 10); pcn.Parent = plate
	local pst = Instance.new("UIStroke"); pst.Color = GOLD; pst.Thickness = 2; pst.Parent = plate
	local pg = Instance.new("UIGradient"); pg.Color = ColorSequence.new(Color3.fromRGB(84, 54, 32), Color3.fromRGB(46, 28, 16)); pg.Rotation = 90; pg.Parent = plate -- Color stops only
	local nm = label(f, "Title", Enum.Font.Merriweather, CREAM, 9)
	nm.TextTruncate = Enum.TextTruncate.AtEnd
	local bar = Instance.new("Frame"); bar.Name = "Bar"; bar.BackgroundColor3 = Color3.fromRGB(52, 14, 14); bar.BorderSizePixel = 0; bar.Active = false; bar.ZIndex = 9; bar.Parent = f
	local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = bar
	local bs = Instance.new("UIStroke"); bs.Color = Color3.fromRGB(246, 196, 70); bs.Thickness = 2.5; bs.Parent = bar
	local fill = Instance.new("Frame"); fill.Name = "Fill"; fill.BackgroundColor3 = Color3.fromRGB(205, 40, 36); fill.BorderSizePixel = 0; fill.Active = false; fill.ZIndex = 10; fill.Parent = bar
	local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 4); fc.Parent = fill
	local fg = Instance.new("UIGradient"); fg.Color = ColorSequence.new(Color3.fromRGB(236, 78, 64), Color3.fromRGB(158, 24, 24)); fg.Rotation = 90; fg.Parent = fill -- a lit top edge, so the bar reads as a filled gauge in a frame, not a flat slab
	fill.Position = UDim2.fromOffset(4, 4)
	local num = label(bar, "Num", Enum.Font.GothamBold, CREAM, 11)
	num.Size = UDim2.fromScale(1, 1); num.TextStrokeTransparency = 0.4; num.TextStrokeColor3 = Color3.fromRGB(30, 8, 8)
	local night = label(f, "Night", Enum.Font.Gotham, Color3.fromRGB(226, 205, 160), 9)
	return f
end

-- The portrait tooltip: boss name (gold), the rule (cream, 15 px) and "Beat it: ..." on a dark plate under the portrait. Shown by mouse hover or a
-- touch tap (pinned), hidden by leaving it or tapping anywhere else; fades 0.1 s (Engine/GameSpeed), no tween in Calm mode.
local function applyTip()
	if not tipGroup then return end
	local want = TipLayout.visible(tipHover, tipPinned)
	if tipGlow then pcall(function() tipGlow.setHover(tipHover == true and not calm()) end) end -- no glow in Calm mode
	if tipDismiss then tipDismiss.Visible = tipPinned == true and want end
	if want == tipShown then return end
	tipShown = want
	if tipTween then tipTween:Cancel(); tipTween = nil end
	local d = TipLayout.fade(calm(), fast())
	if want then
		tipGroup.Visible = true
		if d <= 0 then tipGroup.GroupTransparency = 0
		else
			tipGroup.GroupTransparency = 1
			tipTween = TweenService:Create(tipGroup, TweenInfo.new(d), { GroupTransparency = 0 }); tipTween:Play()
		end
	elseif d <= 0 then
		tipGroup.GroupTransparency = 1; tipGroup.Visible = false
	else
		local tw = TweenService:Create(tipGroup, TweenInfo.new(d), { GroupTransparency = 1 })
		tipTween = tw
		tw.Completed:Connect(function() if tipTween == tw and not tipShown then tipGroup.Visible = false end end)
		tw:Play()
	end
end

local function buildTip(layer)
	tipHover, tipPinned, tipShown, tipTween = false, false, false, nil
	local dismiss = Instance.new("TextButton") -- full screen, behind the plate: a touch tap anywhere else closes a pinned tooltip
	dismiss.Name = "BossPortraitDismissTooltip"
	dismiss.Text = ""; dismiss.AutoButtonColor = false; dismiss.BackgroundTransparency = 1; dismiss.BorderSizePixel = 0
	dismiss.Size = UDim2.fromScale(1, 1); dismiss.ZIndex = TipLayout.DISMISS_Z; dismiss.Visible = false
	dismiss.Parent = layer
	dismiss.Activated:Connect(function() tipPinned = false; applyTip() end)
	tipDismiss = dismiss
	local g = Instance.new("CanvasGroup")
	g.Name = "BossPortraitTooltip" -- Boss...Tooltip: the popup rules hide it while any popup is open (Engine/PopupLayers)
	g.BackgroundColor3 = Color3.fromRGB(34, 22, 14); g.BackgroundTransparency = 0.04
	g.BorderSizePixel = 0; g.Active = false; g.ZIndex = TipLayout.Z; g.Visible = false; g.GroupTransparency = 1
	g.Parent = layer
	local gc = Instance.new("UICorner"); gc.CornerRadius = UDim.new(0, 8); gc.Parent = g
	local gs = Instance.new("UIStroke"); gs.Color = GOLD; gs.Thickness = 2; gs.Parent = g
	local function lbl(nm, font, size, color)
		local t = label(g, nm, font, color, TipLayout.Z + 1)
		t.TextSize = size; t.TextXAlignment = Enum.TextXAlignment.Left; t.TextYAlignment = Enum.TextYAlignment.Top
		t.TextWrapped = true
		return t
	end
	local n = lbl("TipName", Enum.Font.Merriweather, TipLayout.NAME_SIZE, GOLD); n.TextWrapped = false; n.TextTruncate = Enum.TextTruncate.AtEnd
	lbl("TipRule", Enum.Font.Gotham, TipLayout.RULE_SIZE, CREAM)
	lbl("TipReward", Enum.Font.GothamBold, TipLayout.REWARD_SIZE, GOLD)
	tipGroup = g
	local hit = Instance.new("TextButton") -- invisible tap target, at least 44 px even when the portrait is small
	hit.Name = "BossPortraitHit"
	hit.Text = ""; hit.AutoButtonColor = false; hit.BackgroundTransparency = 1; hit.BorderSizePixel = 0
	hit.Active = true; hit.ZIndex = TipLayout.HIT_Z; hit.Visible = false
	hit.Parent = layer
	hit.MouseEnter:Connect(function() tipHover = true; applyTip() end)
	hit.MouseLeave:Connect(function() tipHover = false; applyTip() end)
	hit.Activated:Connect(function()
		tipPinned = TipLayout.tap(tipPinned, UserInputService:GetLastInputType() == Enum.UserInputType.Touch)
		applyTip()
	end)
	tipHit = hit
end

local function hideTip()
	tipHover, tipPinned = false, false
	if tipHit then tipHit.Visible = false end
	if tipDismiss then tipDismiss.Visible = false end
	if tipGroup then
		if tipTween then tipTween:Cancel(); tipTween = nil end
		tipGroup.Visible = false; tipGroup.GroupTransparency = 1
	end
	tipShown = false
	if tipGlow then pcall(function() tipGlow.setHover(false) end) end
end

local function clearGlow()
	for _, g in ipairs(glowFrames or {}) do g:Destroy() end
	glowFrames = nil
end

function M.hide(keepRoom)
	if not keepRoom then pcall(function() require(script.Parent.BossRoomFX).set(nil, false) end) end
	if card then card.Visible = false end
	if seatCard then seatCard.Visible = false end
	hideTip()
	seatBossId = nil
	if top then top.Visible = false end
	clearGlow()
	stopPulse()
	lastFill, lastBossId = nil, nil
end

function M.liveRect()
	if card and card.Visible and card.Parent then
		return { x = card.Position.X.Offset, y = card.Position.Y.Offset, w = card.Size.X.Offset, h = card.Size.Y.Offset }
	end
	return nil
end

local function applySeatGlow()
	clearGlow() -- the Patron seats carry no resting edge or halo any more; they glow on hover only (PatronRow + HoverGlowFX)
end

M.setFace = setFace

function M.update(layer, state, rects, viewW, viewH)
	local name, rule = Moments.bossText(state)
	local banned = state.bossModifier == nil and name ~= nil -- a banned rule: the card stays and says "Rule banned" (Engine/BossRoom.bannedCard)
	local onBoss = name ~= nil and state.phase == "playing" and not banned -- no crimson room for a Boss with no rule
	pcall(function() require(script.Parent.BossRoomFX).set(layer, onBoss) end) -- the whole room turns crimson for a Boss Round and clears with it (Engine/BossRoom)
	if not name or state.phase ~= "playing" or layer:FindFirstChild("BossIntro") then M.hide(true); return end
	local spot = nil -- the left Boss card (name plus rule) is retired: the one rule chip (Gameplay2MomentsFX) carries the rule, the portrait and meter stay
	pcall(function() -- a red Concept T plate or old rule strip left behind the Boss card: gone before the card shows
		require(script.Parent.BossPresenceFX).hide()
		for _, n in ipairs({ "BossPresencePlate", "BossBanner" }) do
			local old = layer:FindFirstChild(n) or (layer.Parent and layer.Parent:FindFirstChild(n))
			if old then old:Destroy() end
		end
	end)
	if not card or card.Parent ~= layer then card = buildCard(layer) end
	if not top or top.Parent ~= layer then top = buildTop(layer) end
	if not seatCard or seatCard.Parent ~= layer then seatCard = buildSeatCard(layer); seatBossId = nil end
	pcall(function() -- the same ornate plate picture the Target and Tips plates use (colour stops of the flat plate go transparent under it)
		if not top.Plate:GetAttribute("Painted") then
			top.Plate:SetAttribute("Painted", true)
			require(script.Parent.TavernKit).painted(top.Plate, "wh_target")
		end
	end)
	local glow = Rules.glow(calm())
	local boss = state.bossModifier
	-- left Boss card (the Patron Power tip card is replaced by it on a boss round)
	if spot then
		card.Visible = true
		place(card, spot)
		local parts = Rules.cardParts(spot, rule)
		place(card.Portrait, parts.portrait)
		-- the card names the boss on one line above its rule (the header plate keeps its own large name)
		card.Title.Visible = true; card.Title.Text = name
		card.Title.Position = UDim2.fromOffset(parts.title.x, parts.title.y); card.Title.Size = UDim2.fromOffset(parts.title.w, parts.title.h)
		card.Title.TextSize = math.max(13, math.min(19, parts.title.h - 4)); card.Title.TextWrapped = false
		card.Rule.Position = UDim2.fromOffset(parts.text.x, parts.text.y); card.Rule.Size = UDim2.fromOffset(parts.text.w, parts.text.h)
		card.Rule.TextSize = parts.ruleSize
		card.Rule.Text = rule
		do -- the rule fades out as the ban lands: "Rule banned" fades in over BossRoom.banFade seconds (none in Calm mode)
			local key = banned and (tostring(state.night) .. "-" .. tostring(state.round)) or nil
			if key == nil then
				bannedKey = nil
				card.Rule.TextTransparency = 0
			elseif bannedKey ~= key then
				bannedKey = key
				local fade = require(Engine:WaitForChild("BossRoom")).banFade(calm())
				if fade > 0 then
					card.Rule.TextTransparency = 1
					TweenService:Create(card.Rule, TweenInfo.new(fade), { TextTransparency = 0 }):Play()
				else
					card.Rule.TextTransparency = 0
				end
			end
		end
		if lastBossId ~= (boss and boss.id) then
			lastBossId = boss and boss.id
			local old = card.Portrait:FindFirstChild("ContentArt"); if old then old:Destroy() end
			local artId = boss and boss.id and ContentArt.getImageId("boss_rounds", boss.id) or nil
			local okA, art = pcall(function() return require(script.Parent.PatronPlaque).applyById(card.Portrait, artId, { size = UDim2.fromScale(1, 1), zIndex = 30, cornerRadius = 8 }) end)
			if okA and art then art.ScaleType = Enum.ScaleType.Crop end
			setFace(card.Portrait.Face, okA and art, boss)
		end
		card.Glow.Transparency = 0
	else
		card.Visible = false
	end
	-- the Boss portrait: a separate square beside the Target and score bar, outside the five Patron seats
	local seat = Rules.portraitRect(rects, viewW, viewH)
	if seat then
		seatCard.Visible = true
		place(seatCard, seat)
		seatCard.Title.Text = name
		seatCard.Crown.Visible = false -- the portrait stands in the top strip: no crown above it
		seatCard.Tag.Visible = seat.w >= 64 -- the BOSS tag only where it fits
		seatCard.Title.Visible = false -- portrait and BOSS tag only: the name is on the Boss card
		seatCard.Title.TextScaled = false -- shrink to fit: 6 px side padding, never under 12 px
		do
			local tw, ts = math.max(10, seat.w - 12), math.max(12, math.min(18, math.floor(seat.h * 0.1)))
			local function width(s) local ok, b = pcall(function() return game:GetService("TextService"):GetTextSize(name, s, Enum.Font.GothamBold, Vector2.new(10000, 100)) end); return ok and b.X or 0 end
			while width(ts) > tw and ts > 12 do ts = ts - 1 end
			seatCard.Title.TextSize = ts
			seatCard.Title.TextTruncate = Enum.TextTruncate.AtEnd
		end
		seatCard.Title.Size = UDim2.new(1, 0, 0, math.max(16, math.min(26, math.floor(seat.h * 0.16))))
		seatCard.Tag.Size = UDim2.fromOffset(math.max(34, math.min(52, math.floor(seat.w * 0.4))), math.max(14, math.min(20, math.floor(seat.h * 0.1))))
		if seatBossId ~= (boss and boss.id) then
			seatBossId = boss and boss.id
			local old = seatCard.Art:FindFirstChild("ContentArt"); if old then old:Destroy() end
			local artId = boss and boss.id and ContentArt.getImageId("boss_rounds", boss.id) or nil
			local okA, art = pcall(function() return require(script.Parent.PatronPlaque).applyById(seatCard.Art, artId, { size = UDim2.fromScale(1, 1), zIndex = 30, cornerRadius = 8 }) end)
			if okA and art then art.ScaleType = Enum.ScaleType.Crop end
			setFace(seatCard.Art.Face, okA and art, boss)
		end
		-- No resting glow: the soft rings stay hidden and nothing pulses. The Round Select style hover glow (HoverGlowFX) is the only light.
		seatCard.Glow.Thickness = 1
		stopPulse()
		for i = 1, 3 do seatCard["OuterGlow" .. i].Visible = false end
		if not seatCard:FindFirstChild("HoverGlowScale") then
			seatCard.Active = false -- the invisible 44 px hit frame above it takes the mouse and the tap
			local okG, h = pcall(function() return require(script.Parent.HoverGlowFX).attach(seatCard, { radius = 8, zIndex = 40, manual = true }) end)
			tipGlow = okG and h or nil
		end
		do -- the tiny "i" badge in the portrait's top right corner: it reads as something to hover or tap
			local bd = TipLayout.badge(seat)
			local b = seatCard:FindFirstChild("InfoBadge")
			if not b then
				b = label(seatCard, "InfoBadge", Enum.Font.GothamBold, CREAM, 36)
				b.BackgroundTransparency = 0; b.BackgroundColor3 = Color3.fromRGB(34, 22, 14); b.Text = "i"; b.TextScaled = false
				local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(1, 0); bc.Parent = b
				local bs = Instance.new("UIStroke"); bs.Color = GOLD; bs.Thickness = 1.5; bs.Parent = b
			end
			b.Position = UDim2.fromOffset(bd.x, bd.y); b.Size = UDim2.fromOffset(bd.w, bd.h)
			b.TextSize = math.max(10, bd.h - 6); b.TextColor3 = GOLD
		end
		do -- the tooltip plate and its hit frame
			if not tipGroup or tipGroup.Parent ~= layer then buildTip(layer) end
			local banned = state.bossModifier == nil
			local tips = (state.config and tonumber(state.config.tipsPerRoundWin)) or require(Engine:WaitForChild("RunState")).DefaultConfig.tipsPerRoundWin or 0
			local lines = TipLayout.lines(name, rule, tips * 2, banned) -- a Boss round pays double, like the intro plate says
			local hr, tr = TipLayout.hitRect(seat, viewW, viewH), TipLayout.rect(seat, viewW, viewH, lines)
			tipHit.Visible = true
			place(tipHit, hr)
			place(tipGroup, tr)
			for _, part in ipairs({ "Name", "Rule", "Reward" }) do
				local r, lbl = tr[part:lower()], tipGroup:FindFirstChild("Tip" .. part)
				lbl.Visible = r ~= nil
				if r then place(lbl, r) end
			end
			tipGroup.TipName.Text = lines.name
			tipGroup.TipRule.Text = lines.rule
			tipGroup.TipReward.Text = lines.reward or ""
		end
	else
		seatCard.Visible = false
		hideTip()
	end
	-- top: the name large, the red health bar under it, Night and Round small
	local tp = Rules.topParts(rects)
	top.Visible = true
	top.Position = UDim2.fromOffset(0, 0); top.Size = UDim2.fromOffset(viewW, viewH)
	local nm, bar, night = top.Title, top.Bar, top.Night
	if tp.plate then place(top.Plate, tp.plate); top.Plate.Visible = true else top.Plate.Visible = false end
	if tp.name then place(nm, tp.name); nm.Size = UDim2.fromOffset(tp.name.w, tp.name.h); nm.TextSize = math.max(11, math.min(26, tp.name.h - 2)) end
	nm.Text = name
	nm.Visible = false -- the name is said once, on the Boss card (left); the top plate keeps only the red meter and the Night line
	place(bar, tp.bar)
	local cur, total = Rules.health(state.targetScore, state.roundScore)
	bar.Num.TextSize = math.max(11, math.min(16, tp.bar.h - 3))
	bar.Num.Text = Rules.healthText(cur, total) -- the bar is never empty: it always carries its numbers
	bar.Num.Visible = true
	local want = Rules.fraction(cur, total)
	if calm() or lastFill == nil then
		bar.Fill.Size = UDim2.new(want, -8 * want, 1, -8)
	elseif lastFill ~= want then
		TweenService:Create(bar.Fill, TweenInfo.new(Rules.TWEEN_SECONDS), { Size = UDim2.new(want, -8 * want, 1, -8) }):Play()
	end
	lastFill = want
	local handName = false
	pcall(function() local g = top:FindFirstAncestorWhichIsA("ScreenGui"); handName = g ~= nil and g:GetAttribute("HandNameShown") == true end)
	if tp.night and not handName then
		night.Visible = true
		place(night, tp.night)
		night.Position = night.Position + UDim2.fromOffset(0, 3) -- breathing room under the bar
		night.TextSize = 15 -- a plate and 15 px: the line sat bare on the busy table and the Patron art
		night.BackgroundColor3, night.BackgroundTransparency = Color3.fromRGB(26, 18, 12), 0.18
		night.TextColor3 = Color3.fromRGB(240, 225, 190)
		night.Size = UDim2.fromOffset(tp.night.w, math.max(22, tp.night.h))
		if not night:FindFirstChildOfClass("UICorner") then local nc = Instance.new("UICorner"); nc.CornerRadius = UDim.new(0, 6); nc.Parent = night end
		night.Text = string.format("Night %d, Round %d", math.floor(state.night or 1), math.floor(state.round or 1))
	else
		night.Visible = false
	end
	applySeatGlow()
end

return M
