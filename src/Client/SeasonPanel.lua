--[[
	Client/SeasonPanel.lua
	TAVERN SEASON (Engine/SeasonTrack.lua): the 30 day reward ladder, opened from the Season tile on the main menu.
	Art first: a painted horizontal track of 30 tier tiles (card back art, title art or a coin for Tips), a wood banner
	with the season name, days left as a number beside a clock, a progress bar to the next tier and a Claim All button.
	Reached tiles glow and can be tapped to claim; claimed tiles show a check; locked tiles are dimmed (never black).
	Display only: the server owns XP, the season window and the claims (remote ClaimSeason, a tier number or "all").
	Reads state.season (SeasonTrack.view). Refreshes on every StateUpdated while open.

	init(deps): { screenGui, openButton, polishPanel, polishButton, roundCorner, addSoftShadow, playClickSfx, addTooltip,
	              popIn, popOut, addButtonHoverScale, getLatestState, StateUpdatedRemote }
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SeasonPanel = {}

function SeasonPanel.init(deps)
	local OverlayManager = require(script.Parent.OverlayManager)
	local ArtIcon = require(script.Parent.ArtIcon)
	local SeasonTrack = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SeasonTrack"))
	local SeasonLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SeasonLayout")) -- the phone page numbers (tested)
	local ClaimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimSeason")

	local INK = Color3.fromRGB(60, 40, 22)
	local CREAM = Color3.fromRGB(250, 235, 200)
	local GOLD = Color3.fromRGB(222, 182, 104)
	local WOOD = Color3.fromRGB(86, 58, 34)
	local PARCH = Color3.fromRGB(222, 198, 150)
	local GREEN = Color3.fromRGB(50, 104, 54) -- cream words at 5:1
	local MARK_INK = Color3.fromRGB(110, 70, 10) -- Now, Next and Premium words on parchment: 5 to 1 or better (the old brass was 3.7)
	local CHECK_GREEN = Color3.fromRGB(22, 78, 32) -- a claimed check mark on the pale green tile: 5 to 1
	local PREM_LOCKED = Color3.fromRGB(92, 66, 42) -- a locked Premium cell: dark wood, cream words read at 7 to 1
	local TILE_W, TILE_H = SeasonTrack.TILE_W, 170 -- 128 px tiles, 12 px gaps: ten full tiles in the track
	local TILE_GAP = SeasonTrack.TILE_GAP
	local STEP = TILE_W + TILE_GAP -- the track snaps to whole tiles
	local PREMIUM_H = 118 -- the premium row under each tier (only when the season has one)
	local trackH = TILE_H + PREMIUM_H + 26

	-- heavy dark outline and pill chips for text over art (Client/LabelOutline, numbers in Engine/StoreStyle); a missing module leaves the plain look
	local function outline(l, opts) pcall(function() require(script.Parent.LabelOutline).apply(l, opts) end) end
	local function pill(parent, text, fill, rect, z)
		local ok, p = pcall(function() return require(script.Parent.LabelOutline).pill(parent, text, fill, rect, z) end)
		return ok and p or nil
	end

	local function label(parent, props)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamBold
		l.TextColor3 = INK
		l.TextTransparency = 0
		l.TextStrokeTransparency = 1
		l.TextSize = 16
		l.ZIndex = 43
		for k, v in pairs(props) do
			l[k] = v
		end
		l.Parent = parent
		return l
	end

	local backdrop = Instance.new("Frame")
	backdrop.Name = "SeasonBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.4
	backdrop.Visible = false
	backdrop.Active = true -- the dark area sinks clicks too: nothing reaches the game behind
	backdrop.ZIndex = 40
	backdrop.Parent = deps.screenGui

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Size = UDim2.new(0.86, 0, 0, 520) -- sized to its content (track 314 + header 104 + footer and Close)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	panel.ZIndex = 41
	panel.Active = true -- the panel body sinks clicks: nothing reaches the game behind
	panel.Parent = backdrop
	deps.polishPanel(panel, 16, "parchment")
	require(script.Parent.TitleBand).attach(panel)
	deps.addSoftShadow(panel, 18)
	local panelScale = Instance.new("UIScale") -- short screens scale the whole panel (SeasonTrack.fit), never below 0.8
	panelScale.Parent = panel
	local room = require(script.Parent.StrongboxRoom).attach(backdrop, panel, "season", { centered = true }) -- the painted banner hall (art strongbox_scenes); no art keeps the plain panel

	-- wood banner: season name, days left (number + clock)
	local banner = Instance.new("Frame")
	banner.Size = UDim2.new(1, -30, 0, 46)
	banner.Position = UDim2.fromOffset(15, 10)
	banner.BackgroundColor3 = WOOD
	banner.BorderSizePixel = 0
	banner.ZIndex = 42
	banner.Parent = panel
	deps.roundCorner(banner, 8)
	local bannerStroke = Instance.new("UIStroke")
	bannerStroke.Color = GOLD
	bannerStroke.Thickness = 2
	bannerStroke.Parent = banner
	-- painted season banner (ContentArt "seasons", SeasonTrack bannerKey) behind the text; wood stays as the fallback
	local bannerArt = Instance.new("Frame")
	bannerArt.Name = "SeasonBannerArt"
	bannerArt.Size = UDim2.fromScale(1, 1)
	bannerArt.BackgroundTransparency = 1
	bannerArt.ClipsDescendants = true
	bannerArt.ZIndex = 42
	bannerArt.Parent = banner
	deps.roundCorner(bannerArt, 8)
	local bannerScrim = Instance.new("Frame")
	bannerScrim.Name = "SeasonBannerScrim"
	bannerScrim.Size = UDim2.fromScale(1, 1)
	bannerScrim.BackgroundColor3 = Color3.fromRGB(20, 12, 6)
	bannerScrim.BackgroundTransparency = 1
	bannerScrim.BorderSizePixel = 0
	bannerScrim.ZIndex = 43
	bannerScrim.Visible = false
	bannerScrim.Parent = bannerArt
	local bannerKeyShown
	local function setBanner(key)
		if key == bannerKeyShown then return end
		bannerKeyShown = key
		for _, c in ipairs(bannerArt:GetChildren()) do
			if c:IsA("ImageLabel") then c:Destroy() end
		end
		bannerScrim.Visible = false
		if not key then return end
		local img = ArtIcon.apply(bannerArt, "seasons", key, nil, { zIndex = 42, cornerRadius = 8 })
		if img then
			img.ScaleType = Enum.ScaleType.Crop
			bannerScrim.BackgroundTransparency = 0.45
			bannerScrim.Visible = true
		end
	end
	local nameLabel = label(banner, {
		Size = UDim2.new(1, -220, 1, 0), Position = UDim2.fromOffset(14, 0), TextSize = 22, TextColor3 = CREAM,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "Tavern Season",
	})
	local daysLabel = label(banner, {
		Size = UDim2.fromOffset(132, 46), Position = UDim2.new(1, -204, 0, 0), TextSize = 20, TextColor3 = GOLD,
		TextXAlignment = Enum.TextXAlignment.Right, Text = "",
	})
	outline(nameLabel)
	outline(daysLabel)

	-- progress bar to the next tier
	local barBack = Instance.new("Frame")
	barBack.Size = UDim2.new(1, -440, 0, 24) -- vertically centred on the 44 px buttons
	barBack.Position = UDim2.fromOffset(15, 66)
	barBack.BackgroundColor3 = Color3.fromRGB(120, 96, 66)
	barBack.BorderSizePixel = 0
	barBack.ZIndex = 42
	barBack.Parent = panel
	deps.roundCorner(barBack, 12)
	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = GOLD
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 43
	barFill.Parent = barBack
	deps.roundCorner(barFill, 12)
	-- cream 16 px text on a dark strip (35 percent see-through) so it reads on both the gold fill and the brown track
	local barText = label(barBack, {
		Size = UDim2.fromScale(1, 1), ZIndex = 44, TextSize = 16, TextColor3 = CREAM, Text = "",
		BackgroundTransparency = 0.35, BackgroundColor3 = Color3.fromRGB(30, 20, 12),
	})
	deps.roundCorner(barText, 12)
	outline(barText, { thickness = 2 })

	local claimAll = Instance.new("TextButton")
	claimAll.Size = UDim2.fromOffset(190, SeasonTrack.BUTTON_H)
	claimAll.AnchorPoint = Vector2.new(1, 0)
	claimAll.Position = UDim2.new(1, -15, 0, 56)
	claimAll.Font = Enum.Font.GothamBold
	claimAll.TextSize = 16
	claimAll.TextColor3 = CREAM
	claimAll.BackgroundColor3 = GREEN
	claimAll.Text = "Claim All"
	claimAll.ZIndex = 43
	claimAll.Parent = panel
	deps.polishButton(claimAll, 8)
	deps.addButtonHoverScale(claimAll)
	claimAll.TextStrokeTransparency = 1 -- clean cream words on the plate; the heavy outline looked muddy on green
	pcall(function() require(script.Parent.TavernKit).setPlateButton(claimAll, "primary") end) -- the equipped Card Set's green plate; classic keeps its flat green

	-- the horizontal track
	local track = Instance.new("ScrollingFrame")
	track.Name = "SeasonTrack"
	track.Size = UDim2.new(1, -30, 0, trackH)
	track.Position = UDim2.new(0.5, 0, 0, 104)
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.ScrollingDirection = Enum.ScrollingDirection.X
	track.ScrollBarThickness = 10
	track.ScrollBarImageColor3 = GOLD
	track.ScrollBarImageTransparency = 0
	track.AutomaticCanvasSize = Enum.AutomaticSize.X
	track.CanvasSize = UDim2.new()
	track.ZIndex = 41
	track.Parent = panel
	local trackLayout = Instance.new("UIListLayout")
	trackLayout.FillDirection = Enum.FillDirection.Horizontal
	trackLayout.SortOrder = Enum.SortOrder.LayoutOrder
	trackLayout.Padding = UDim.new(0, TILE_GAP)
	trackLayout.Parent = track
	-- phone page (Engine/SeasonLayout): one vertical scroller holds the bar, the plates, the tiles and the footer; hidden on the wide panel
	local phoneScroll = Instance.new("ScrollingFrame")
	phoneScroll.Name = "SeasonPhoneScroll"
	phoneScroll.BackgroundTransparency = 1
	phoneScroll.BorderSizePixel = 0
	phoneScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	phoneScroll.ScrollBarThickness = 8
	phoneScroll.ScrollBarImageColor3 = GOLD
	phoneScroll.ScrollBarImageTransparency = 0
	phoneScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	phoneScroll.CanvasSize = UDim2.new()
	phoneScroll.ClipsDescendants = true
	phoneScroll.Active = true
	phoneScroll.ZIndex = 41
	phoneScroll.Visible = false
	phoneScroll.Parent = panel
	local trackCap = Instance.new("UISizeConstraint") -- never wider than ten whole tiles, so no half tile shows at the edge
	trackCap.MaxSize = Vector2.new(SeasonTrack.TILES_VISIBLE * TILE_W + (SeasonTrack.TILES_VISIBLE - 1) * TILE_GAP, 10000)
	trackCap.Parent = track
	-- soft edge shades (plain frames, no gradient) tell the player there is more to scroll
	local function edgeShade(name, left)
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = UDim2.new(0, 14, 0, trackH - 12)
		f.AnchorPoint = Vector2.new(left and 0 or 1, 0)
		f.Position = UDim2.new(left and 0 or 1, 0, 0, 0)
		f.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
		f.BackgroundTransparency = 0.7
		f.BorderSizePixel = 0
		f.ZIndex = 52
		f.Visible = false
		f.Parent = panel
		return f
	end
	local shadeL, shadeR = edgeShade("TrackShadeL", true), edgeShade("TrackShadeR", false)
	local function placeShades()
		if panel:GetAttribute("SeasonPhone") then shadeL.Visible, shadeR.Visible = false, false return end -- the phone page scrolls up and down, no side shades
		local ax, aw = track.AbsolutePosition.X - panel.AbsolutePosition.X, track.AbsoluteSize.X
		shadeL.Position = UDim2.fromOffset(ax, 104)
		shadeR.Position = UDim2.fromOffset(ax + aw, 104)
		local maxX = math.max(0, track.AbsoluteCanvasSize.X - track.AbsoluteWindowSize.X)
		shadeL.Visible = track.CanvasPosition.X > 2
		shadeR.Visible = track.CanvasPosition.X < maxX - 2
	end
	-- snap to whole tiles once scrolling settles (no tween, so Calm mode needs nothing extra)
	local snapToken = 0
	track:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		placeShades()
		snapToken = snapToken + 1
		local mine = snapToken
		task.delay(0.2, function()
			if mine ~= snapToken or not track.Parent then return end
			local x = track.CanvasPosition.X
			local snapped = math.floor(x / STEP + 0.5) * STEP
			if math.abs(snapped - x) > 1 then track.CanvasPosition = Vector2.new(snapped, 0) end
		end)
	end)

	local PREMIUM_FILL = Color3.fromRGB(120, 82, 32) -- the Kit word is cream: a deep gold-brown plate holds it at 6:1 (the old light gold gave 1.9:1)
	local premiumButton = Instance.new("TextButton")
	premiumButton.Size = UDim2.fromOffset(200, SeasonTrack.BUTTON_H)
	premiumButton.AnchorPoint = Vector2.new(1, 0)
	premiumButton.Position = UDim2.new(1, -215, 0, 56)
	premiumButton.Font = Enum.Font.GothamBold
	premiumButton.TextSize = 16
	premiumButton.TextColor3 = CREAM
	premiumButton.BackgroundColor3 = PREMIUM_FILL
	premiumButton.Text = "Premium"
	premiumButton.ZIndex = 43
	premiumButton.Visible = false
	premiumButton.Parent = panel
	deps.polishButton(premiumButton, 8)
	deps.addButtonHoverScale(premiumButton)
	premiumButton.TextStrokeTransparency = 1 -- clean cream words, no outline
	local premiumItemId = nil

	local footer = label(panel, {
		Size = UDim2.new(1, -30, 0, 22), Position = UDim2.new(0, 15, 1, -78), Font = Enum.Font.GothamMedium, TextColor3 = CREAM, TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "Earn season XP the way you earn Tavern Rank XP. Unclaimed rewards end with the season.",
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(110, 34)
	closeButton.AnchorPoint = Vector2.new(0.5, 1)
	closeButton.Position = UDim2.new(0.5, 0, 1, -10)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 16
	closeButton.TextColor3 = CREAM
	closeButton.BackgroundColor3 = Color3.fromRGB(70, 55, 40)
	closeButton.Text = "Close"
	closeButton.ZIndex = 43
	closeButton.Parent = panel
	deps.polishButton(closeButton, 8)
	deps.addButtonHoverScale(closeButton)

	local function clearTrack()
		for _, child in ipairs(track:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in ipairs(phoneScroll:GetChildren()) do
			if child:IsA("GuiObject") and child.Name:sub(1, 5) == "Tier_" then child:Destroy() end
		end
	end

	-- art category and key of a reward, and its emoji fallback (shared resolver: no reward kind falls back to the X box)
	local RewardArt = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RewardArt"))
	local function rewardArt(reward)
		if type(reward) == "table" and reward.kind == "tips" then
			local _, _, emoji = RewardArt.resolve(reward)
			local category, key = SeasonTrack.tipsArt(reward.amount) -- small pouch, purse, big pouch or chest by size
			return category, key, emoji
		end
		return RewardArt.resolve(reward)
	end

	-- Tapping a tile opens the small reward preview (Engine/SeasonPreview words and sizes, Client/SeasonPreviewView); its Claim plate
	-- sends the same ClaimSeason remote the tile used to. Built on first tap.
	local shownView -- the season view the tiles were last drawn from
	local previewView
	local function openPreview(row)
		if not previewView then
			previewView = require(script.Parent.SeasonPreviewView).init({
				screenGui = deps.screenGui, polishPanel = deps.polishPanel, polishButton = deps.polishButton, playClickSfx = deps.playClickSfx,
				rewardArt = rewardArt,
				onClaim = function(tier)
					pcall(function() require(script.Parent.Cue).play("reward_claim") end)
					ClaimRemote:FireServer(tier) -- the server checks the tier is reached and unclaimed
				end,
			})
		end
		previewView.show(row, shownView)
	end

	local function premiumSection(t, row, prevRow)
		local prem = row.premium
		if not prem then return end
		local box = Instance.new("Frame")
		box.Name = "Premium"
		box.Position = UDim2.fromOffset(4, TILE_H + 4)
		box.Size = UDim2.fromOffset(TILE_W - 8, PREMIUM_H - 6)
		box.BackgroundColor3 = prem.claimed and Color3.fromRGB(176, 190, 140) or (prem.locked and PREM_LOCKED or Color3.fromRGB(235, 214, 160))
		box.BorderSizePixel = 0
		box.ZIndex = 43
		box.Parent = t
		deps.roundCorner(box, 8)
		local stroke = Instance.new("UIStroke")
		stroke.Color = require(script.Parent.TavernKit).ringColor(GOLD) -- locked and claimed premium cells keep their dim and green fills, the ring takes the set accent
		stroke.Thickness = 2
		stroke.Parent = box
		label(box, { Size = UDim2.new(1, -30, 0, 18), Position = UDim2.fromOffset(0, 1), TextSize = 16, TextColor3 = prem.locked and GOLD or MARK_INK, Text = "Premium" })
		local category, key, emoji = rewardArt(prem.reward)
		local well = Instance.new("Frame")
		well.Size = UDim2.fromOffset(40, 40) -- a locked reward reads at a glance, so the icon is a little larger
		well.Position = UDim2.fromOffset(math.floor((TILE_W - 8 - 40) / 2), 18)
		well.BackgroundColor3 = WOOD
		well.BorderSizePixel = 0
		well.ZIndex = 44
		well.Parent = box
		deps.roundCorner(well, 8)
		local glyph = label(well, { Size = UDim2.fromScale(1, 1), TextSize = 22, TextColor3 = CREAM, Text = emoji, ZIndex = 45 })
		if category then
			pcall(ArtIcon.apply, well, category, key, glyph, { cornerRadius = 8, zIndex = 46, dim = prem.locked })
		end
		if prem.locked then glyph.TextTransparency = 0.35 end -- dimmed, never black
		label(box, { Size = UDim2.new(1, -4, 0, 34), Position = UDim2.fromOffset(2, 60), TextSize = SeasonTrack.nameSize(prem.short), TextWrapped = true, Font = Enum.Font.GothamMedium, TextColor3 = prem.locked and CREAM or INK,
			Text = (prem.locked or SeasonTrack.premiumLabelShown(prevRow and prevRow.premium and prevRow.premium.short, prem.short)) and prem.short or "" }) -- a locked cell always names its reward (four Season Stamps in a row were blank after the first)
		if prem.claimed then
			label(box, { Size = UDim2.fromOffset(24, 24), Position = UDim2.new(1, -26, 0, 0), TextSize = 18, TextColor3 = CHECK_GREEN, Text = "✔", ZIndex = 48 })
		elseif prem.locked then
			label(box, { Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -30, 0, 0), TextSize = 20, Text = "🔒", ZIndex = 48 })
			label(box, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -18), TextSize = 16, TextColor3 = CREAM, Text = "Premium only", ZIndex = 48 })
		end
		local claimBox = Instance.new("TextButton")
		claimBox.Size = UDim2.fromScale(1, 1)
		claimBox.BackgroundTransparency = 1
		claimBox.Text = ""
		claimBox.ZIndex = 49
		claimBox.Parent = box
		claimBox.MouseButton1Click:Connect(function()
			if row.reached and not prem.locked and not prem.claimed then
				deps.playClickSfx()
				pcall(function() require(script.Parent.Cue).play("reward_claim") end)
				pcall(function() require(script.Parent.ClaimGlow).glow(claimBox) end)
				ClaimRemote:FireServer(row.tier, true)
			end
		end)
	end

	local state_tier -- the player's current tier, set by refresh before the tiles are built
	local state_next -- the first unclaimed tier number, gets a gold ring and a Next tag
	-- The equipped Card Set's paper tile style (CosmeticSets.popupStyleOf, dark ink 7:1); nil on classic so parchment stays as painted.
	local function setPaper()
		local paper
		pcall(function()
			local CS = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("CosmeticSets"))
			local s = CS.popupStyleOf(require(script.Parent.TavernKit).plateSetId())
			paper = s and s.paper
		end)
		return paper
	end
	local function rgbOf(t) return Color3.fromRGB(t[1], t[2], t[3]) end

	local phoneSlots -- the tile rects of the phone page while it is on (SeasonLayout.phone(...).tiles), nil on the wide panel
	local function tile(row, prevRow, hasPremium)
		local paper = setPaper()
		local t = Instance.new("TextButton")
		t.Name = "Tier_" .. row.tier
		t.LayoutOrder = row.tier
		t.Size = UDim2.fromOffset(TILE_W, TILE_H)
		t.AutoButtonColor = false
		t.Text = ""
		t.BackgroundColor3 = row.claimed and Color3.fromRGB(176, 190, 140) or (paper and rgbOf(paper.top) or PARCH)
		t.BorderSizePixel = 0
		t.ZIndex = 42
		if phoneSlots and phoneSlots[row.tier] then
			t.Position = UDim2.fromOffset(phoneSlots[row.tier].x, phoneSlots[row.tier].y)
			t.Parent = phoneScroll
		else
			t.Parent = track
		end
		deps.roundCorner(t, 10)
		local stroke = Instance.new("UIStroke")
		local Kit = require(script.Parent.TavernKit)
		local ringGold = Kit.ringColor(GOLD) -- the equipped Card Set's accent for the claim glow and the current tier ring; classic keeps gold
		stroke.Color = (row.reached and not row.claimed) and ringGold or (paper and rgbOf(paper.edge) or INK)
		stroke.Thickness = (row.reached and not row.claimed) and 3 or 1.5
		local isNow = state_tier ~= nil and row.tier == state_tier
		if isNow then
			stroke.Color = Kit.ringColor(Color3.fromRGB(255, 214, 90))
			stroke.Thickness = 4
			t.BackgroundColor3 = paper and rgbOf(paper.top):Lerp(Color3.fromRGB(255, 255, 255), 0.35) or Color3.fromRGB(240, 222, 170)
		end
		local isNext = state_next ~= nil and row.tier == state_next and not isNow
		if isNext and not row.reached then
			stroke.Color = ringGold
			stroke.Thickness = 3
		end
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = t

		local markInk = (paper and not row.claimed) and rgbOf(paper.ink) or MARK_INK
		label(t, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 4), TextSize = 17, Text = tostring(row.tier), TextColor3 = (paper and not row.claimed) and rgbOf(paper.ink) or INK })
		if isNow then
			label(t, { Size = UDim2.fromOffset(44, 20), Position = UDim2.fromOffset(4, 5), TextSize = 16, TextColor3 = markInk, Text = "Now", ZIndex = 47 })
		end
		if isNext then
			label(t, { Size = UDim2.fromOffset(44, 20), Position = UDim2.fromOffset(4, isNow and 25 or 5), TextSize = 16, TextColor3 = markInk, Text = "Next", ZIndex = 47 })
		end
		local well = Instance.new("Frame")
		well.Size = UDim2.fromOffset(80, 80)
		well.Position = UDim2.fromOffset(math.floor((TILE_W - 80) / 2), 28)
		well.BackgroundColor3 = WOOD
		well.BorderSizePixel = 0
		well.ZIndex = 43
		well.Parent = t
		deps.roundCorner(well, 10)
		local category, key, emoji = rewardArt(row.reward)
		local glyph = label(well, { Size = UDim2.fromScale(1, 1), TextSize = 34, TextColor3 = CREAM, Text = emoji, ZIndex = 44 })
		if category then
			pcall(ArtIcon.apply, well, category, key, glyph, { cornerRadius = 10, zIndex = 45, dim = not row.reached })
		end
		if not row.reached then
			glyph.TextTransparency = 0.35 -- dimmed, never black
		end
		label(t, { -- the reward's own name, 16 px, two lines at most (SeasonTrack.NAME_*); the icon above says what kind it is
			Size = UDim2.fromOffset(SeasonTrack.NAME_W, 38), Position = UDim2.fromOffset(3, 112), TextSize = SeasonTrack.nameSize(row.short or row.text or ""), TextWrapped = true,
			Font = Enum.Font.GothamMedium, Text = row.short or row.text or "",
		})
		local amount = type(row.reward) == "table" and row.reward.amount or nil
		if type(amount) == "number" and amount > 1 then -- reward chip: the count badge on the icon's corner
			pill(t, "x" .. tostring(amount), { 124, 80, 22 }, { x = math.floor((TILE_W - 80) / 2) + 80 - 54, y = 28 + 80 - 22, w = 58, h = 24 }, 48)
		end
		if row.claimed then
			label(t, { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -32, 0, 2), TextSize = 22, TextColor3 = CHECK_GREEN, Text = "✔", ZIndex = 47 })
		elseif not row.reached then
			label(t, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, TILE_H - 20), TextSize = 16, Font = Enum.Font.Gotham, Text = row.need .. " XP" })
		end
		t.Size = UDim2.fromOffset(TILE_W, TILE_H + (hasPremium and PREMIUM_H or 0))
		if hasPremium then premiumSection(t, row, prevRow) end
		t.MouseButton1Click:Connect(function()
			deps.playClickSfx() -- the one cue for opening the preview (the popup itself stays silent on open)
			openPreview(row)
		end)
		deps.addTooltip(t, (row.text or "") .. (row.claimed and " (claimed)" or row.reached and " (tap to see and claim)" or (" at " .. row.need .. " season XP")))
	end

	local LBText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("LeaderboardText"))

	-- Phone page (Engine/SeasonLayout): when the wide panel would have to shrink, the panel is a full width page at scale 1 below the tab strip: the
	-- banner and the round X stay put, everything else scrolls in phoneScroll. Nothing here tweens (Calm and Reduce motion are the same).
	local wasPhone = false
	local function toWide()
		wasPhone = false
		panel:SetAttribute("SeasonPhone", nil)
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.new(0.5, 0, 0.5, require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PanelLayout")).STRIP_NUDGE) -- below the strip, as PanelTabs left it
		panel:SetAttribute("TabShifted", true)
		banner.AnchorPoint = Vector2.new(0, 0)
		banner.Position, banner.Size = UDim2.fromOffset(15, 10), UDim2.new(1, -30, 0, 46)
		nameLabel.Position, nameLabel.Size, nameLabel.TextSize = UDim2.fromOffset(14, 0), UDim2.new(1, -220, 1, 0), 22
		nameLabel.TextTruncate = Enum.TextTruncate.None
		daysLabel.Position, daysLabel.Size, daysLabel.TextSize = UDim2.new(1, -204, 0, 0), UDim2.fromOffset(132, 46), 20
		daysLabel.TextXAlignment = Enum.TextXAlignment.Right
		phoneScroll.Visible, track.Visible = false, true
		barBack.Parent, claimAll.Parent, premiumButton.Parent, footer.Parent = panel, panel, panel, panel
		barBack.Size, barBack.Position = UDim2.new(1, -440, 0, 24), UDim2.fromOffset(15, 66)
		claimAll.AnchorPoint, premiumButton.AnchorPoint = Vector2.new(1, 0), Vector2.new(1, 0)
		claimAll.Position, premiumButton.Position = UDim2.new(1, -15, 0, 56), UDim2.new(1, -215, 0, 56)
		footer.Size, footer.Position = UDim2.new(1, -30, 0, 22), UDim2.new(0, 15, 1, -78)
		footer.TextWrapped, footer.TextYAlignment = false, Enum.TextYAlignment.Center
	end
	-- returns the phone layout (and puts the panel in it) or nil for the wide panel (which is put back first when it was the phone page)
	local function setLayout(hasPremium, nTiers)
		local size = deps.screenGui.AbsoluteSize
		local W, H = math.max(1, size.X), math.max(1, size.Y)
		if not SeasonLayout.isPhone(W, H, hasPremium) then
			phoneSlots = nil
			if wasPhone then toWide() end
			return nil
		end
		local L = SeasonLayout.phone(W, H, hasPremium, nTiers)
		wasPhone = true
		phoneSlots = L.tiles
		panel:SetAttribute("SeasonPhone", true)
		panelScale.Scale = 1 -- no word is ever shrunk
		panel.AnchorPoint = Vector2.new(0, 0)
		panel.Position = UDim2.fromOffset(L.panel.x, L.panel.y)
		panel.Size = UDim2.fromOffset(L.panel.w, L.panel.h)
		banner.AnchorPoint = Vector2.new(0, 0)
		banner.Position, banner.Size = UDim2.fromOffset(L.banner.x, L.banner.y), UDim2.fromOffset(L.banner.w, L.banner.h)
		nameLabel.Position, nameLabel.Size, nameLabel.TextSize = UDim2.fromOffset(L.nameRect.x, L.nameRect.y), UDim2.fromOffset(L.nameRect.w, L.nameRect.h), L.nameRect.size
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		daysLabel.Position, daysLabel.Size, daysLabel.TextSize = UDim2.fromOffset(L.daysRect.x, L.daysRect.y), UDim2.fromOffset(L.daysRect.w, L.daysRect.h), L.daysRect.size
		daysLabel.TextXAlignment = Enum.TextXAlignment.Left
		phoneScroll.Visible, track.Visible = true, false
		shadeL.Visible, shadeR.Visible = false, false
		phoneScroll.Position, phoneScroll.Size = UDim2.fromOffset(L.scroll.x, L.scroll.y), UDim2.fromOffset(L.scroll.w, L.scroll.h)
		phoneScroll.CanvasSize = UDim2.fromOffset(0, L.canvasH)
		barBack.Parent, claimAll.Parent, premiumButton.Parent, footer.Parent = phoneScroll, phoneScroll, phoneScroll, phoneScroll
		barBack.Position, barBack.Size = UDim2.fromOffset(L.bar.x, L.bar.y), UDim2.fromOffset(L.bar.w, L.bar.h)
		claimAll.AnchorPoint, premiumButton.AnchorPoint = Vector2.new(0, 0), Vector2.new(0, 0)
		claimAll.Position, claimAll.Size = UDim2.fromOffset(L.claim.x, L.claim.y), UDim2.fromOffset(L.claim.w, L.claim.h)
		premiumButton.Position, premiumButton.Size = UDim2.fromOffset(L.premium.x, L.premium.y), UDim2.fromOffset(L.premium.w, L.premium.h)
		footer.Position, footer.Size = UDim2.fromOffset(L.footer.x, L.footer.y), UDim2.fromOffset(L.footer.w, L.footer.h)
		footer.TextWrapped, footer.TextYAlignment = true, Enum.TextYAlignment.Top
		return L
	end
	local function refresh()
		local state = deps.getLatestState and deps.getLatestState() or nil
		local view = state and state.season
		clearTrack()
		if not view then
			setBanner(nil)
			nameLabel.Text = "Tavern Season"
			daysLabel.Text = ""
			barText.Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("EmptyStates")).screenLine("season")
			footer.Text = ""
			barFill.Size = UDim2.fromScale(0, 1)
			claimAll.Visible = false
			setLayout(false, 0)
			return
		end
		if view.upcoming then
			setBanner(view.bannerKey)
			nameLabel.Text = view.name
			daysLabel.Text = "Starts in " .. tostring(view.startsIn) .. "d"
			barText.Text = "A new season is coming soon. Get ready!"
			barFill.Size = UDim2.fromScale(0, 1)
			claimAll.Visible = false
			setLayout(false, 0)
			return
		end
		setBanner(view.bannerKey)
		nameLabel.Text = view.name
		daysLabel.Text = "🕒 " .. tostring(view.daysLeft) .. "d left"
		claimAll.Visible = true
		premiumItemId = view.premium and view.premium.itemId or nil
		premiumButton.Visible = view.premium ~= nil
		if view.premium then
			local store = state.seasonStore
			local row2
			for _, item in ipairs(store and store.items or {}) do
				if item.id == premiumItemId then row2 = item end
			end
			if view.premium.owned then
				premiumButton.Text = "Premium owned"
				premiumButton.BackgroundColor3 = Color3.fromRGB(62, 100, 56) -- cream word at 6:1
			else
				local price = row2 and require(script.Parent.StorePanel).priceText(row2) or "Coming soon"
				premiumButton.Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("StoreStyle")).buyText("Get Premium", price) -- the real price rides on the plate
				premiumButton.BackgroundColor3 = PREMIUM_FILL
				deps.addTooltip(premiumButton, "Premium row: " .. table.concat(view.premium.perks or {}, ", ") .. ". " .. price .. ". Looks only, never changes your score.")
			end
		end
		claimAll.Text = view.claimable > 0 and ("Claim All (" .. view.claimable .. ")") or "Claim All"
		claimAll.AutoButtonColor = view.claimable > 0
		claimAll.BackgroundColor3 = view.claimable > 0 and GREEN or Color3.fromRGB(110, 100, 86)
		if view.maxed then
			barFill.Size = UDim2.fromScale(1, 1)
			barText.Text = "All 30 tiers reached!"
		else
			barFill.Size = UDim2.fromScale(math.clamp(view.into / math.max(1, view.xpPerTier), 0, 1), 1)
			barText.Text = "Tier " .. LBText.fmt(view.tier) .. ": " .. LBText.fmt(view.into) .. " / " .. LBText.fmt(view.xpPerTier) .. " XP" -- short enough for a narrow bar: the longer line ran under Get Premium
		barText.TextTruncate = Enum.TextTruncate.AtEnd
		end
		shownView = view
		local hasPremium = view.premium ~= nil
		state_tier = (not view.maxed) and view.tier or nil
		local nextRow = SeasonTrack.nextTier(view)
		state_next = nextRow and nextRow.tier or nil
		footer.Text = SeasonTrack.nextLine(view)
		local phoneL = setLayout(hasPremium, #view.tiers) -- before the tiles, so each one is placed in its phone slot
		for i, row in ipairs(view.tiers) do
			tile(row, view.tiers[i - 1], hasPremium)
		end
		if phoneL then
			room.fill(true) -- the painted hall behind the phone page, which has placed its own panel
			-- bring the row of the first tile that still needs attention into view (no tween)
			local focus = math.max(0, math.min(view.tier, 30) - 2)
			local row = math.floor(focus / phoneL.cols)
			phoneScroll.CanvasPosition = Vector2.new(0, math.max(0, math.min(phoneL.gridTop + row * (phoneL.tileH + TILE_GAP) - 8, phoneL.canvasH - phoneL.scroll.h)))
			return
		end
		-- the panel is exactly as tall as its content: no empty parchment under the track when the season has no Premium row
		local viewSize = deps.screenGui.AbsoluteSize
		local fit = SeasonTrack.fit(math.max(1, viewSize.X), math.max(1, viewSize.Y), hasPremium)
		trackH = fit.trackH
		trackCap.MaxSize = Vector2.new(fit.trackW, 10000)
		track.Size = UDim2.new(1, -30, 0, trackH)
		panel.Size = UDim2.fromOffset(fit.panelW, fit.panelH)
		panelScale.Scale = fit.scale
		-- on the painted hall the page keeps its own size and centres on the long reward table; the season name hangs as a banner plaque, not a full width bar
		local onTable = room.fit(viewSize.X, viewSize.Y, { w = fit.shownW, h = fit.shownH })
		banner.AnchorPoint = onTable and Vector2.new(0.5, 0) or Vector2.new(0, 0)
		banner.Position = onTable and UDim2.new(0.5, 0, 0, 10) or UDim2.fromOffset(15, 10)
		banner.Size = onTable and UDim2.fromOffset(math.min(520, fit.panelW - 30), 46) or UDim2.new(1, -30, 0, 46)
		local bh = SeasonTrack.touchH(fit.scale) -- stays 44 px on screen when a short screen shrinks the panel
		local by = SeasonTrack.buttonTop(bh)
		claimAll.Size = UDim2.fromOffset(190, bh)
		claimAll.Position = UDim2.new(1, -15, 0, by)
		premiumButton.Size = UDim2.fromOffset(200, bh)
		premiumButton.Position = UDim2.new(1, -215, 0, by)
		shadeL.Size = UDim2.new(0, 14, 0, trackH - 12)
		shadeR.Size = shadeL.Size
		-- bring the first tile that still needs attention into view
		local focus = math.max(0, math.min(view.tier, 30) - 2)
		track.CanvasPosition = Vector2.new(focus * STEP, 0)
		task.defer(placeShades)
	end

	premiumButton.MouseButton1Click:Connect(function()
		local state = deps.getLatestState and deps.getLatestState() or nil
		if premiumItemId and state and state.season and state.season.premium and not state.season.premium.owned then
			deps.playClickSfx()
			ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("StorePurchase"):FireServer(premiumItemId) -- the server validates the season and ownership
		end
	end)

	claimAll.MouseButton1Click:Connect(function()
		local state = deps.getLatestState and deps.getLatestState() or nil
		if state and state.season and (state.season.claimable or 0) > 0 then
			deps.playClickSfx()
			pcall(function() require(script.Parent.Cue).play("reward_claim") end)
			pcall(function() require(script.Parent.ClaimGlow).glow(claimAll) end)
			ClaimRemote:FireServer("all")
		end
	end)

	require(script.Parent.PanelTabs).attach(backdrop, "season", deps.playClickSfx, panel) -- shared tab strip + Back
	OverlayManager.register("season", function()
		if previewView then previewView.hide() end
		deps.popOut(backdrop, panel)
	end)
	local function openThisPanel()
		deps.playClickSfx()
		OverlayManager.closeAllExcept("season")
		room.arm()
		refresh()
		deps.popIn(backdrop, panel)
	end
	OverlayManager.registerOpener("season", openThisPanel)
	deps.openButton.MouseButton1Click:Connect(openThisPanel)
	require(script.Parent.CloseX).retire(closeButton)
	require(script.Parent.CloseX).attach(panel, function()
		deps.playClickSfx()
		deps.popOut(backdrop, panel)
	end)
	deps.screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() -- a rotated or resized window may switch between the wide panel and the phone page
		if backdrop.Visible then refresh() end
	end)
	deps.StateUpdatedRemote.OnClientEvent:Connect(function()
		task.defer(function()
			if backdrop.Visible then
				refresh()
			end
		end)
	end)
	_ = footer
end

return SeasonPanel
