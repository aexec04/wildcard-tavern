--[[
	Client/RoundSelect.lua
	ROUND SELECT FEATURE: the screen shown whenever state.phase ==
	"roundSelect" -- at the very start of a run, and every time right after
	leaving the shop (see Server/init.server.lua). Shows the current
	Night's 3 rounds side by side as panels (mirroring the reference
	game's Small/Big/Boss Blind select screen): target score for each,
	this Night's Boss identity revealed on the Boss panel from Round 1
	onward (see RunState.startRound/state.nightBossModifier), and on
	whichever round you're actually ON right now -- Select (play it) or
	Skip (take that round's revealed Tag instead -- see Tags.lua/
	state.currentRoundSkipTag) buttons.

	Only the CURRENT round's Tag is ever shown -- a round's Tag is picked
	fresh the moment it actually starts (see RunState.startRound), not
	pre-rolled for the whole Night the way the Boss modifier is, so a
	round you haven't reached yet genuinely doesn't have one to preview.
	Its panel says so honestly instead of guessing.

	This is a ModuleScript (not a LocalScript), so it has no access to
	init.client.lua's locals -- everything it needs comes in via `deps`.
	Built once; render() calls rebuildRoundSelect(state) to refresh it
	whenever phase == "roundSelect" (same pattern as Shop.lua's
	rebuildShop).

	deps fields:
		root             -- Frame, roundSelectFrame's parent (the game's root UI frame)
		SIDEBAR_WIDTH     -- number, for the sidebar-aware horizontal layout
		polishPanel       -- function(instance, radius)
		polishButton      -- function(instance, radius)
		roundCorner       -- function(instance, radius)
		playClickSfx      -- function(volume?)
		tweenTo           -- function(instance, props, duration, easingStyle?, easingDirection?)
		addTooltip        -- function(button, text, align?) -- text can be a 0-arg function
		BossRounds        -- the Shared/Engine/BossRounds module
		RunStateEngine    -- the Shared/Engine/RunState module (for targetScoreFor)
		SelectRoundRemote -- RemoteEvent () -- confirm "play this round"
		SkipRoundRemote   -- RemoteEvent () -- skip this round for its Tag
		showRoundReward   -- function(amount) -- "+$X Tips" popup, reused for
		                     the Tip Jar Tag (and On the House Tag's Tips
		                     fallback)
		showUnlockPopup   -- function(name, description) -- reused for the
		                     On the House Tag's free-Patron grant
		showWarning       -- function(text) -- reused for the Sale Day
		                     Tag's confirmation (no dedicated "+X Tips"/
		                     "new item" moment fits a discount)
		getLatestState    -- function() -> latest state table or nil (live getter)

	Returns:
		{
			roundSelectFrame = Frame,
			rebuildRoundSelect = function(state, previousPhase),
			-- previousPhase: the caller's OWN previous state.phase (init.client.lua
			-- already tracks this every render as `lastPhase`) -- NOT something
			-- this module can infer for itself, since rebuildRoundSelect only
			-- ever gets called while phase == "roundSelect", so it never
			-- observes the "playing"/"shop" phases in between two visits to
			-- this screen. Passing the caller's real previous phase in is what
			-- lets the confirmed-skip check below tell "the round just
			-- advanced because you skipped it" apart from "the round just
			-- advanced because you played it, shopped, and came back" -- both
			-- change the night/round key, but only the former does it without
			-- ever leaving "roundSelect".
		}
]]

local ROUNDS_PER_NIGHT = 3 -- matches RunState.DefaultConfig.roundsPerNight, same client-side assumption Journey.lua already makes

return function(deps)
	local root = deps.root
	local SIDEBAR_WIDTH = deps.SIDEBAR_WIDTH
	local polishPanel = deps.polishPanel
	local polishButton = deps.polishButton
	local roundCorner = deps.roundCorner
	local CardFit = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("CardFit"))
	local playClickSfx = deps.playClickSfx
	local tweenTo = deps.tweenTo
	local addTooltip = deps.addTooltip
	local BossRounds = deps.BossRounds
	local ContentArtRS = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ContentArt"))
	local RoomArt = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RoomArt"))
	local TweenService = game:GetService("TweenService")

	-- Room-specific config: static name, accent color, and room art key per card.
	local BRONZE = Color3.fromRGB(205, 118, 52)
	local SILVER = Color3.fromRGB(225, 232, 245)
	local GOLD_ACCENT = Color3.fromRGB(255, 196, 40)
	local ROOM_CONFIGS = {
		{ roomId = "corner_table", roomName = "The Corner Table", accent = BRONZE     },
		{ roomId = "main_hall",    roomName = "The Main Hall",    accent = SILVER     },
		{ roomId = "back_room",    roomName = "The Back Room",    accent = GOLD_ACCENT },
	}

	-- Boss panel: set the scene image to show the boss portrait at full width.
	-- Falls back to the back_room scene art if the boss has no portrait yet,
	-- and to a plain dark panel if neither is available. The portrait fills the
	-- entire top image area -- no inset picture-in-picture.
	local function setBossArt(entry, bossId)
		if entry.bossArtId == bossId then return end
		entry.bossArtId = bossId
		if entry.round ~= ROUNDS_PER_NIGHT then return end
		if bossId then
			local artId = ContentArtRS.getImageId("boss_rounds", bossId)
			if artId then
				entry.sceneImage.Image = artId
				return
			end
		end
		-- Fallback: back_room scene art, then plain dark panel.
		local fallbackId = RoomArt["back_room"]
		entry.sceneImage.Image = (type(fallbackId) == "string" and fallbackId ~= "" and fallbackId ~= "rbxassetid://0") and fallbackId or ""
	end

	local RunStateEngine = deps.RunStateEngine
	local SelectRoundRemote = deps.SelectRoundRemote
	local SkipRoundRemote = deps.SkipRoundRemote
	local showRoundReward = deps.showRoundReward
	local showUnlockPopup = deps.showUnlockPopup
	local showWarning = deps.showWarning
	local getLatestState = deps.getLatestState
	local JourneyMap = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("JourneyMap"))
	local theme = JourneyMap.EndlessTheme
	local ENDLESS_ACCENT = Color3.fromRGB(theme.accent[1], theme.accent[2], theme.accent[3])
	local ENDLESS_BG = Color3.fromRGB(theme.background[1], theme.background[2], theme.background[3])
	local ENDLESS_SUB = Color3.fromRGB(theme.subtitle[1], theme.subtitle[2], theme.subtitle[3])

	-- Same "solid opaque panel that just covers everything" trick shopFrame
	-- uses (see Shop.lua) instead of hiding the game table underneath --
	-- render() only toggles .Visible, nothing about the table itself needs
	-- to change.
	local roundSelectFrame = Instance.new("Frame")
	roundSelectFrame.Name = "RoundSelect"
	-- Full width: the left stats panel only matters during a round, so Round Select covers it
	-- (Client/SidebarSlide.lua slides the panel away here and back in when a round starts).
	roundSelectFrame.Size = UDim2.new(1, 0, 1, 0) -- edge to edge: a 20 px gutter let the green felt show
	roundSelectFrame.Position = UDim2.new(0, 0, 0, 0)
	roundSelectFrame.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	roundSelectFrame.Visible = false
	roundSelectFrame.ZIndex = 6 -- matches shopFrame -- see Shop.lua for why (beats the corner icon buttons)
	roundSelectFrame.Parent = root
	-- Picking a round is not abandonable, but Escape opens Settings above it so nobody is stuck (Client/PopupDismiss, policy "locked").
	require(script.Parent.PopupDismiss).attach(roundSelectFrame, { policy = "locked", button = true })
	polishPanel(roundSelectFrame, 16, "wood")

	-- INPUT SINK: while Round Select is up, nothing underneath (hand cards,
	-- Deck widget, Play/Discard) may respond. Full-screen, invisible, Active
	-- so it swallows clicks. ZIndex 4 sits above the gameplay UI (1-3) and
	-- below the corner buttons (5+) so Settings/Volume stay usable.
	do
		local sink = Instance.new("Frame")
		sink.Name = "RoundSelectInputSink"
		sink.Size = UDim2.fromScale(1, 1)
		sink.BackgroundTransparency = 1
		sink.BorderSizePixel = 0
		sink.Active = true
		sink.ZIndex = 4
		sink.Visible = false
		sink.Parent = root
		local function sync()
			sink.Visible = roundSelectFrame.Visible
			root:SetAttribute("BannerAtBottom", roundSelectFrame.Visible) -- warnings sit just under the subtitle
			-- Real modal: the corner icon row (and its hover tooltips) is hidden while Round Select is up,
			-- so nothing behind the window can be reached. It returns when the window closes.
			local gui = root:FindFirstAncestorWhichIsA("LayerCollector") or root
			pcall(function() require(script.Parent.CornerDock).refresh(root) end) -- the dock follows Round Select and the open pages
			local tip = gui:FindFirstChild("Tooltip", true)
			if tip and tip:IsA("GuiObject") and roundSelectFrame.Visible then tip.Visible = false end
		end
		roundSelectFrame:GetPropertyChangedSignal("Visible"):Connect(sync)
		roundSelectFrame:GetPropertyChangedSignal("Visible"):Connect(function() -- the equipped Card Set's plate fill and trim on the text plates (classic keeps the browns)
			if roundSelectFrame.Visible then pcall(function() require(script.Parent.FullScreenSkin).plates(roundSelectFrame) end) end
		end)
		sync()
	end

	-- Full-panel table background behind everything. The frame's flat fill
	-- stays underneath as the fallback if the image is missing or fails to load.
	-- Edge darkening is a Color-only UIGradient on the image itself (it
	-- multiplies the picture: dark at the left/right edges, untouched in the
	-- centre where the cards sit). Transparency is never touched.
	do
		local bgId = ContentArtRS.getImageId("backgrounds", "round_select_bg")
		if bgId then
			local bgImage = Instance.new("ImageLabel")
			bgImage.Name = "TableBackground"
			bgImage.Size = UDim2.new(1, 0, 1, 0)
			bgImage.BackgroundTransparency = 1
			bgImage.BorderSizePixel = 0
			bgImage.Image = bgId
			bgImage.ScaleType = Enum.ScaleType.Crop
			bgImage.ZIndex = 6
			bgImage.Parent = roundSelectFrame
			roundCorner(bgImage, 16)
			local vignette = Instance.new("UIGradient")
			vignette.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 60, 60)),
				ColorSequenceKeypoint.new(0.25, Color3.fromRGB(215, 215, 215)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.75, Color3.fromRGB(215, 215, 215)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 60, 60)),
			})
			vignette.Parent = bgImage
			-- Fall back to the flat panel colour if the asset fails to load.
			task.spawn(function()
				local ok = pcall(function()
					game:GetService("ContentProvider"):PreloadAsync({ bgImage }, function(_, status)
						if status == Enum.AssetFetchStatus.Failure then
							bgImage.Visible = false
						end
					end)
				end)
				if not ok then
					bgImage.Visible = false
				end
			end)
		end
	end

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -360, 0, 44)
	titleLabel.Position = UDim2.new(0, 180, 0, 14)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 34
	titleLabel.TextColor3 = Color3.fromRGB(250, 240, 220)
	titleLabel.Text = "This Night"
	titleLabel.ZIndex = 7
	titleLabel.Parent = roundSelectFrame

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Size = UDim2.new(1, -360, 0, 26)
	subtitleLabel.Position = UDim2.new(0, 180, 0, 58)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = Enum.Font.Gotham
	subtitleLabel.TextSize = 18
	subtitleLabel.TextColor3 = Color3.fromRGB(220, 205, 185)
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Center
	subtitleLabel.Text = "Play the round you're on, or skip it for a Tag instead."
	subtitleLabel.ZIndex = 7
	subtitleLabel.Parent = roundSelectFrame

	-- WELCOME EASE: an honest one-line note while a new profile's first runs have eased targets (server: state.welcomeEase)
	local welcomeLabel = Instance.new("TextLabel")
	welcomeLabel.Size = UDim2.new(1, -360, 0, 18)
	welcomeLabel.Position = UDim2.new(0, 180, 0, 84)
	welcomeLabel.BackgroundTransparency = 1
	welcomeLabel.Font = Enum.Font.GothamMedium
	welcomeLabel.TextSize = 15
	welcomeLabel.TextColor3 = Color3.fromRGB(150, 220, 160)
	welcomeLabel.TextTransparency = 0
	welcomeLabel.TextStrokeTransparency = 1
	welcomeLabel.TextXAlignment = Enum.TextXAlignment.Center
	welcomeLabel.Text = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("WelcomeEase")).LINE
	welcomeLabel.Visible = false
	welcomeLabel.ZIndex = 7
	welcomeLabel.Parent = roundSelectFrame

	-- Slim Tips chip, top right (the sidebar's Tips box is hidden while this screen is up).
	local tipsChip = Instance.new("TextLabel")
	tipsChip.Name = "TipsChip"
	tipsChip.AnchorPoint = Vector2.new(1, 0)
	tipsChip.Size = UDim2.new(0, 150, 0, 34)
	tipsChip.Position = UDim2.new(1, -20, 0, 18)
	tipsChip.BackgroundColor3 = Color3.fromRGB(92, 62, 34)
	tipsChip.BackgroundTransparency = 0
	tipsChip.BorderSizePixel = 0
	tipsChip.Font = Enum.Font.GothamBold
	tipsChip.TextSize = 17
	tipsChip.TextColor3 = Color3.fromRGB(245, 232, 200)
	tipsChip.Text = "Tips: 0"
	tipsChip.ZIndex = 7
	tipsChip.Parent = roundSelectFrame
	roundCorner(tipsChip, 8)
	do -- wood plate edge: the FLAT look's border. It must exist BEFORE painted() so the picture switches it off (its own gold border is the only one)
		local e = Instance.new("UIStroke")
		e.Color = Color3.fromRGB(150, 118, 66)
		e.Thickness = 2
		e.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		e.Parent = tipsChip
	end
	pcall(function() require(script.Parent.TavernKit).painted(tipsChip, "count_tab") end) -- painted frame, flat look if it does not load

	-- panelRow: vertically centered so fixed-height cards don't cling to the top.
	local RowScroll = require(script.Parent.RoundSelectScroll)
	local ROW_HEADROOM = RowScroll.HEADROOM -- a swiping row on a phone that cannot fit three readable cards stands this far above them
	local panelRow = RowScroll.build(roundSelectFrame)
	panelRow.Size = UDim2.new(1, -40, 1, -204 + ROW_HEADROOM) -- 132 header (title, subtitle, the strip) + 72 bottom: the 48 px daily strip lives under the cards (Engine/RoundSelectLayout.ROW_BOTTOM)
	panelRow.Position = UDim2.new(0, 20, 0, 132 - ROW_HEADROOM)
	local panelRowLayout = Instance.new("UIListLayout")
	panelRowLayout.FillDirection = Enum.FillDirection.Horizontal
	panelRowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	panelRowLayout.VerticalAlignment = Enum.VerticalAlignment.Top -- equal panel tops
	panelRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	panelRowLayout.Padding = UDim.new(0, 24)
	panelRowLayout.Parent = panelRow

	-- BUGFIX (independent review): a rapid double-click on Skip -- or a
	-- laggy client clicking again out of impatience -- used to be able to
	-- fire SkipRoundRemote twice before the first skip's state push came
	-- back. The server has no reason to reject the second fire (it's a
	-- perfectly valid skip of whatever round you're now on), so this could
	-- silently blow through 2+ rounds in one interaction. render() only
	-- ever calls rebuildRoundSelect off an ACTUAL server state push (see
	-- init.client.lua's StateUpdatedRemote handler), so "lock on click,
	-- unlock at the top of the next rebuild" is a correct, simple debounce
	-- -- by the time a new state arrives, the previous action has
	-- definitely either gone through or been rejected.
	local actionPending = false
	local skipAskedAt = nil

	-- Three cards built once, refreshed by rebuildRoundSelect.
	-- Each card is a fixed 220x560px panel with:
	--   top 280px  = scene image (boss portrait for round 3, room art for 1-2)
	--   below that = room name, boss/tag info, target plaque, action buttons
	-- Cards do not stretch to fill the screen height.
	local cardWNow, cardHNow = 340, 620 -- the compact card (short windows) swaps these, see fitCards
	local CARD_W = 340 -- about 0.55 of the 620 card height; the three equal cards use the free width
	local roundPanels = {}
	local cardScales = {}
	-- Hover life and idle motion (cosmetic only), see RoundSelectFX.lua.
	local fx = require(script.Parent.RoundSelectFX).new({
		roundSelectFrame = roundSelectFrame,
		playClickSfx = playClickSfx,
		roundCorner = roundCorner,
		isActionPending = function() return actionPending end,
	})
	local function bossPlateText(entry, bossName) -- the Boss card's name row: the boss name (the room name when no boss is shown)
		return bossName or ROOM_CONFIGS[ROUNDS_PER_NIGHT].roomName
	end
	local SkipPlate = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SkipPlate"))
	local RSL = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RoundSelectLayout"))
	for round = 1, ROUNDS_PER_NIGHT do
		local cfg = ROOM_CONFIGS[round]
		local isBossPanel = (round == ROUNDS_PER_NIGHT)
		local accent = cfg.accent

		local panel = Instance.new("Frame")
		panel.Name = "RoundPanel" .. round
		panel.Size = UDim2.new(0, CARD_W, 0, 620)
		panel.LayoutOrder = round
		local cardScale = Instance.new("UIScale")
		cardScale.Name = "FitScale"
		cardScale.Parent = panel
		table.insert(cardScales, cardScale)
		panel.BackgroundColor3 = Color3.fromRGB(55, 42, 30)
		panel.ZIndex = 7
		panel.Parent = panelRow

		polishPanel(panel, 14)
		-- Full-bleed scene art: no flat card fill underneath it.
		panel.BackgroundTransparency = 1

		-- Override the UIStroke polishPanel added: use the room's accent color.
		-- Boss panel gets a thicker stroke and a slow pulsing glow (2.5s cycle).
		local panelStroke = panel:FindFirstChildOfClass("UIStroke")
		if panelStroke then
			panelStroke.Color = accent
			panelStroke.Thickness = isBossPanel and 4 or 3
			panelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			-- The Boss card's pulsing glow is driven by RoundSelectFX (paused while hidden).
		end

		-- ONE dark gradient panel at the foot of the card holds everything the player reads and presses: the round name (22 px), ONE Target line
		-- with a chip icon, the big gold Select button and a small "Skip for <Tag>" text button. No plates, no nested borders: the only
		-- border on the card is its outer stroke (polishPanel above). Row positions come from Engine/RoundSelectLayout.offsets.
		local O = RSL.offsets(isBossPanel)

		-- Cleared rounds: a light gold tint over the art (the stamp below says Cleared).
		local goldTint = Instance.new("Frame")
		goldTint.Name = "ClearedTint"
		goldTint.Size = UDim2.fromScale(1, 1)
		goldTint.BackgroundColor3 = Color3.fromRGB(230, 184, 70)
		goldTint.BackgroundTransparency = 0.9 -- a light dim on cleared cards, not orange
		goldTint.BorderSizePixel = 0
		goldTint.Active = false
		goldTint.Visible = false
		goldTint.ZIndex = 10
		goldTint.Parent = panel
		Instance.new("UICorner", goldTint).CornerRadius = UDim.new(0, 14)

		-- Cleared / locked STAMP: a filled disc with a check or a padlock, inside the card's top right corner (no border).
		local medal = Instance.new("TextLabel")
		medal.Name = "CardStamp"
		medal.AnchorPoint = Vector2.new(1, 0)
		medal.Size = UDim2.new(0, RSL.STAMP, 0, RSL.STAMP)
		medal.Position = UDim2.new(1, -RSL.CORNER, 0, RSL.CORNER)
		medal.BackgroundColor3 = Color3.fromRGB(230, 184, 70)
		medal.Text = "✓"
		medal.Font = Enum.Font.GothamBold
		medal.TextSize = 20
		medal.TextColor3 = Color3.fromRGB(70, 44, 10)
		medal.Visible = false
		medal.ZIndex = 13
		medal.Parent = panel
		Instance.new("UICorner", medal).CornerRadius = UDim.new(1, 0)
		local padlock = Instance.new("Frame") -- a drawn padlock for a locked card: a body and a shackle of three plain bars, no border
		padlock.Name = "Padlock"
		padlock.AnchorPoint = Vector2.new(0.5, 0.5)
		padlock.Size = UDim2.new(0, 14, 0, 18)
		padlock.Position = UDim2.new(0.5, 0, 0.5, 0)
		padlock.BackgroundTransparency = 1
		padlock.BorderSizePixel = 0
		padlock.Visible = false
		padlock.ZIndex = 14
		padlock.Parent = medal
		for _, part in ipairs({ { 0, 8, 14, 10, true }, { 2, 2, 3, 7 }, { 9, 2, 3, 7 }, { 2, 0, 10, 3 } }) do
			local bar = Instance.new("Frame")
			bar.Position = UDim2.new(0, part[1], 0, part[2])
			bar.Size = UDim2.new(0, part[3], 0, part[4])
			bar.BackgroundColor3 = Color3.fromRGB(245, 232, 200)
			bar.BorderSizePixel = 0
			bar.ZIndex = 14
			bar.Parent = padlock
			if part[5] then Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3) end
		end

		-- Scene image: the painted scene fills the whole card (the boss portrait on the Boss card, set by setBossArt).
		local sceneImage = Instance.new("ImageLabel")
		sceneImage.Name = "SceneImage"
		sceneImage.Size = UDim2.new(1, 0, 1, 0)
		sceneImage.Position = UDim2.new(0, 0, 0, 0)
		sceneImage.BackgroundColor3 = Color3.fromRGB(28, 20, 14)
		sceneImage.BackgroundTransparency = 0
		sceneImage.BorderSizePixel = 0
		sceneImage.Image = ""
		sceneImage.ScaleType = Enum.ScaleType.Crop
		sceneImage.ZIndex = 8
		sceneImage.ClipsDescendants = true
		sceneImage.Parent = panel
		if not isBossPanel then
			local roomArtId = RoomArt[cfg.roomId]
			if type(roomArtId) == "string" and roomArtId ~= "" and roomArtId ~= "rbxassetid://0" then
				sceneImage.Image = roomArtId
			end
		end
		roundCorner(sceneImage, 14)

		-- The dark foot: ONE black frame with a UIGradient fade (clear at its top, nearly opaque under the rows). Never dimmed.
		local scrim = Instance.new("Frame")
		scrim.Name = "Scrim"
		scrim.AnchorPoint = Vector2.new(0, 1)
		scrim.Position = UDim2.new(0, 0, 1, 0)
		scrim.Size = UDim2.new(1, 0, 0, O.top + 44)
		scrim.BackgroundColor3 = Color3.new(0, 0, 0)
		scrim.BackgroundTransparency = 0
		scrim.BorderSizePixel = 0
		scrim.ClipsDescendants = true
		scrim.ZIndex = 9
		scrim.Parent = panel
		roundCorner(scrim, 14)
		local scrimGradient = Instance.new("UIGradient")
		scrimGradient.Rotation = 90
		local scrimKeys = {}
		for _, k in ipairs(require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScrimGradient")).keypoints(16, 0.94, 0.7)) do
			scrimKeys[#scrimKeys + 1] = NumberSequenceKeypoint.new(k[1], k[2])
		end
		scrimGradient.Transparency = NumberSequence.new(scrimKeys)
		scrimGradient.Parent = scrim

		-- STATUS RIBBON ("You are here", "Up next", "Cleared"): fully inside the card's top left corner. It used to ride the card edge 12 px
		-- above it, inside the row's clip, so the top of its words was cut off.
		local statusChip = Instance.new("TextLabel")
		statusChip.Name = "StatusChip"
		statusChip.Size = UDim2.new(0, RSL.RIBBON_W, 0, RSL.RIBBON_H)
		statusChip.Position = UDim2.new(0, RSL.CORNER, 0, RSL.CORNER)
		statusChip.BackgroundColor3 = Color3.fromRGB(50, 50, 55)
		statusChip.BackgroundTransparency = 0
		statusChip.BorderSizePixel = 0
		statusChip.Font = Enum.Font.GothamBold
		statusChip.TextSize = 15
		statusChip.TextColor3 = Color3.fromRGB(200, 200, 215)
		statusChip.TextTruncate = Enum.TextTruncate.AtEnd
		statusChip.Text = ""
		statusChip.ZIndex = 12
		statusChip.Visible = false
		statusChip.Parent = sceneImage
		roundCorner(statusChip, 6)

		-- A foot row's label: bare text on the dark foot with a soft dark outline, no plate, no border.
		local function footText(lbl, size, color)
			lbl.BackgroundTransparency = 1
			lbl.BorderSizePixel = 0
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = size
			lbl.TextColor3 = color
			lbl.TextStrokeTransparency = 0.4
			lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
			lbl.ZIndex = 11
		end
		local function footRow(lbl, row, inset)
			lbl.AnchorPoint = Vector2.new(0.5, 1)
			lbl.Size = UDim2.new(1, -2 * (inset or RSL.EDGE), 0, row.h)
			lbl.Position = UDim2.new(0.5, 0, 1, -row.bottom)
		end

		-- Round name: 22 px (the room name; on the Boss card the boss name).
		local roomLabel = Instance.new("TextLabel")
		roomLabel.Name = "RoomLabel"
		footRow(roomLabel, O.name)
		footText(roomLabel, 22, Color3.fromRGB(250, 235, 200))
		roomLabel.TextXAlignment = Enum.TextXAlignment.Center
		roomLabel.TextTruncate = Enum.TextTruncate.AtEnd
		roomLabel.Text = cfg.roomName
		roomLabel.Parent = panel

		-- Boss card only: the boss name takes the name row (the room label hides).
		local bossNameLabel = Instance.new("TextLabel")
		bossNameLabel.Name = "BossNameLabel"
		bossNameLabel.RichText = true
		footRow(bossNameLabel, O.name)
		footText(bossNameLabel, 22, Color3.fromRGB(250, 235, 200))
		bossNameLabel.TextXAlignment = Enum.TextXAlignment.Center
		bossNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		bossNameLabel.Text = ""
		bossNameLabel.Visible = isBossPanel
		if isBossPanel then roomLabel.Visible = false end
		bossNameLabel.Parent = panel

		-- Boss rule: its painted icon and the rule words (two 15 px lines at most, then an ellipsis; the whole rule is in the hover tip).
		local bossLabel = Instance.new("TextLabel")
		bossLabel.Name = "BossLabel"
		if O.rule then footRow(bossLabel, O.rule, RSL.EDGE + 8) end
		footText(bossLabel, 15, Color3.fromRGB(240, 200, 190))
		bossLabel.Font = Enum.Font.GothamMedium
		bossLabel.TextWrapped = true
		bossLabel.TextTruncate = Enum.TextTruncate.AtEnd
		bossLabel.TextXAlignment = Enum.TextXAlignment.Left
		bossLabel.TextYAlignment = Enum.TextYAlignment.Center
		bossLabel.Active = true -- so its hover tooltip fires
		bossLabel.Text = ""
		bossLabel.Visible = isBossPanel
		bossLabel.Parent = panel

		-- The Tag no longer has its own plate: "Skip for <Tag>" under Select names it, and its tip says what it gives. Kept (hidden) for the card motion.
		local tagLabel = Instance.new("TextLabel")
		tagLabel.Name = "TagLabel"
		tagLabel.Size = UDim2.new(0, 0, 0, 0)
		tagLabel.BackgroundTransparency = 1
		tagLabel.Text = ""
		tagLabel.TextSize = 15
		tagLabel.Visible = false
		tagLabel.Parent = panel

		-- ONE Target line: a small chip icon and "Target 1,001", centred.
		local targetLabel = Instance.new("TextLabel")
		targetLabel.Name = "TargetLabel"
		footRow(targetLabel, O.target)
		footText(targetLabel, 20, Color3.fromRGB(150, 190, 255))
		targetLabel.TextXAlignment = Enum.TextXAlignment.Center
		targetLabel.Text = ""
		targetLabel.Parent = panel
		local chipIcon = Instance.new("Frame") -- a drawn poker chip: blue disc, lighter inner disc
		chipIcon.Name = "TargetChip"
		chipIcon.AnchorPoint = Vector2.new(1, 0.5)
		chipIcon.Size = UDim2.new(0, 20, 0, 20)
		chipIcon.Position = UDim2.new(0.5, -60, 0.5, 0)
		chipIcon.BackgroundColor3 = Color3.fromRGB(70, 120, 215)
		chipIcon.BorderSizePixel = 0
		chipIcon.ZIndex = 11
		chipIcon.Parent = targetLabel
		Instance.new("UICorner", chipIcon).CornerRadius = UDim.new(1, 0)
		local chipCore = Instance.new("Frame")
		chipCore.Name = "Core"
		chipCore.AnchorPoint = Vector2.new(0.5, 0.5)
		chipCore.Size = UDim2.new(0, 10, 0, 10)
		chipCore.Position = UDim2.new(0.5, 0, 0.5, 0)
		chipCore.BackgroundColor3 = Color3.fromRGB(205, 225, 255)
		chipCore.BorderSizePixel = 0
		chipCore.ZIndex = 12
		chipCore.Parent = chipIcon
		Instance.new("UICorner", chipCore).CornerRadius = UDim.new(1, 0)

		-- SELECT: the one big gold button.
		local selectButton = Instance.new("TextButton")
		selectButton.Name = "SelectButton"
		selectButton.Size = UDim2.new(1, -2 * RSL.EDGE, 0, O.select.h)
		selectButton.AnchorPoint = Vector2.new(0.5, 1) -- centred anchor: the hover grow spreads both ways and the centre never moves (RoundSelectPlates)
		selectButton.Position = UDim2.new(0.5, 0, 1, -O.select.bottom)
		selectButton.Font = Enum.Font.GothamBold
		selectButton.TextSize = 22
		selectButton.Text = "Select"
		selectButton.BackgroundColor3 = Color3.fromRGB(236, 188, 66) -- gold; the dark brown label on it is 9 to 1
		selectButton.TextColor3 = Color3.fromRGB(56, 34, 8)
		selectButton.ZIndex = 11
		selectButton.Visible = false
		selectButton.Parent = panel
		selectButton:SetAttribute("FlatFace", true)
		polishButton(selectButton, 10)

		-- SKIP: a small text button under Select ("Skip for <Tag>"), 44 px tall to tap, no plate and no border.
		local skipButton = Instance.new("TextButton")
		skipButton.Name = "SkipButton"
		skipButton.Size = UDim2.new(1, -2 * RSL.EDGE, 0, O.skip.h)
		skipButton.RichText = true
		skipButton.AnchorPoint = Vector2.new(0.5, 1)
		skipButton.Position = UDim2.new(0.5, 0, 1, -O.skip.bottom)
		skipButton.Font = Enum.Font.GothamMedium
		skipButton.TextSize = 15
		skipButton.Text = "Skip"
		skipButton.BackgroundTransparency = 1
		skipButton.BorderSizePixel = 0
		skipButton.TextColor3 = Color3.fromRGB(235, 218, 180)
		skipButton.TextStrokeTransparency = 0.4
		skipButton.TextStrokeColor3 = Color3.new(0, 0, 0)
		skipButton.TextTruncate = Enum.TextTruncate.AtEnd
		skipButton.AutoButtonColor = false
		skipButton:SetAttribute("FlatFace", true)
		skipButton.ZIndex = 11
		skipButton.Visible = false
		skipButton.Parent = panel

		-- Cards that are not the current round have no buttons: one short plain line stands in the Select + Skip rows (with the stamp above).
		local waitPlate = Instance.new("TextLabel")
		waitPlate.Name = "WaitPlate"
		waitPlate.AnchorPoint = Vector2.new(0.5, 1)
		waitPlate.Size = UDim2.new(1, -2 * RSL.EDGE, 0, O.select.bottom + O.select.h - O.skip.bottom)
		waitPlate.Position = UDim2.new(0.5, 0, 1, -O.skip.bottom)
		waitPlate.BackgroundTransparency = 1
		waitPlate.Font = Enum.Font.GothamMedium
		waitPlate.TextSize = 16
		waitPlate.TextWrapped = true
		waitPlate.TextColor3 = Color3.fromRGB(235, 222, 195)
		waitPlate.TextStrokeTransparency = 0.4
		waitPlate.TextStrokeColor3 = Color3.new(0, 0, 0)
		waitPlate.Text = ""
		waitPlate.ZIndex = 11
		waitPlate.Visible = false
		waitPlate.Parent = panel
		local skipReason = require(script.Parent.RoundSelectSkipReason).build(panel, O.skip) -- says WHY when the current card has no Skip button
		-- Clean button faces: the deferred inner rim read as a dark arc under the label, and any stray thin bar
		-- (a bracket, rim or leftover strip) is removed so only the label, stroke and gradient remain.
		for _, b in ipairs({ selectButton, skipButton }) do
			task.defer(function()
				task.defer(function()
					local rim = b:FindFirstChild("InnerRim")
					if rim then rim:Destroy() end
					for _, child in ipairs(b:GetChildren()) do
						if child:IsA("Frame") and child.Name ~= "ShineClip" and child.Name ~= "HoverScale" then
							child:Destroy()
						end
					end
				end)
			end)
		end

		selectButton.MouseButton1Click:Connect(function()
			if actionPending then
				return
			end
			actionPending = true
			pcall(playClickSfx, 0.12) -- same call and volume as the hover sound (RoundSelectFX hoverSound)
			task.delay(4, function() actionPending = false end) -- a refused request never leaves the button dead
			require(script.Parent.TutorialBus).fire("select_round")
			SelectRoundRemote:FireServer() -- sent right away; the travel cover below only delays the reveal
			pcall(function()
				local st = getLatestState()
				local expectBoss = st and st.bossModifier ~= nil and (st.round or 1) >= ROUNDS_PER_NIGHT
				local function roundReady()
						local s = getLatestState()
						if not (s and s.phase == "playing") then
							return false
						end
						-- the avatar thumbnail (CharacterStage) and, for a boss round, the boss portrait (BossFight)
						local stage = require(script.Parent.CharacterStage).get()
						if stage ~= nil and not stage.isReady(expectBoss) then
							return false
						end
						if expectBoss then
							local fight = require(script.Parent.BossFight).get()
							if fight ~= nil and not fight.portraitReady() then
								return false
							end
						end
						return true
					end
					local shown = require(script.Parent.TravelTransition).show({ state = st, readyFn = roundReady })
					if not shown then
						-- Reduce motion (or no travel): a warm cover and the Dealing... plate after 0.4 s, never a blank frame
						require(script.Parent.ScreenFadeFX).hold(roundReady)
					end
				end)
		end)

		-- Read skip-tag reward text fresh at click time (see old BUGFIX comment).
		skipButton.MouseButton1Click:Connect(function()
			if actionPending then
				return
			end
			local latestState = getLatestState()
			if not (latestState and latestState.canSkipRound) then
				return
			end
			local function doSkip()
				if actionPending then return end
				actionPending = true
				pcall(playClickSfx, 0.12) -- same call and volume as the hover sound
				task.delay(4, function() actionPending = false end)
				SkipRoundRemote:FireServer()
			end
			if deps.showConfirmDialog and SkipPlate.needsConfirm(latestState.currentRoundSkipTag) then
				if os.clock() - (skipAskedAt or -9) < 0.5 then return end -- a double tap opens the question once
				skipAskedAt = os.clock()
				-- only a rare Tag asks first; the server still re-checks the skip
				deps.showConfirmDialog(SkipPlate.confirmCopy(latestState.currentRoundSkipTag).message, doSkip, SkipPlate.confirmCopy(latestState.currentRoundSkipTag))
				return
			end
			doSkip()
		end)

		local entryRef = {
			round = round,
			accent = accent,
			goldTint = goldTint,
			medal = medal,
			isBossRound = isBossPanel,
			cardScale = cardScale,
			panel = panel,
			sceneImage = sceneImage,
			statusChip = statusChip,
			targetLabel = targetLabel,
			bossNameLabel = bossNameLabel,
			bossLabel = bossLabel,
			tagLabel = tagLabel,
			selectButton = selectButton,
			waitPlate = waitPlate,
			skipButton = skipButton,
			skipReason = skipReason,
			roomLabel = roomLabel,
			scrim = scrim,
			footTop = O.top,
			chipIcon = chipIcon,
		}
		table.insert(roundPanels, entryRef)
		fx.addCard(entryRef)
	end

	-- JOURNEY FEATURE / ROUND SELECT FEATURE: describes a Tag's effect the
	-- SAME way for both the panel's own tagLabel text and its tooltip, so
	-- the two can never say different things.
	-- Fit the 620px cards to the viewport: height = min(620, 80% of the
	-- viewport, row height). Scale is clamped 0.6..1 (1280x720 -> ~0.93).
	-- The bottom-anchored content scales with the card, so nothing is cut off.
	local CARD_H = 620
	local MAX_FIT = 1.25 -- the full-width screen lets the cards grow on big viewports
	-- COMPACT card (windows under RSL.COMPACT_BELOW high): a shorter card whose buttons keep their real 44 px size.
	-- Positions are offsets from the card bottom, the same anchors the full card uses, so only the numbers change.
	local function applyCompact(on, phone, tallH, wideW, short, rowTop)
		cardWNow, cardHNow = on and RSL.CW_C or (wideW or CARD_W), on and (tallH or RSL.CH_C) or (tallH or CARD_H)
		panelRowLayout.VerticalAlignment = on and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Center -- full cards sit centred between the header and the Daily strip
		titleLabel.Visible, subtitleLabel.Visible = not phone, not phone
		titleLabel.TextSize = 34
		welcomeLabel.Position = UDim2.new(0, 180, 0, phone and 18 or 84) -- on a phone the cards start at 48 px, so the note sits in the free strip above them (it used to hide behind the cards, showing only its two ends)
		panelRow.Position = UDim2.new(0, 20, 0, (rowTop or (on and (phone and RSL.ROW_TOP_PHONE or RSL.ROW_TOP) or RSL.ROW_TOP_FULL)) - ROW_HEADROOM)
		panelRow.Size = UDim2.new(1, -40, 1, -((rowTop or (on and (phone and RSL.ROW_TOP_PHONE or RSL.ROW_TOP) or RSL.ROW_TOP_FULL)) + (on and (short and RSL.ROW_BOTTOM_PHONE or RSL.ROW_BOTTOM) or RSL.ROW_BOTTOM)) + ROW_HEADROOM)
		tipsChip.Position = UDim2.new(1, -20, 0, phone and RSL.TIPS_TOP_PHONE or RSL.TIPS_TOP)
		for _, entry in ipairs(roundPanels) do
			entry.panel.Size = UDim2.new(0, cardWNow, 0, cardHNow)
			entry.scrim.Size = UDim2.new(1, 0, 0, math.min(entry.footTop + 44, cardHNow)) -- the dark foot never rises past the card top on a short card
			entry.bossLabel.TextSize = 15
		end
	end
	local lastScrollMet = nil
	local function fitCards()
		local cam = workspace.CurrentCamera
		local vpY = cam and cam.ViewportSize.Y or 720
		local vpX = cam and cam.ViewportSize.X or 1280
		local own = roundSelectFrame.AbsoluteSize -- the screen's own size: Studio's scale:WxH shrinks it while the camera keeps the window size, which left full height cards in a 450 px screen
		local rootGui = roundSelectFrame.FindFirstAncestor and roundSelectFrame:FindFirstAncestor("GameRoot") or nil
		local emulating = rootGui ~= nil and rootGui:GetAttribute("DebugSize") ~= nil -- Studio only: scale:WxH or a Studio capture harness set a pixel size on the screen (a window can be wider than the Studio viewport)
		if own and own.X > 0 and own.Y > 0 and (own.X < vpX or own.Y < vpY or emulating) then vpX, vpY = own.X, own.Y end
		local compact = RSL.isCompact(vpY, vpX)
		local okM, met = pcall(RSL.metrics, vpX, vpY) -- the same numbers the layout test checks
		if not okM then met = nil end
		applyCompact(compact, compact and RSL.isPhone(vpX, vpY), met and met.cardH or nil, met and not compact and met.cardW or nil, vpY < RSL.PHONE_BELOW, met and met.rowTop or nil)
		local scale
		if met then
			scale = met.scale
		else
			local rowH = panelRow.AbsoluteSize.Y
			local rowW = panelRow.AbsoluteSize.X
			scale = CardFit.scale(vpY, rowW, rowH, CARD_H, CARD_W, MAX_FIT, 0.4)
		end
		fx.setFit(scale)
		-- a row of three readable cards wider than the window swipes sideways: the canvas is exactly the cards' width, the current card is scrolled into view
		lastScrollMet = met
		RowScroll.apply(panelRow, met)
		-- The layout spaces by the scaled card size, so Padding is the on-screen gap (never below 28px).
		panelRowLayout.Padding = UDim.new(0, CardFit.padding(scale, cardWNow))
		-- Measure after layout; if the real gap is still short, add the shortfall.
		task.defer(function()
			local a, b = panelRow:FindFirstChild("RoundPanel1"), panelRow:FindFirstChild("RoundPanel2")
			if a and b and a.AbsoluteSize.X > 0 then
				local gap = b.AbsolutePosition.X - (a.AbsolutePosition.X + a.AbsoluteSize.X)
				local short = CardFit.shortfall(gap)
				if short > 0 then panelRowLayout.Padding = UDim.new(0, panelRowLayout.Padding.Offset + short) end
			end
		end)
	end
	fitCards()
	panelRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCards)
	roundSelectFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCards)
	local fitCam = workspace.CurrentCamera
	if fitCam then fitCam:GetPropertyChangedSignal("ViewportSize"):Connect(fitCards) end

	local function describeTag(tag)
		return string.format("%s\n%s", tag.name, tag.description)
	end

	-- Only trust a CONFIRMED state change, never the click itself: the popup fires once the round
	-- provably advanced while this screen stayed up (see rebuildRoundSelect's previousPhase).
	-- lastTipsForConfirm: between two roundSelect renders only the applied Tag can change state.tips, so the diff is the amount.
	local lastStageKeyForConfirm = nil
	local lastTagForConfirm = nil
	local lastTipsForConfirm = nil

	local function confirmTagResult(tag, amount)
		if not tag then
			return
		end
		-- On the House's Patron grant has its own Unlocked popup in init.client.lua; only the Tips fallback (nonzero amount) shows here.
		if tag.id == "tip_jar" or tag.id == "on_the_house" then
			if showRoundReward and amount and amount > 0 then
				showRoundReward(amount)
			end
		elseif tag.id == "sale_day" and showWarning then
			showWarning("Sale Day Tag: your next shop visit is discounted!")
		end
	end

	-- WORLD MAP: the fork screen. Parented to roundSelectFrame so it shows and hides with this screen.
	local roadChoice = require(script.Parent.RoadChoice)({
		root = roundSelectFrame, polishPanel = polishPanel, roundCorner = roundCorner, playClickSfx = playClickSfx,
	})

	-- The ONE slim strip under the subtitle (Client/MapStrip, rects from Engine/RoundStripLayout): rule badges, the current stop, the road, the
	-- event plates and the map button. The side stops (shop, shrine, rest, minigames) and the Night Market are icon plates on that strip.
	local mapStrip = require(script.Parent.MapStrip)({
		root = roundSelectFrame, roundCorner = roundCorner, playClickSfx = playClickSfx,
		header = function() return titleLabel.Text, subtitleLabel.Text end,
	})
	local sideStops = require(script.Parent.SideStopPanel)({
		root = roundSelectFrame, roundCorner = roundCorner, playClickSfx = playClickSfx, eventHost = mapStrip.eventHost,
	})
	local marketPanel = require(script.Parent.MapEventPanel).market({ root = roundSelectFrame, roundCorner = roundCorner, playClickSfx = playClickSfx, eventHost = mapStrip.eventHost }) -- Nights 4, 7, 10
	-- Map minigames (dice, card flip, lockpick, trivia); scored on the server.
	local minigamePanel = require(script.Parent.MinigamePanel)({
		root = roundSelectFrame, roundCorner = roundCorner, playClickSfx = playClickSfx,
	})

	local function rebuildRoundSelect(state, previousPhase)
		-- See actionPending's BUGFIX comment above: any fresh state push
		-- means whatever click caused it has definitely been resolved
		-- (accepted or rejected) by now, so clicking is safe again.
		actionPending = false
		pcall(roadChoice.update, state)
		pcall(sideStops.update, state)
		pcall(marketPanel.update, state)
		pcall(mapStrip.update, state)
		pcall(minigamePanel.update, state)

		-- BUGFIX (Ahmed: "when you complete a night, it should tell you
		-- that you're at Night 2 or Night 3 etc"): this screen is the one
		-- place a player can't avoid seeing right after clearing a Night
		-- (it's a full-screen opaque cover, shown right after the shop that
		-- follows a Boss round win) -- so making its own title say WHICH
		-- Night, live off `state.night`, is a more reliable "tell you"
		-- than a transient toast would be (a toast here would render
		-- invisible anyway -- this frame's ZIndex sits above the toast
		-- banner's). round == 1 means this is the very first time you're
		-- seeing this particular Night, so that's the one moment worth a
		-- slightly more celebratory subtitle.
		-- GENRE PARITY: an "Ante counter" (1/8, then Endless Mode) --
		-- shows "/nightCap" while under it, "(Endless)" once past for good
		-- (state.night only ever increases, so once you're past nightCap
		-- you never see the "/8" form again this run).
		local nightCap = state.nightCap or 8
		local inEndless = state.night > nightCap and nightCap < 999
		if nightCap >= 999 then -- Boss Rush has no Night total (Engine/BossRush NIGHT_CAP is only "never ends"): never show "/999"
			titleLabel.Text = string.format("Boss Rush: Boss %d", math.floor(state.night or 1))
		elseif inEndless then
			titleLabel.Text = string.format("♾ Endless Night %d ♾", state.night)
		else
			titleLabel.Text = string.format("Night %d/%d", state.night, nightCap)
		end
		tipsChip.Text = string.format("Tips: %d", math.floor(tonumber(state.tips) or 0))
		subtitleLabel.Text = state.round == 1
			and "Night begins. Play this round, or skip it for a Tag."
			or "Play this round, or skip it for a Tag."
		pcall(function() -- say when a Key is on offer (winning the run), so it is no surprise (Engine/BossRoom.keyNote)
			local BossRoom = require(game:GetService("ReplicatedStorage").Shared.Engine.BossRoom)
			local note = BossRoom.keyNote(state) or BossRoom.branchKeyNote(state) -- the run win Key, or the first clear of a region
			if note then subtitleLabel.Text = note end
		end)
		welcomeLabel.Visible = false -- the welcome note is a "Welcome Bonus" rule badge on the strip now (Engine/RoundStripLayout.spec)
		pcall(mapStrip.relayout) -- the title and subtitle are set now: place the strip under them
		-- Endless Mode has its own header style (shared with the Journey map).
		titleLabel.TextColor3 = inEndless and ENDLESS_ACCENT or Color3.fromRGB(250, 240, 220)
		subtitleLabel.TextColor3 = inEndless and ENDLESS_SUB or Color3.fromRGB(220, 205, 185)
		roundSelectFrame.BackgroundColor3 = inEndless and ENDLESS_BG or Color3.fromRGB(40, 30, 22)
		if inEndless then
			for _, milestone in ipairs(JourneyMap.EndlessMilestones) do
				if milestone.night >= state.night then
					subtitleLabel.Text = string.format("Next milestone: Night %d, %s. %s", milestone.night, milestone.name,
						JourneyMap.rewardLabel(milestone.reward))
					break
				end
			end
		end

		local currentRound = state.round

		for _, entry in ipairs(roundPanels) do
			local isBossRound = entry.isBossRound
			local isPast = entry.round < currentRound
			local isCurrent = entry.round == currentRound
			local isFuture = entry.round > currentRound
			-- BUGFIX: pass THIS run's nightCap (server-sent, see
			-- serializeState) through so a Boss Blind preview here always
			-- matches what RunState.startRound will actually compute
			-- server-side, instead of assuming the global default.
			-- (the server's own number for this round: state.roundTargets carries the run's deck, difficulty, Quick Run
			-- and Boss Round sums; the plain formula stays as the fallback for a state without it)
			local target = (type(state.roundTargets) == "table" and tonumber(state.roundTargets[entry.round]))
				or RunStateEngine.targetScoreFor(state.night, entry.round, ROUNDS_PER_NIGHT, state.nightCap)

			local ScoreTextM = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScoreText"))
			entry.targetLabel.Text = "Target " .. ScoreTextM.plate(target) -- one line; the chip icon sits left of the words
			entry.targetLabel.TextTransparency = 0
			do -- the chip icon hangs just left of the centred words (measured, else estimated from the letter count)
				local okW, b = pcall(function() return game:GetService("TextService"):GetTextSize(entry.targetLabel.Text, entry.targetLabel.TextSize, Enum.Font.GothamBold, Vector2.new(10000, 100)) end)
				local textW = (okW and b and b.X) or (#entry.targetLabel.Text * entry.targetLabel.TextSize * 0.6)
				entry.chipIcon.Position = UDim2.new(0.5, -(textW / 2 + 6), 0.5, 0)
			end

			-- Dim ONLY the scene image (Cleared / Up next). The scrim and
			-- all text stay fully readable regardless of round state.
			entry.sceneImage.ImageColor3 = (isPast or isFuture) and Color3.fromRGB(160, 160, 160) or Color3.new(1, 1, 1)

			-- Status ribbon: "You are here" for current, "Up next" for future, "Cleared" for completed rounds.
			entry.statusChip.Visible = true
			if isCurrent then
				entry.statusChip.Text = "You are here"
				entry.statusChip.BackgroundColor3 = Color3.fromRGB(50, 110, 60)
				entry.statusChip.TextColor3 = Color3.fromRGB(200, 255, 210)
			elseif isFuture then
				entry.statusChip.Text = "Up next"
				entry.statusChip.BackgroundColor3 = Color3.fromRGB(30, 22, 16)
				entry.statusChip.TextColor3 = Color3.fromRGB(245, 232, 200)
			else
				entry.statusChip.Text = "Cleared"
				entry.statusChip.BackgroundColor3 = Color3.fromRGB(45, 120, 70)
				entry.statusChip.TextColor3 = Color3.fromRGB(215, 255, 225)
			end

			local shownBoss = isBossRound and (state.nightBossModifier or state.bossModifier) or nil
			setBossArt(entry, shownBoss and shownBoss.id or nil)

			entry.tagLabel.Visible = false
			if isBossRound then
				entry.bossLabel.Visible = true
				entry.roomLabel.Visible = false
				entry.bossNameLabel.Visible = true
				local mod = state.nightBossModifier or state.bossModifier -- the Night's rule; the current one is only the defensive fallback
				if mod then
					entry.bossNameLabel.Text = bossPlateText(entry, mod.name)
					entry.bossLabel.Text = mod.description
				else
					entry.bossNameLabel.Text = bossPlateText(entry, nil)
					entry.bossLabel.Text = "Boss Rounds are off this run."
				end
				entry.bossNameLabel.TextTransparency = 0
				entry.bossLabel.TextTransparency = 0
				pcall(function() -- a banned rule leaves the Blind at once: the line says so, with a short fade (none in Calm mode)
					local BR = require(game:GetService("ReplicatedStorage").Shared.Engine.BossRoom)
					local banned = BR.bannedNow(state)
					if banned then
						entry.bossLabel.Text = BR.BANNED_LINE
						if not entry.wasBanned then
							local secs = BR.banFade(require(script.Parent.ClientSettings).get("reduceShake") == true)
							if secs > 0 then
								entry.bossLabel.TextTransparency = 1
								game:GetService("TweenService"):Create(entry.bossLabel, TweenInfo.new(secs), { TextTransparency = 0 }):Play()
							end
						end
					end
					entry.wasBanned = banned
				end)
				local bannedCard = state.nightBossModifier ~= nil and state.nightBossModifier.banned == true
				if bannedCard then
					-- a banned rule is gone from the card: the room name and one short "Rule banned" line, no rule text
					entry.bossNameLabel.Text = bossPlateText(entry, nil)
					entry.bossLabel.Text = "Rule banned"
				end
				require(script.Parent.RoundSelectRuleIcon).update(entry, (not bannedCard) and shownBoss and shownBoss.id or nil)
			else
				entry.bossLabel.Visible = false
				entry.bossNameLabel.Visible = false
				entry.roomLabel.Visible = true
			end

			fx.setKind(entry, isCurrent and "current" or (isPast and "past" or "future"))

			-- Only the round you're actually on gets buttons.
			entry.selectButton.Visible = isCurrent
			entry.waitPlate.Visible = not isCurrent
			entry.waitPlate.Text = isPast and "Cleared. Well played." or "Play the earlier rounds first"
			entry.skipButton.Visible = isCurrent and (SkipPlate.status(state))
			entry.skipButton.Text = isCurrent and ("<u>" .. SkipPlate.short(state.currentRoundSkipTag) .. "</u>") or "Skip" -- the Tag it gives, before you tap (its tip says what the Tag does)
			require(script.Parent.RoundSelectSkipReason).apply(entry, state, isCurrent)

			-- All three cards share ONE size and the same foot rows (Engine/RoundSelectLayout.offsets); state shows through the ribbon, stamp, stroke and tint.
			local stroke = entry.panel:FindFirstChildOfClass("UIStroke")
			if stroke then
				if isCurrent then
					stroke.Color = Color3.fromRGB(255, 244, 200)
					stroke.Thickness = 2
				elseif isPast then
					stroke.Color = Color3.fromRGB(230, 184, 70)
					stroke.Thickness = 2
				else
					stroke.Color = entry.isBossRound and Color3.fromRGB(140, 30, 30) or entry.accent
					stroke.Thickness = 2
				end
			end
			entry.goldTint.Visible = isPast
			entry.medal.Visible = isPast or isFuture -- a gold check on a cleared card, a padlock on one still locked
			entry.medal.Text = isPast and "✓" or ""
			entry.medal:FindFirstChild("Padlock").Visible = not isPast
			entry.medal.BackgroundColor3 = isPast and Color3.fromRGB(230, 184, 70) or Color3.fromRGB(30, 22, 16)
			entry.medal.BackgroundTransparency = isPast and 0 or 0.15
			entry.medal.TextColor3 = isPast and Color3.fromRGB(70, 44, 10) or Color3.fromRGB(245, 232, 200)
			entry.medal.TextSize = 20
			entry.panel.Size = UDim2.new(0, cardWNow, 0, cardHNow) -- all three cards share one height and bottom edge
		end

		-- Confirmed-skip detection (see lastStageKeyForConfirm's comment
		-- above): the round/night key changed AND the screen you were on
		-- immediately before this render was already "roundSelect" -- the
		-- only way that happens through the shipped UI is a successful
		-- RunState.skipRound (a Select click moves phase to "playing" first,
		-- then "shop", so previousPhase would be "shop" by the time this
		-- screen re-shows after a normal play-through, not "roundSelect").
		--
		-- BUGFIX (independent review): the server doesn't phase-gate
		-- RestartRun/StartRun, so a client firing one of those directly
		-- while sitting on THIS screen could land back on a fresh run's
		-- round 1 with previousPhase still "roundSelect" and a stale
		-- lastTagForConfirm from the old run -- which would otherwise read
		-- as a "confirmed skip" and pop a nonsense reward. Round/night only
		-- ever move FORWARD during normal play/skip, so landing back on
		-- "1-1" from anywhere else can only mean a restart -- never treat
		-- that as a confirmed skip.
		local stageKey = state.night .. "-" .. state.round
		local looksLikeARestart = (stageKey == "1-1" and lastStageKeyForConfirm ~= "1-1")
		if not looksLikeARestart and lastStageKeyForConfirm and stageKey ~= lastStageKeyForConfirm
			and previousPhase == "roundSelect"
			and lastTagForConfirm then
			confirmTagResult(lastTagForConfirm, state.tips - (lastTipsForConfirm or state.tips))
		end
		lastStageKeyForConfirm = stageKey
		lastTagForConfirm = state.currentRoundSkipTag
		lastTipsForConfirm = state.tips
		-- a swiping row (phones) opens on the current round's card, the one with Select
		if lastScrollMet and lastScrollMet.scrolls then
			for i, entry in ipairs(roundPanels) do
				if entry.round == state.round then RowScroll.toCard(panelRow, panelRow.AbsoluteSize.X + 40, panelRow.Parent.AbsoluteSize.Y, i) end
			end
		end
	end

	if addTooltip then
		for _, entry in ipairs(roundPanels) do
			if entry.isBossRound then -- the rule line may end in an ellipsis: hovering it gives the whole rule
				addTooltip(entry.bossLabel, function() return entry.bossLabel.Text end)
			end
			addTooltip(entry.skipButton, function()
				local latestState = getLatestState()
				if latestState and latestState.currentRoundSkipTag then
					return describeTag(latestState.currentRoundSkipTag)
				end
				return "Skip this round for a Tag instead of playing it."
			end, function(pos, size, tipSize, screenSize)
				-- Under Skip (or above the Target plate): the default spot above Skip covered the Select plate.
				local L = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RoundSelectLayout"))
				local sel = entry.selectButton
				local card = {
					skip = { x = pos.X, y = pos.Y, w = size.X, h = size.Y },
					select = { x = sel.AbsolutePosition.X, y = sel.AbsolutePosition.Y, w = sel.AbsoluteSize.X, h = sel.AbsoluteSize.Y },
					target = { x = entry.targetLabel.AbsolutePosition.X, y = entry.targetLabel.AbsolutePosition.Y, w = entry.targetLabel.AbsoluteSize.X, h = entry.targetLabel.AbsoluteSize.Y },
				}
				local x, y = L.tipSpot(screenSize.X, screenSize.Y, card, tipSize.X, tipSize.Y)
				return x, y, "skip tip kept off Select"
			end)
		end
	end

	-- D-pad, arrow keys, A / Return / Space on the Night map: the focus ring walks Select, Skip and the strip; with nothing focused A / Return presses Select
	pcall(function()
		require(script.Parent.GamepadMenuNav).addScope(function() return roundSelectFrame end, function()
			for _, entry in ipairs(roundPanels) do
				local b = entry.selectButton
				if b and b.Visible and b.Active then return b end
			end
			return nil
		end)
	end)
	return {
		roundSelectFrame = roundSelectFrame,
		rebuildRoundSelect = rebuildRoundSelect,
	}
end
