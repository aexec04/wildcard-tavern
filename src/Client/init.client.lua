--[[
	Client/init.client.lua
	A deliberately plain, functional UI so the game is playable and
	publishable this week. It is built entirely in code (no pre-made UI in
	Studio) so it works the moment you sync with Rojo -- swap in your own
	art, fonts, and layout once the loop feels fun. Nothing here is
	precious; feel free to gut this file once you're comfortable in Studio.

	This version adds: a menu screen, a How to Play overlay, card
	hover/select animations, and sound hooks (menu + card clicks + a
	looping background track). See the SoundModule.SOUND_IDS block below -- you need
	to plug in real asset IDs from Roblox's audio library before you'll
	hear anything; the code is ready, the actual sounds are a content
	choice that's up to you two.

	LOCAL VARIABLE BUDGET: this whole file is one big top-level script, not
	broken into separate modules -- and Lua caps a single function at 200
	simultaneously-active local variables. We hit that ceiling once (every
	`local` for every Frame/Button/Label in every overlay all count against
	the SAME budget, forever, for the rest of the file). The fix, used
	throughout below: wrap a self-contained overlay's construction code in
	`do ... end`. Locals declared inside a `do/end` block are freed when the
	block ends, instead of eating into the budget for the rest of the file.
	If something outside the block needs to reach in (e.g. a `refreshX`
	function called from render(), far below), declare that ONE name with
	`local refreshX` BEFORE the `do`, and assign to it (not re-`local`-declare
	it) from inside the block -- see the Poker Hands / Deck Tracker / Unlock
	popup sections for the pattern. When adding a new overlay, wrap its
	construction in `do ... end` from the start rather than waiting to hit
	this ceiling again.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService") -- Game Pass purchase prompts (see Shared/Engine/GamePasses.lua)

local player = Players.LocalPlayer
do -- a card game needs no character: the phone thumbstick and jump button sat on top of the menu and the table, so the touch controls are switched off
	task.spawn(function()
		task.spawn(function() -- may wait a while for the module, so it never holds up the hiding below
			pcall(function()
				require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 15)):GetControls():Disable()
			end)
		end)
		local pg = player:WaitForChild("PlayerGui")
		local function hideTouch(g)
			if g.Name == "TouchGui" and g:IsA("ScreenGui") then
				g.Enabled = false
				g:GetPropertyChangedSignal("Enabled"):Connect(function() if g.Enabled then g.Enabled = false end end)
			end
		end
		for _, g in ipairs(pg:GetChildren()) do hideTouch(g) end
		pg.ChildAdded:Connect(hideTouch)
		local function lockLandscape() -- every screen is laid out for landscape: a phone held upright stays sideways (Roblox leaves it on Sensor, so it is set on purpose and kept)
			if pg.ScreenOrientation ~= Enum.ScreenOrientation.LandscapeSensor then pcall(function() pg.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor end) end
		end
		lockLandscape()
		pg:GetPropertyChangedSignal("ScreenOrientation"):Connect(lockLandscape)
	end)
end
local playerGui = player:WaitForChild("PlayerGui")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local PlayHandRemote = remotes:WaitForChild("PlayHand")
local DiscardRemote = remotes:WaitForChild("Discard")
local BuyPatronRemote = remotes:WaitForChild("BuyPatron")
local SellPatronRemote = remotes:WaitForChild("SellPatron")
local AdvanceRoundRemote = remotes:WaitForChild("AdvanceRound")
-- ROUND SELECT FEATURE: confirm playing the current round, or skip it for
-- its currently-revealed Tag instead (see Client/RoundSelect.lua).
local SelectRoundRemote = remotes:WaitForChild("SelectRound")
local SkipRoundRemote = remotes:WaitForChild("SkipRound")
local RestartRunRemote = remotes:WaitForChild("RestartRun")
local StartRunRemote = remotes:WaitForChild("StartRun")
local StateUpdatedRemote = remotes:WaitForChild("StateUpdated")
-- PHASE 1B (Recipes UI)
local BuyRecipeRemote = remotes:WaitForChild("BuyRecipe") -- kept for direct engine use; no UI calls this anymore, see PHASE 1C below
local UseRecipeRemote = remotes:WaitForChild("UseRecipe")
-- PHASE 1C (shop randomization: Reroll/Packs/House Passes)
local RerollShopRemote = remotes:WaitForChild("RerollShop")
local BuyPackRemote = remotes:WaitForChild("BuyPack")
local ResolvePackRemote = remotes:WaitForChild("ResolvePack")
local BuyHousePassRemote = remotes:WaitForChild("BuyHousePass")

-- Real-money Robux Game Passes (see Shared/Engine/GamePasses.lua) -- static
-- content read straight from Shared, static content read straight from Shared.
local GamePasses = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("GamePasses"))
-- FEATURE 4 (Road Ahead / Journey overlay) needs the target-score formula,
-- which already exists in RunState -- no engine changes needed.
local RunStateEngine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RunState"))
-- FEATURE 5 (worked scoring examples in How to Play) runs real example
-- hands through the actual engine so the numbers shown are never stale.
local HandEvaluator = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HandEvaluator"))
local Scoring = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Scoring"))
-- FEATURE 7 (Deck Tracker) needs Deck.RankOrder + reads state.deckCounts
-- (already serialized server-side in the Boss Rounds/Deck Variants batch).
local Deck = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Deck"))
-- FEATURE 8 (Run Setup) needs these to build the variant/difficulty picker.
local DeckVariants = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("DeckVariants"))
local DifficultyTiers = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("DifficultyTiers"))
-- FEATURE 9 (Boss Round awareness) needs this for the Journey pip coloring.
local BossRounds = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("BossRounds"))
-- FEATURE 11 (Collection Gallery) needs the full Patron catalog to show
-- locked ("???") entries for ones not owned yet -- the server only sends
-- OWNED patrons over the state payload.
local Patrons = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Patrons"))
-- PHASE 1B (Recipes UI): Recipes.HouseRecipes/MenuRecipes/SecretRecipes are
-- static content, same "client reads the catalog directly" pattern as
-- Patrons above -- the server only sends which ones are OWNED.
local Recipes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Recipes"))
-- PHASE 1B (hand visual treatment): need Card.Garnishes/Specials/Stamps'
-- icon fields to show a small corner badge on modified cards in the hand.
local Card = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Card"))
-- PHASE 2 (My House Passes display): HousePasses.Definitions is static
-- content, same "client reads the catalog directly" pattern as
-- Patrons/Recipes above -- the server only sends which ids are owned
-- (state.housePassIds, already shipped since Phase 1c but unused client-side
-- until now).
local HousePasses = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HousePasses"))

-- Declared up here (not down by the rest of "Client-side state" below) so
-- ANY overlay's refresh function -- including ones built inside a do/end
-- block for the local-variable budget -- can read the latest server state
-- without needing its own forward-declare dance for it. This is what the
-- Deck Tracker / Poker Hands reference bug (fixed earlier) was fighting
-- around; moving this one declaration up avoids that whole category of bug
-- for every overlay from here on, including the new Journey map below.
local latestState = nil

-- The UI uses one fixed palette (Client/Palette.lua). Declared up here so
-- every overlay can read it (same reasoning as latestState).
local currentTheme = require(script.Palette)

local RANK_NAMES = {
	[2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6", [7] = "7", [8] = "8", [9] = "9", [10] = "10",
	[11] = "J", [12] = "Q", [13] = "K", [14] = "A",
}
local SUIT_SYMBOLS = { Hearts = "♥", Diamonds = "♦", Clubs = "♣", Spades = "♠" }
local RED_SUITS = { Hearts = true, Diamonds = true }
local SUIT_DISPLAY_ORDER = { "Spades", "Hearts", "Clubs", "Diamonds" }

-- ===== Sound =====
-- Extracted into Client/Sound.lua (asset IDs and the "why this default
-- track" note now live there too). Nearly everything below takes
-- SoundModule.playSfx/SoundModule.playClickSfx/SoundModule.SOUND_IDS as deps, so this is required first.
local SoundModule = require(script.Sound)({
	SoundService = SoundService,
})
require(script.Cue).set(SoundModule.playCue) -- named cues (Engine/SoundIds) for any module
require(script.Cue).setExtras({ coinCascade = SoundModule.coinCascade, sting = SoundModule.playSting, duck = SoundModule.duckMusic, audition = SoundModule.auditionCue })
-- VOLUME_STEPS (the old loud/quiet/mute click-to-cycle table) is gone --
-- volumeButton opens VolumePanel.lua's real slider panel now instead of
-- cycling, so only the icon table + its initial index are still needed
-- (for the button's starting glyph; VolumePanel.lua takes it from here).

-- Title theme starts the instant the game loads (the main menu is visible
-- from the very first frame -- see Client/Menu.lua) -- everything after
-- this point that leaves the menu (either button below) hands music
-- control off to render()'s own SoundModule.setMusicTrack call, which switches to
-- gameplay/boss/shop based on live state every time it's called.
SoundModule.setMusicTrack("title")

-- ===== Visual + stepper-row helpers =====
-- Extracted into Client/VisualHelpers.lua. Required right after Sound.lua
-- since VisualHelpersModule.makeStepperRow needs SoundModule.playClickSfx. Nearly every overlay module
-- below takes VisualHelpersModule.tweenTo/VisualHelpersModule.polishPanel/VisualHelpersModule.polishButton/VisualHelpersModule.roundCorner/VisualHelpersModule.addSoftShadow
-- as deps.
local VisualHelpersModule = require(script.VisualHelpers)({
	TweenService = TweenService,
	UserInputService = UserInputService,
	playClickSfx = SoundModule.playClickSfx,
})
-- POLISH PASS (post-Phase-7): generic modal pop-in/out + the two small
-- "react to a value changing" pulses, see VisualHelpers.lua's own header
-- comment for what each is for and why they're split the way they are.
-- POLISH PASS Batch 2: button hover/press feedback + a one-shot staggered
-- reveal for a list of instances (Menu.lua's load-in, Shop.lua's offer rows).

-- ===== Root UI =====

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "GameUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = playerGui
do -- touch/phone pass (safe area, 14px text, 44px taps); no-op on desktop
	pcall(function() require(script.PhoneUI).install(screenGui) end)
end

-- REFERENCE-MATCH PASS (Nov 1 2026): the reference mockup uses a warm
-- book-style serif everywhere; the game used Gotham (a modern sans) in
-- ~180 separate places across every Client module. Rather than touch all
-- of them, swap any Gotham-family font on anything inside this ScreenGui
-- to Merriweather, both for what already exists and for everything
-- created later (cards, shop rows, popups...). task.defer runs the swap
-- after the creating code has finished setting its properties. Wrapped in
-- do...end -- this file is at Lua's 200-local ceiling.
do
	local serif = "rbxasset://fonts/families/Merriweather.json"
	local fontSwap = {
		[Enum.Font.Gotham] = Font.new(serif, Enum.FontWeight.Regular),
		[Enum.Font.GothamMedium] = Font.new(serif, Enum.FontWeight.Regular),
		[Enum.Font.GothamBold] = Font.new(serif, Enum.FontWeight.Bold),
		[Enum.Font.GothamBlack] = Font.new(serif, Enum.FontWeight.Heavy),
	}
	local function swapFont(instance)
		if instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox") then
			local replacement = fontSwap[instance.Font]
			if replacement then
				instance.FontFace = replacement
			end
		end
	end
	for _, descendant in ipairs(screenGui:GetDescendants()) do
		swapFont(descendant)
	end
	screenGui.DescendantAdded:Connect(function(descendant)
		task.defer(swapFont, descendant)
	end)
end

local root = Instance.new("Frame")
root.Name = "GameRoot"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.fromRGB(24, 18, 14) -- warm dark "tavern" backdrop
root.BorderSizePixel = 0
root.Visible = false -- hidden until the player presses Play on the menu
root.Parent = screenGui

-- ART (Nov 1 2026): the actual gameplay backdrop -- see
-- Client/ArtAssets.lua's gameplayBackground for the full story. Same
-- placeholder-safe pattern as Menu.lua's menuBackgroundArt: image stays
-- fully transparent-backed, root's own flat BackgroundColor3 above is
-- the fallback for as long as this is still "rbxassetid://0", and
-- ZIndex 0 guarantees it sits behind every other root-level child
-- (SidebarModule.sidebar is ZIndex 2, everything else defaults to ZIndex 1) no
-- matter what order they're created in.
local gameBackgroundArt = Instance.new("ImageLabel")
gameBackgroundArt.Name = "GameBackgroundArt"
gameBackgroundArt.Size = UDim2.fromScale(1, 1)
-- BUGFIX (reference-match pass, round 2): this ScreenGui never sets
-- ZIndexBehavior, so it uses Global layering -- and in Global mode a
-- ZIndex-0 child draws UNDER its ZIndex-1 parent's own fill. root's
-- opaque brown was painting right over this image (and over the hand
-- tray CardFace.lua hangs off it). Fix: root itself is now see-through,
-- and the flat fallback color lives on this ImageLabel's own background
-- instead (an ImageLabel draws its background first, image on top), so a
-- placeholder/failed image still shows the same flat brown as before.
gameBackgroundArt.BackgroundColor3 = Color3.fromRGB(24, 18, 14)
gameBackgroundArt.BackgroundTransparency = 0
gameBackgroundArt.BorderSizePixel = 0
gameBackgroundArt.ScaleType = Enum.ScaleType.Crop
gameBackgroundArt.Image = require(script.ArtAssets).gameplayBackground or "rbxassetid://0"
gameBackgroundArt.ZIndex = 0
-- Slight dim so the warm art reads as a backdrop and never fights the
-- cream UI text on top of it (the reference's room is fairly dark).
gameBackgroundArt.ImageColor3 = Color3.fromRGB(215, 205, 195)
gameBackgroundArt.Parent = root
-- Per-round scene art over the default backdrop (falls back to it while ids are missing).
do
	require(script.GameplayScene).init({
		root = root,
		gameBackgroundArt = gameBackgroundArt,
		playSfx = SoundModule.playSfx,
		soundId = SoundModule.SOUND_IDS.cardToggle, -- soft whoosh-like rub, played quietly
	})
end
root.BackgroundTransparency = 1
-- (Removed Nov 1 2026: a ContentProvider:PreloadAsync check used to swap
-- this to a blurry thumbnail on "Failure" -- but PreloadAsync reports
-- Failure even for images that load fine, so it was blanking good art.)

-- ----- Left SidebarModule.sidebar: round/blind info -----
-- Extracted into Client/Sidebar.lua (round/blind labels, Patron slot row,
-- score preview box). SidebarModule.SIDEBAR_WIDTH/labels/SidebarModule.patronSlots come back out since
-- render() and refreshScorePreview() below still drive them every frame.
local SidebarModule = require(script.Sidebar)({
	root = root,
	polishPanel = VisualHelpersModule.polishPanel,
	roundCorner = VisualHelpersModule.roundCorner,
	Patrons = Patrons,
})

-- ----- Help (?) and mute buttons, top-right corner -----

-- CORNER ICON SET (Oct 25 2026): one top-level local, same reasoning as
-- SidebarModule etc. just above -- read by makeCornerButton AND by every
-- corner-button call site below it (6 separate reads), so it can't be an
-- inline single-use require the way DeckWidget.lua's own ArtAssets read
-- further down is. Settings.lua's 2 icon buttons (How to Play,
-- Leaderboards) read ArtAssets.lua independently with their own
-- require(script.Parent.ArtAssets) instead of taking this as a dep --
-- same self-contained-module pattern Settings.lua already uses for
-- OverlayManager just above its own buttons.
local ArtAssetsModule = require(script.ArtAssets)

local function makeCornerButton(text, order, iconId, key)
	-- Feature flag (Engine/FeatureFlags): a hidden feature gets a detached, invisible button, so nothing is created in the row and the
	-- opener wired to it can never fire.
	if key and not require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("FeatureFlags")).cornerIcon(key) then
		local off = Instance.new("TextButton")
		off.Name = "Hidden_" .. key
		off.Visible = false
		off.Active = false
		return off
	end
	-- Corner buttons live in one right-aligned UIListLayout row, so a
	-- hidden or removed button closes up instead of leaving a gap. `order`
	-- is the LayoutOrder (1 = leftmost). Only buttons are parented to the
	-- row; all ornaments live inside each button.
	local row = root:FindFirstChild("CornerIconRow")
	if not row then
		row = Instance.new("Frame")
		row.Name = "CornerIconRow"
		row.AnchorPoint = Vector2.new(1, 0)
		row.Position = UDim2.new(1, -16, 0, 12)
		row.Size = UDim2.new(0, 0, 0, 54)
		row.AutomaticSize = Enum.AutomaticSize.X
		row.BackgroundTransparency = 1
		row.ZIndex = 5
		row.Parent = root
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		layout.VerticalAlignment = Enum.VerticalAlignment.Center
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 10)
		layout.Parent = row
	end
	local hasIcon = iconId and iconId ~= "rbxassetid://0"
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0, 54, 0, 54)
	button.LayoutOrder = order
	button.Font = Enum.Font.GothamBold
	button.TextSize = 24
	button.Text = hasIcon and "" or text
	button.BackgroundColor3 = Color3.fromRGB(38, 26, 16)
	button.TextColor3 = Color3.fromRGB(250, 240, 220)
	button.TextTransparency = 0
	button.TextStrokeTransparency = 1
	button.ZIndex = 5
	button.Parent = row
	VisualHelpersModule.polishButton(button, 27)
	-- Ring matched to the SidebarModule.sidebar frame (bronze outer line + the shared
	-- gold inner rim), thinner than before.
	local rim = button:FindFirstChildOfClass("UIStroke")
	if rim then
		rim.Color = Color3.fromRGB(168, 128, 66)
		rim.Thickness = 2
		rim.Transparency = 0
	end

	-- Optional icon image (a real id; rbxassetid://0 keeps the text glyph).
	-- Named "Icon" so VolumePanel can dim it for the muted look.
	if hasIcon then
		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.Size = UDim2.new(0, 40, 0, 40)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.BackgroundTransparency = 1
		icon.Image = iconId
		icon.ScaleType = Enum.ScaleType.Crop
		icon.ZIndex = 6
		icon.Parent = button
		-- Full-radius corner: clips the image to a circle inside the ring.
		local iconCorner = Instance.new("UICorner")
		iconCorner.CornerRadius = UDim.new(0.5, 0)
		iconCorner.Parent = icon
	end

	return button
end

local volumeButton = makeCornerButton(SoundModule.VOLUME_ICONS[SoundModule.volumeStepIndex], 5, ArtAssetsModule.cornerIconVolume, "volume")
-- CORNER ROW CLEANUP: no "?" (How to Play) or "🏆" (Leaderboards) corner
-- icons anymore -- both moved into the Settings panel (see Settings.lua),
-- and everything right of Volume shifted 50px to close the gap.
local journeyButton = makeCornerButton("🗺", 4, ArtAssetsModule.cornerIconJourney, "journey")
local handRefButton = makeCornerButton("📖", 3, ArtAssetsModule.cornerIconHandReference, "handRef")
-- No corner button for the Deck Tracker anymore -- the blue deck widget
-- (bottom-right) is clickable and opens it directly instead (see
-- DeckWidgetModule.deckWidgetButton). Settings/Collection shifted left by 50px to close
-- the gap left behind.
local settingsButton = makeCornerButton("⚙", 2, ArtAssetsModule.cornerIconSettings, "settings")
local collectionButton = makeCornerButton("📔", 1, ArtAssetsModule.cornerIconCollection, "collection")
collectionButton.Visible = false -- the table has no corner icon: Collection opens from the gear menu row and the Menu Tome
for piece, b in pairs({ btn_volume = volumeButton, btn_journey = journeyButton, btn_hand_ref = handRefButton, btn_settings = settingsButton, btn_collection = collectionButton }) do
	pcall(require(script.HudTheme).styleIcon, b, piece) -- ring, glow, disc tint and motif (or the painted kit button) follow the equipped Card Set
end

-- ----- Generic hover tooltip -----
-- Ahmed: "whenever you hover over a button any UI, it should give you the
-- name of what it does." One shared label, repositioned/retexted for
-- whichever button is currently hovered, instead of a separate Instance
-- per button.
local addTooltip
do

-- The one shared tooltip (single outer border, padding, max width with wrapping): Client/Tooltip.lua.
-- align "left": the tooltip's right edge lines up with the button's right edge (buttons near the right
-- screen edge). Text can be a string or a zero-arg function evaluated on each hover.
addTooltip = require(script.Tooltip).new(screenGui).attach
pcall(function() -- the board's rule slot shows one line: hovering it gives the whole rule (PlayBoardHud keeps it in RuleTooltip)
	local slot = SidebarModule.blindInfoLabel.Parent
	addTooltip(slot, function() return slot:GetAttribute("RuleTooltip") or SidebarModule.blindInfoLabel.Text end, function(pos, size, tipSize)
		return pos.X + size.X + 64, pos.Y + (size.Y - tipSize.Y) / 2 -- right of the board's frame post, level with the slot, never over the board
	end)
end)

addTooltip(volumeButton, "Volume", "left")
addTooltip(journeyButton, "Journey", "left")
addTooltip(handRefButton, "Poker Hands reference", "left")
addTooltip(settingsButton, "Settings", "left")
addTooltip(collectionButton, "Collection", "left")

end -- Generic hover tooltip

-- Sidebar Patron slot tooltips: slot i shows whichever Patron currently
-- sits in seat i of YOUR table (state.ownedPatrons[i]), not a fixed
-- roster entry -- that changes as you buy/sell, so this has to be a
-- function (not a plain string) re-evaluated fresh every hover, via
-- latestState, rather than bound once at construction time.
for i = 1, SidebarModule.MAX_SIDEBAR_PATRON_SLOTS do
	local slot = SidebarModule.patronSlots[i]
	if slot then
		addTooltip(slot.frame, function()
			local owned = latestState and latestState.ownedPatrons and latestState.ownedPatrons[i]
			if owned then
				return string.format("%s\n%s", owned.name, owned.description)
			end
			return require(ReplicatedStorage.Shared.Engine.EmptyStates).hint("seat")
		end)
	end
end

-- ===== Message banner (hand result / round result) =====
-- Extracted into Client/MessageBanner.lua. showWarning is passed as a dep
-- into Shop.lua below, so it comes back out of the require()
-- call. (The old persistent Boss Round banner is gone -- see
-- MessageBanner.lua's header.)
local MessageBannerModule = require(script.MessageBanner)({
	SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH,
	root = root,
	polishPanel = VisualHelpersModule.polishPanel,
	tweenTo = VisualHelpersModule.tweenTo,
})
local showWarning = MessageBannerModule.showWarning

-- ----- Hand area -----

-- 110px reserved on the right so a full hand of cards never fans out under
-- the deck-remaining widget added further down (bottom-right, ~94px wide
-- including its margin).
local handFrame = Instance.new("Frame")
handFrame.Name = "HandFrame"
-- REFERENCE-MATCH PASS: taller (cards are bigger now, see
-- Client/CardFace.lua) and lifted so there's breathing room above the
-- action buttons; 150px reserved on the right for the bigger deck widget.
handFrame.Size = UDim2.new(1, -(SidebarModule.SIDEBAR_WIDTH + 40 + 150), 0, 176)
handFrame.Position = UDim2.new(0, SidebarModule.SIDEBAR_WIDTH + 20, 1, -272)
handFrame.BackgroundTransparency = 1
handFrame.Parent = root

local handLayout = Instance.new("UIListLayout")
handLayout.FillDirection = Enum.FillDirection.Horizontal
handLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
handLayout.VerticalAlignment = Enum.VerticalAlignment.Center
handLayout.Padding = UDim.new(0, 6) -- same as HandSizing.GAP and CardFace CARD_GAP
-- Explicit: UIListLayout's default SortOrder can be Name, which ignores
-- the slots' LayoutOrder (same bug class as Shop.lua's Phase 1c fix).
handLayout.SortOrder = Enum.SortOrder.LayoutOrder
handLayout.Parent = handFrame

-- ----- Action buttons -----

local actionFrame = Instance.new("Frame")
actionFrame.Name = "Actions"
actionFrame.Size = UDim2.new(1, -(SidebarModule.SIDEBAR_WIDTH + 40 + 150), 0, 54)
actionFrame.Position = UDim2.new(0, SidebarModule.SIDEBAR_WIDTH + 20, 1, -80)
actionFrame.BackgroundTransparency = 1
actionFrame.Parent = root

local actionLayout = Instance.new("UIListLayout")
actionLayout.FillDirection = Enum.FillDirection.Horizontal
actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
actionLayout.Padding = UDim.new(0, 20)
-- Explicit LayoutOrder sorting: with the default (Name) sort, the Sort
-- group ("Frame") and its "Sort:" caption ("TextLabel" sorts after
-- "TextButton") landed in accidental positions -- that's why the caption
-- showed up AFTER the Rank/Suit buttons. Now: [Sort: Rank Suit] [Play
-- Hand] [Discard], left to right.
actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
actionLayout.Parent = actionFrame

local function makeActionButton(text, role)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0, 200, 1, 0)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 20
	button.Text = text
	button.BackgroundColor3 = Color3.fromRGB(56, 37, 20)
	button.TextColor3 = Color3.fromRGB(250, 240, 220)
	button.Parent = actionFrame
	VisualHelpersModule.polishButton(button, 8)
	-- Code-drawn themed base (Client/HudTheme.lua): solid rounded fill, two rings in the Card Set accent, Color-only
	-- gradient, hover and pressed states; text always sits on the solid base. The painted plate is no longer used here.
	button.ZIndex = 2
	require(script.HudTheme).styleAction(button, role)
	return button
end

local playButton = makeActionButton("Play Hand", "play")
playButton.LayoutOrder = 1
-- (no tooltip: the label already says Play Hand)

-- LAYOUT FEATURE 4: Sort Hand (Rank/Suit), between Play Hand and Discard --
-- purely a client-side DISPLAY order (see sortedHandIndices + rebuildHand
-- further down). It never touches the server's actual hand array, so
-- there's no risk of the visual order and the real card-selection indices
-- (used by PlayHand/Discard) drifting apart.
local handSortMode = nil -- nil (as dealt) | "rank" | "suit"

-- Forward-declared for the same reason as the other refresh* functions --
-- assigned further down once rebuildHand/latestState exist.
local refreshHandSort

-- Wrapped in do...end per the LOCAL VARIABLE BUDGET note up top -- nothing
-- built in here needs to be reachable from outside except handSortMode and
-- refreshHandSort, both already forward-declared above.
local Shop -- forward declaration: the sort handlers below use it; assigned where Shop.lua is required
do

local sortFrame = Instance.new("Frame")
sortFrame.Size = UDim2.new(0, 214, 1, 0)
sortFrame.BackgroundTransparency = 1
sortFrame.LayoutOrder = 0
sortFrame.Parent = actionFrame

local sortFrameLayout = Instance.new("UIListLayout")
sortFrameLayout.FillDirection = Enum.FillDirection.Horizontal
sortFrameLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
sortFrameLayout.VerticalAlignment = Enum.VerticalAlignment.Center
sortFrameLayout.Padding = UDim.new(0, 8)
sortFrameLayout.SortOrder = Enum.SortOrder.LayoutOrder
sortFrameLayout.Parent = sortFrame

-- User feedback: "make it more obvious that it's sorting buttons" -- a
-- small "Sort:" caption to the left of the two buttons, so they don't read
-- as two random unlabeled buttons.
local sortCaptionLabel = Instance.new("TextLabel")
sortCaptionLabel.Size = UDim2.new(0, 46, 1, 0)
sortCaptionLabel.BackgroundTransparency = 1
sortCaptionLabel.Font = Enum.Font.Gotham
sortCaptionLabel.TextSize = 17
sortCaptionLabel.TextColor3 = Color3.fromRGB(220, 210, 190)
sortCaptionLabel.Text = "Sort:"
sortCaptionLabel.LayoutOrder = 1
sortCaptionLabel.Parent = sortFrame

-- One segmented Rank | Suit toggle in the Card Set colours (Client/SortToggle.lua) replaces the two old buttons.
local sortToggle
local function refreshSortButtonHighlight()
	if sortToggle then sortToggle.setMode(handSortMode) end
end

local function applyHandSortMode(mode)
	handSortMode = mode
	refreshSortButtonHighlight()
	if refreshHandSort then
		local glide = script.SortGlideFX -- cards slide from their old place to the sorted one (none in Calm mode)
		local before = require(glide).capture(handFrame)
		refreshHandSort()
		require(glide).play(handFrame, before)
	end
end

sortToggle = require(script.SortToggle).build(sortFrame, function(mode)
	if not Shop.tutorial.allows("sort") then return end
	SoundModule.playClickSfx(0.35)
	applyHandSortMode(mode)
end)

require(script.TableKeys).actions.sort = function(mode) -- R sorts by rank, S by suit (the same two modes as the toggle); no mode cycles
	if not Shop.tutorial.allows("sort") then return end
	SoundModule.playClickSfx(0.35)
	applyHandSortMode((mode == "rank" or mode == "suit") and mode or (handSortMode == "rank" and "suit" or "rank"))
end

end -- do (Sort Hand buttons)

local discardButton = makeActionButton("Discard", "discard")
discardButton.LayoutOrder = 3
-- (no tooltip: the label already says Discard)

-- ===== Deck-remaining widget, bottom-right =====
-- Extracted into Client/DeckWidget.lua. DeckWidgetModule.deckCountLabel is driven every
-- render() call, and DeckWidgetModule.deckWidgetButton is passed as a dep into
-- DeckTracker.lua below, so both come back out of the require() call.
local DeckWidgetModule = require(script.DeckWidget)({
	root = root,
	polishPanel = VisualHelpersModule.polishPanel,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	addTooltip = addTooltip,
	roundCorner = VisualHelpersModule.roundCorner,
	-- CARD ART: DeckWidget.lua reads cardBackTemplate off this. Inline
	-- require(), not a new top-level local, same reasoning as everywhere
	-- else that reads ArtAssets.lua in this file.
	ArtAssetsModule = require(script.ArtAssets),
})

-- deckCounts is [suit][rank] = count (see Deck.remainingCounts) -- sum it
-- up rather than hardcoding suit/rank names, so it stays correct even if
-- the engine's card set ever changes.
local function countRemainingInDeck(deckCounts)
	local total = 0
	if not deckCounts then
		return total
	end
	for _, suitCounts in pairs(deckCounts) do
		for _, count in pairs(suitCounts) do
			total = total + count
		end
	end
	return total
end

-- ===== Particle burst (SCORING JUICE) =====
-- Extracted into Client/ParticleBurst.lua. Only ScorePopup.lua uses it right
-- now, so nothing needs to come back out of the require() call besides the
-- module table itself, passed straight through as a dep below.
local ParticleBurstModule = require(script.ParticleBurst)({
	screenGui = screenGui,
	tweenTo = VisualHelpersModule.tweenTo,
})

-- Boss fight presence (portrait, HP bar, hit reactions); visual only, driven by render().
do
	-- Live characters (prototype): a click-through ViewportFrame under the boss plaque and the hand.
	local okStage, stageErr = pcall(function()
		require(script.CharacterStage).init({ root = root, SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH }).prewarm() -- build the avatar at menu time
	end)
	if not okStage then
		warn("[Client] CharacterStage failed to build: " .. tostring(stageErr))
	end
	pcall(function() require(script.AccessibilityFX).init(screenGui) end) -- Larger Text (Settings), no new locals here
	pcall(function() require(script.FirstTimeHints).init(screenGui) end) -- first time hint bubbles
	pcall(function() require(script.SpectatePanel).init({ screenGui = screenGui, particleBurst = ParticleBurstModule.burst }) end) -- watch a friend (same server)
	require(script.BossFight).init({
		root = root,
		SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH,
		burst = ParticleBurstModule.burst,
		screenShake = VisualHelpersModule.screenShake,
		playThump = function() SoundModule.playPitched(SoundModule.payoutThudSound, 0.4, 0.7) end,
		playFanfare = function() SoundModule.playCue("win") end,
		music = SoundModule.backgroundMusic,
	})
	require(script.EndlessChips).init({ root = root, addTooltip = addTooltip }) -- Crowd Rule chips and banner (Endless)
	require(script.BlessingChip).init({ root = root, addTooltip = addTooltip }) -- blessing and curse chip under the sidebar
	require(script.SidebarTheme).init(root) -- left HUD panel follows the Card Set
end

-- ===== Score popup: chips x mult animation on Play Hand =====
-- Extracted into Client/ScorePopup.lua. ScorePopupModule.showScorePopup is called from
-- playButton's click handler elsewhere in this file, so it comes back out
-- of the require() call. SCORING JUICE: now takes the escalating-pitch SFX/
-- screen shake/particle burst deps too, since it plays back preview.breakdown
-- (see Scoring.lua) as a sequenced chips/mult/xmult reveal instead of just
-- flashing the final numbers once.
local ScorePopupModule = require(script.ScorePopup)({
	root = root,
	tweenTo = VisualHelpersModule.tweenTo,
	screenShake = VisualHelpersModule.screenShake,
	particleBurst = ParticleBurstModule.burst,
	playPitched = SoundModule.playPitched,
	chipTickSound = SoundModule.chipTickSound,
	multTickSound = SoundModule.multTickSound,
	xmultTickSound = SoundModule.xmultTickSound,
	payoutThudSound = SoundModule.payoutThudSound,
	-- SCORING JUICE, full choreography pass: played-card ghosts drop off
	-- toward this (bottom-right, see Client/DeckWidget.lua) at the end of
	-- the reveal, mirroring how a fresh hand deals IN from the same spot
	-- (see rebuildHand's LAYOUT FEATURE 8) -- symmetric "cards live here"
	-- landmark instead of just flying off an arbitrary screen edge.
	deckWidgetButton = DeckWidgetModule.deckWidgetButton,
	-- QoL Game Pass (Fast Forward, Phase 9): reads latestState fresh every
	-- call (a live getter, not a one-time snapshot) -- ownership can flip
	-- true mid-session the moment a purchase resolves (see
	-- Server/init.server.lua's PromptGamePassPurchaseFinished handler).
	-- Inlined here rather than a separate named top-level helper -- this
	-- is its only use site, and this file sits right at Lua's
	-- 200-local-per-chunk ceiling.
	hasFastForwardPass = function()
		return latestState ~= nil and latestState.ownedGamePassIds ~= nil and table.find(latestState.ownedGamePassIds, "fast_forward") ~= nil
	end,
})

-- ===== PHASE A (Spectacle pass, see claude/mind-blowing-plan.md) =====
-- Boss Intro (a one-shot "arrival" beat the first time a new Boss Round
-- shows up) + Run Recap (tracks the biggest hand played so far this run,
-- for GameOver's recap) -- merged into ONE module/require on purpose, see
-- PhaseA.lua's header: this file is already right at Lua's
-- 200-local-per-chunk ceiling, and 2 separate top-level locals for these
-- tipped it over (confirmed) where 1 doesn't.
local PhaseAModule = require(script.PhaseA)({
	root = root,
	tweenTo = VisualHelpersModule.tweenTo,
	screenShake = VisualHelpersModule.screenShake,
	playPitched = SoundModule.playPitched,
	payoutThudSound = SoundModule.payoutThudSound,
})

-- ===== PHASE B (Alive & Social pass, see claude/mind-blowing-plan.md) =====
-- Live Leaderboard Ticker + Friend Presence -- both purely ambient corner
-- panels, driven entirely by their own RemoteEvents (server broadcasts/
-- pushes, this file never requests anything) -- merged into ONE module/
-- require for the same 200-local-per-chunk reason as PhaseA above. Its
-- return value is intentionally unused ({} -- see PhaseB.lua's header);
-- requiring it is all that's needed to stand both panels up.
require(script.PhaseB)({
	root = root,
	remotes = remotes,
})

-- ===== Confirm dialog (generic, reusable) =====
-- Extracted into Client/ConfirmDialog.lua. ConfirmDialogModule.showConfirmDialog is passed as a
-- dep into Shop.lua below, so it comes back out of the require() call.
local ConfirmDialogModule = require(script.ConfirmDialog)({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})

-- ----- Shop overlay -----
-- Extracted into Client/Shop.lua (see that file for the deps list and the
-- full breakdown of what it builds) -- this is the first piece pulled out
-- as the client script gets split into smaller, per-feature files. It's a
-- ModuleScript, so it can't see this script's locals directly; everything
-- it needs is passed in explicitly via the deps table below. It hands back
-- Shop.shopFrame/Shop.nextRoundButton (still needed here for theme tweening and for
-- Shop.nextRoundButton's click handler, both wired further down) and the two
-- rebuild functions (called from render() whenever the shop's contents
-- need to refresh).
Shop = require(script.Shop)({
	root = root,
	SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH,
	polishPanel = VisualHelpersModule.polishPanel,
	shopBackgroundImage = require(script.ArtAssets).shopBackground,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	showWarning = showWarning,
	showConfirmDialog = ConfirmDialogModule.showConfirmDialog,
	playClickSfx = SoundModule.playClickSfx,
	playSfx = SoundModule.playSfx,
	SOUND_IDS = SoundModule.SOUND_IDS,
	Patrons = Patrons,
	Recipes = Recipes,
	HousePasses = HousePasses,
	BuyPatronRemote = BuyPatronRemote,
	SellPatronRemote = SellPatronRemote,
	MovePatronRemote = remotes:WaitForChild("MovePatron"),
	UndoSellPatronRemote = remotes:WaitForChild("UndoSellPatron"),
	UseRecipeRemote = UseRecipeRemote,
	RerollShopRemote = RerollShopRemote,
	BuyPackRemote = BuyPackRemote,
	ResolvePackRemote = ResolvePackRemote,
	BuyHousePassRemote = BuyHousePassRemote,
	RANK_NAMES = RANK_NAMES,
	SUIT_SYMBOLS = SUIT_SYMBOLS,
	-- latestState is REASSIGNED (not mutated) each render() call, so Shop
	-- needs a live getter, not a value snapshotted once at construction time.
	getLatestState = function()
		return latestState
	end,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
	revealStagger = VisualHelpersModule.revealStagger,
	popScale = VisualHelpersModule.popScale,
	particleBurst = ParticleBurstModule.burst,
	addTooltip = addTooltip, -- art cards show their rules text in the shared hover tooltip
	-- INTERACTIVE TUTORIAL: see this file's own "INTERACTIVE TUTORIAL"
	-- comment further down (just above Menu.lua's require) for why TutorialWalkthrough.lua is required FROM INSIDE
	-- Shop.lua instead of getting its own top-level local here.
	tweenTo = VisualHelpersModule.tweenTo,
	handFrame = handFrame,
	playButton = playButton,
	discardButton = discardButton,
	sidebarScoreBox = SidebarModule.scoreBox,
	sidebarTipsBox = SidebarModule.tipsBox,
	sidebarHandsDiscardsBox = SidebarModule.handsDiscardsBox,
	sidebarPatronsBox = SidebarModule.patronsInset,
	MarkTutorialSeenRemote = remotes:WaitForChild("MarkTutorialSeen"),
})
local closeRecipeTargetPanel = Shop.closeTargetPanel

-- ===== Game over overlay + Menu screen =====
-- Extracted into Client/GameOver.lua and Client/Menu.lua. and
-- render() further down still need GameOverPanel.gameOverFrame/GameOverPanel.playAgainButton, and the
-- menu buttons are needed both by the "Menu -> game transition" glue right
-- below and as deps into HowToPlay.lua/Journey.lua/RunSetup.lua (which wire
-- their own click handlers onto the menu buttons), so everything comes
-- back out of both require() calls.
-- Run Over is built on its first need (a run ending), not at startup: the shell is all the hub and InputGuard see until then, its
-- Visible is mirrored onto the real frame, and the three button handlers wired below are replayed onto the real buttons once built.
local GameOverPanel = (function()
	local shell = Instance.new("Frame")
	shell.Name = "GameOverShell"
	shell.Size = UDim2.fromOffset(0, 0)
	shell.BackgroundTransparency = 1
	shell.BorderSizePixel = 0
	shell.Active = false
	shell.Visible = false
	shell.Parent = root
	local api, wired = { gameOverFrame = shell }, {}
	local function standIn(key)
		wired[key] = {}
		return { MouseButton1Click = { Connect = function(_, fn) table.insert(wired[key], fn) end } }
	end
	api.playAgainButton, api.tavernButton, api.continueButton = standIn("playAgainButton"), standIn("tavernButton"), standIn("continueButton")
	local function ensure()
		if api.real then return api.real end
		api.real = require(script.GameOver)({
			root = root,
			polishPanel = VisualHelpersModule.polishPanel,
			polishButton = VisualHelpersModule.polishButton,
			gameOverWinBackgroundImage = require(script.ArtAssets).gameOverWinBackground,
			addSoftShadow = VisualHelpersModule.addSoftShadow,
			tweenTo = VisualHelpersModule.tweenTo,
			-- Win/loss sound (Phase 14 fix): this panel played nothing before.
			playSfx = SoundModule.playSfx,
			SOUND_IDS = SoundModule.SOUND_IDS,
			-- the one Run Over screen also carries the old Run Summary actions
			playClick = SoundModule.playClickSfx,
			saveBadge = function() remotes:WaitForChild("SaveBadge"):FireServer() end,
			makeSeed = function() return remotes:WaitForChild("MakeChallengeSeed"):InvokeServer() end, -- Challenge a friend
		})
		for key, list in pairs(wired) do
			for _, fn in ipairs(list) do api.real[key].MouseButton1Click:Connect(fn) end
		end
		api.real.gameOverFrame.Visible = shell.Visible
		return api.real
	end
	function api.refreshGameOver(...) return ensure().refreshGameOver(...) end
	api.ensure = ensure
	shell:GetPropertyChangedSignal("Visible"):Connect(function()
		if shell.Visible then ensure() end
		if api.real then api.real.gameOverFrame.Visible = shell.Visible end
	end)
	pcall(function() require(script.LazyPanel).addPrefetch("gameOver", ensure, true, function() return api.real ~= nil end) end)
	return api
end)()

-- INTERACTIVE TUTORIAL (requested directly by Ahmed -- see
-- TutorialWalkthrough.lua's own header for the full brief). No longer
-- auto-starts for new players -- the ONLY way in is Menu.lua's "Tutorial"
-- button (wired next to MenuScreen.menuPlayButton's click further down), which
-- hides the menu and starts it straight away. The old static Tutorial.lua
-- modal is no longer required anywhere.
--
-- Built and required FROM INSIDE Shop.lua, not as its own top-level local
-- here (confirmed the hard way, same as PhaseA.lua's own header describes:
-- this chunk is already right up against Lua's 200-local-per-chunk
-- ceiling, and this feature's targets span handFrame/playButton/
-- discardButton (all available by this point) AND Shop.nextRoundButton/
-- shopBuyListFrame, which don't exist until Shop.lua's own require() call
-- further up finishes -- Shop.lua already HAS those two as its own plain
-- local variables, so merging there (purely for budget reasons, not a
-- real coupling -- see its own "===== TUTORIAL WALKTHROUGH" section) means
-- Shop.nextRoundButton/shopBuyListFrame never have to be threaded back out
-- through a deps table at all. Exposed as Shop.tutorial.<method>, called
-- from onCardClicked, the Play/Discard/Next Round click handlers, and
-- render() -- all further down, which costs nothing against THIS chunk's
-- own ceiling (that 200 limit is per-function, not per-file; only locals
-- declared directly in this top-level chunk are the scarce resource).

-- WEEKLY CHALLENGE + SEED CODES (Phase 16): SeedRunDialog.lua is built
-- INLINE, right inside Menu.lua's own deps table below, deliberately NOT
-- captured as its own top-level local (init.client.lua is already right
-- up against Lua's 200-local-per-chunk ceiling, same constraint the
-- Daily Challenge button comment above documents) -- only its
-- `.showSeedRunDialog` field is threaded through, as `openSeedRunDialog`,
-- for Menu.lua's "Seed Run..." button to call. Same reasoning for
-- requiring Shared/Engine/SeededRng inline right there too, rather than
-- as its own local -- nothing else client-side needs it.
local MenuScreen = require(script.Menu)({
	screenGui = screenGui,
	polishButton = VisualHelpersModule.polishButton,
	revealStagger = VisualHelpersModule.revealStagger,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
	menuBackgroundImage = require(script.ArtAssets).menuBackground,
	StartDailyChallengeRemote = remotes:WaitForChild("StartDailyChallenge"),
	playClickSfx = SoundModule.playClickSfx,
	StartWeeklyChallengeRemote = remotes:WaitForChild("StartWeeklyChallenge"),
	openSeedRunDialog = require(script.SeedRunDialog)({
		screenGui = screenGui,
		polishPanel = VisualHelpersModule.polishPanel,
		polishButton = VisualHelpersModule.polishButton,
		addSoftShadow = VisualHelpersModule.addSoftShadow,
		playClickSfx = SoundModule.playClickSfx,
		popIn = VisualHelpersModule.popIn,
		popOut = VisualHelpersModule.popOut,
		addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
		StartSeedRunRemote = remotes:WaitForChild("StartSeedRun"),
		SeededRng = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SeededRng")),
	}).showSeedRunDialog,
})

do -- Start-of-run draft and between-Nights event cards (Client/ChoicePanel.lua); fed from render()
	local ok, err = pcall(function()
		-- built on the first draft or event choice (ChoicePanel.update asks for it), and in idle time once Play was pressed
		local choiceBuilt = false
		require(script.ChoicePanel).lazyBuild = function()
			if choiceBuilt then return end
			choiceBuilt = true
			require(script.ChoicePanel).init({
				screenGui = screenGui, menuFrame = MenuScreen.menuFrame, polishButton = VisualHelpersModule.polishButton, roundCorner = VisualHelpersModule.roundCorner,
				playClickSfx = SoundModule.playClickSfx, choiceRemote = remotes:WaitForChild("Choice"), root = root, -- root: Back to menu
			})
		end
		require(script.LazyPanel).addPrefetch("choice", require(script.ChoicePanel).lazyBuild, true, function() return choiceBuilt end)
	end)
	if not ok then warn("[Client] ChoicePanel failed: " .. tostring(err)) end
end
do -- Daily Quests panel (Client/QuestsPanel.lua), opened from the Quests tile on the main menu
	local ok, err = pcall(function()
		require(script.LazyPanel).wrap("quests", require(script.QuestsPanel).init, "openButton", nil, nil, true)({
			screenGui = screenGui, openButton = MenuScreen.menuQuestsButton, polishPanel = VisualHelpersModule.polishPanel, polishButton = VisualHelpersModule.polishButton,
			roundCorner = VisualHelpersModule.roundCorner, playClickSfx = SoundModule.playClickSfx, popIn = VisualHelpersModule.popIn, popOut = VisualHelpersModule.popOut,
			getLatestState = function() return latestState end,
		})
	end)
	if not ok then warn("[Client] QuestsPanel failed: " .. tostring(err)) end
end
do -- Daily Rewards ladder (Client/DailyRewardsPanel.lua), opened from the Menu tile and from Settings
	local ok, err = pcall(function()
		require(script.DailyRewardsPanel).lazyBuild = require(script.LazyPanel).wrap("dailyRewards", require(script.DailyRewardsPanel).init, {}, nil, nil, true)({
			screenGui = screenGui, polishPanel = VisualHelpersModule.polishPanel, polishButton = VisualHelpersModule.polishButton,
			roundCorner = VisualHelpersModule.roundCorner, playClickSfx = SoundModule.playClickSfx, popIn = VisualHelpersModule.popIn, popOut = VisualHelpersModule.popOut,
			getLatestState = function() return latestState end,
		}).build
	end)
	if not ok then warn("[Client] DailyRewardsPanel failed: " .. tostring(err)) end
end
do -- Tavern Season panel (Client/SeasonPanel.lua): the 30 day reward ladder, opened from the Season tile on the main menu
	local ok, err = pcall(function()
		require(script.LazyPanel).wrap("season", require(script.SeasonPanel).init, "openButton", nil, nil, true)({
			screenGui = screenGui, openButton = MenuScreen.menuSeasonButton, polishPanel = VisualHelpersModule.polishPanel, polishButton = VisualHelpersModule.polishButton,
			roundCorner = VisualHelpersModule.roundCorner, addSoftShadow = VisualHelpersModule.addSoftShadow, playClickSfx = SoundModule.playClickSfx, addTooltip = addTooltip,
			popIn = VisualHelpersModule.popIn, popOut = VisualHelpersModule.popOut, addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
			getLatestState = function() return latestState end, StateUpdatedRemote = StateUpdatedRemote,
		})
	end)
	if not ok then warn("[Client] SeasonPanel failed: " .. tostring(err)) end
end
do -- Tavern News panel (Client/NewsPanel.lua): the banner on the menu opens it
	local ok, err = pcall(function()
		require(script.NewsPanel).init({
			screenGui = screenGui, polishPanel = VisualHelpersModule.polishPanel, polishButton = VisualHelpersModule.polishButton, roundCorner = VisualHelpersModule.roundCorner,
			playClickSfx = SoundModule.playClickSfx, popIn = VisualHelpersModule.popIn, popOut = VisualHelpersModule.popOut, claimRemote = remotes:WaitForChild("ClaimLiveEvent"),
		})
	end)
	if not ok then warn("[Client] NewsPanel failed: " .. tostring(err)) end
end
do -- What's new plate (Client/WhatsNewPlate.lua): once per update, only over the Menu
	local ok, err = pcall(function()
		require(script.WhatsNewPlate).init({
			screenGui = screenGui, menuFrame = MenuScreen.menuFrame, remote = remotes:WaitForChild("DismissWhatsNew"),
			playClickSfx = SoundModule.playClickSfx, roundCorner = VisualHelpersModule.roundCorner,
		})
	end)
	if not ok then warn("[Client] WhatsNewPlate failed: " .. tostring(err)) end
end
do -- The Tavern Store (Client/StorePanel.lua): opened from the menu tile and once after the second run
	local ok, err = pcall(function()
		require(script.StorePanel).lazyBuild = require(script.LazyPanel).wrap("store", require(script.StorePanel).init, "openButton", nil, nil, true)({
			screenGui = screenGui, openButton = MenuScreen.menuStoreButton, polishPanel = VisualHelpersModule.polishPanel, polishButton = VisualHelpersModule.polishButton,
			roundCorner = VisualHelpersModule.roundCorner, playClickSfx = SoundModule.playClickSfx, popIn = VisualHelpersModule.popIn, popOut = VisualHelpersModule.popOut,
			purchaseRemote = remotes:WaitForChild("StorePurchase"), getLatestState = function() return latestState end,
		}).build
	end)
	if not ok then warn("[Client] StorePanel failed: " .. tostring(err)) end
end
do -- Combo counter (Client/ComboCounter.lua), driven by the score popup
	local ok, err = pcall(function() require(script.ComboCounter).init(screenGui) end)
	if not ok then warn("[Client] ComboCounter failed: " .. tostring(err)) end
end
do -- Unlock toast (Client/UnlockToast.lua); fed from render()
	pcall(function()
		local ids = SoundModule.SOUND_IDS
		local key = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HandLevelMoment")).SOUND
		require(script.UnlockToast).setLevelUpSound(function() SoundModule.playSfx(ids[key], 0.6) end)
	end)
	local ok, err = pcall(function() require(script.UnlockToast).init(screenGui) end)
	if not ok then warn("[Client] UnlockToast failed: " .. tostring(err)) end
end
do -- Daily login streak popup and Next unlock strip (Client/LoginStreakUI.lua); fed from render()
	local ok, err = pcall(function()
		require(script.LoginStreakUI).init(MenuScreen.menuFrame, remotes:WaitForChild("ClaimLoginReward"), SoundModule.playClickSfx)
	end)
	if not ok then warn("[Client] LoginStreakUI failed: " .. tostring(err)) end
end
pcall(function() require(script.DebugGoto).init({ menuFrame = MenuScreen.menuFrame, root = root }) end) -- Studio-only jump hook
pcall(function() require(script.PerfReport).start() end) -- Studio only: GUI weight owners and the wrong-type asset scan
pcall(function() require(script.LazyPanel).startPrefetch(8) end) -- idle only: the small panels build one at a time while the player is not touching anything
do -- the menu eases in when it shows (nothing in Calm mode, Client/AnimPassFX)
	MenuScreen.menuFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if MenuScreen.menuFrame.Visible then pcall(require(script.AnimPassFX).menuFade, MenuScreen.menuFrame) end
	end)
	pcall(function() require(script.ScreenFadeFX).watch(root) end) -- 0.25 s warm dark fade between screens (none in Calm mode)
	pcall(function() require(script.InputWatchdogFX).start() end) -- 6 s safety net: a stuck fade cover or lock is released
end

-- Warm the image cache for all content art (non-blocking) so Collection tiles
-- and other art find their images already loaded.
task.spawn(function()
	pcall(function() -- the launch loading screen fades out once the Menu is up
		require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("LoadProgress")).shared.menuShown()
	end)
	local ok, err = pcall(function()
		require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ContentArt")).preloadAll()
	end)
	if not ok then warn("[Client] art preload failed: " .. tostring(err)) end
end)

-- Menu buttons connect BEFORE any optional panel is built, so a broken
-- panel can never leave the menu dead.
MenuScreen.menuPlayButton.MouseButton1Click:Connect(function()
	SoundModule.playClickSfx()
	require(script.TutorialBus).fire("menu_play")
	pcall(require(script.OverlayManager).closeAllExcept, "") -- Card Sets Preview mode and any panel still fading never follow the player into the run
	MenuScreen.menuFrame.Visible = false
	root.Visible = true
	if SoundModule.backgroundMusic.SoundId ~= "rbxassetid://0" and SoundModule.backgroundMusic.Volume > 0 then
		SoundModule.backgroundMusic:Play()
	end
end)

MenuScreen.menuTutorialButton.MouseButton1Click:Connect(function()
	SoundModule.playClickSfx()
	MenuScreen.menuFrame.Visible = false
	root.Visible = true
	if SoundModule.backgroundMusic.SoundId ~= "rbxassetid://0" and SoundModule.backgroundMusic.Volume > 0 then
		SoundModule.backgroundMusic:Play()
	end
	Shop.tutorial.replay()
end)

-- ===== Settings overlay =====
-- Extracted into Client/Settings.lua. Main Menu / Close, plus How to Play
-- and Leaderboards (CORNER ROW CLEANUP: those used to be their own "?" /
-- "🏆" corner icons). Built here, before HowToPlay.lua/DailyLeaderboard.lua,
-- because those two wire their "open" onto these buttons. Captured via a
-- do-block (no SettingsModule local) -- this chunk is right at Lua's
-- 200-local ceiling.
local settingsHowToPlayButton, settingsLeaderboardButton, SettingsOverlay
do
	local SettingsModule = require(script.Settings)({
		screenGui = screenGui,
		polishPanel = VisualHelpersModule.polishPanel,
		polishButton = VisualHelpersModule.polishButton,
		addSoftShadow = VisualHelpersModule.addSoftShadow,
		playClickSfx = SoundModule.playClickSfx,
		settingsButton = settingsButton,
		menuSettingsButton = MenuScreen.menuSettingsButton,
		popIn = VisualHelpersModule.popIn,
		popOut = VisualHelpersModule.popOut,
		addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
		-- BUGFIX (Oct 29 2026): Settings.lua's 2 icon badges need
		-- VisualHelpersModule.roundCorner to clip them into circles (see that file's own
		-- comment) -- deps, not a second require(VisualHelpers) in
		-- there, since VisualHelpers.lua's require() returns a FACTORY
		-- FUNCTION (return function(deps) ... end), not the helpers
		-- table directly -- that's only resolved to the real table HERE,
		-- by actually calling it with deps (see VisualHelpersModule just
		-- above). Settings.lua's own require(script.Parent.VisualHelpers)
		-- skipped that call and indexed .roundCorner straight off the
		-- function, which threw "attempt to index a function value" and
		-- aborted this whole script before it reached MenuScreen.menuPlayButton's
		-- own click wiring further down -- why Play stopped responding.
		roundCorner = VisualHelpersModule.roundCorner,
		-- Main Menu button (requested fix): the only place in the whole game
		-- that lets a player back out of an in-progress run to the menu.
		menuFrame = MenuScreen.menuFrame,
		root = root,
		replayTutorial = function() -- Settings > Replay Tutorial: same path as How to Play
			MenuScreen.menuFrame.Visible = false
			root.Visible = true
			Shop.tutorial.replay()
		end,
	})
	settingsHowToPlayButton = SettingsModule.settingsHowToPlayButton
	settingsLeaderboardButton = SettingsModule.settingsLeaderboardButton
	SettingsOverlay = SettingsModule
end

-- ===== How to Play overlay (reachable from menu or in-game) =====
-- Extracted into Client/HowToPlay.lua -- fully self-contained (both buttons
-- that open it are wired from inside the module), so nothing needs to come
-- back out of the require() call.
xpcall(function()
require(script.HowToPlay)({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	RED_SUITS = RED_SUITS,
	RANK_NAMES = RANK_NAMES,
	SUIT_SYMBOLS = SUIT_SYMBOLS,
	HandEvaluator = HandEvaluator,
	Scoring = Scoring,
	menuHowToPlayButton = MenuScreen.menuHowToPlayButton,
	helpButton = settingsHowToPlayButton,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
	replayTutorial = function()
		MenuScreen.menuFrame.Visible = false
		root.Visible = true
		Shop.tutorial.replay()
	end,
})
end, function(e)
	warn("[Client] HowToPlay panel failed to build: " .. tostring(e))
end)

-- ===== Poker Hands reference overlay =====
-- Extracted into Client/PokerHandsReference.lua. Fully self-contained (only
-- opened from its own corner button), so nothing needs to come back out of
-- the require() call.
xpcall(function()
require(script.PokerHandsReference)({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	handRefButton = handRefButton,
	HandEvaluator = HandEvaluator,
	Scoring = Scoring,
	getLatestState = function()
		return latestState
	end,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})
end, function(e)
	warn("[Client] PokerHandsReference panel failed to build: " .. tostring(e))
end)

-- ===== Deck Tracker overlay =====
-- Extracted into Client/DeckTracker.lua. Fully self-contained (only opened
-- from DeckWidgetModule.deckWidgetButton, which is passed in as a dep), so nothing needs to
-- come back out of the require() call.
xpcall(function()
require(script.LazyPanel).wrap("deckTracker", require(script.DeckTracker), "deckWidgetButton", nil, nil, "afterPlay")({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	deckWidgetButton = DeckWidgetModule.deckWidgetButton,
	Deck = Deck,
	RANK_NAMES = RANK_NAMES,
	SUIT_SYMBOLS = SUIT_SYMBOLS,
	SUIT_DISPLAY_ORDER = SUIT_DISPLAY_ORDER,
	RED_SUITS = RED_SUITS,
	getLatestState = function()
		return latestState
	end,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})
end, function(e)
	warn("[Client] DeckTracker panel failed to build: " .. tostring(e))
end)

-- ===== Volume popup =====
-- Client/VolumePanel.lua: Music slider, SFX slider, Mute. Nothing comes
-- back out of it that the hub needs, so no local.
xpcall(function()
require(script.LazyPanel).wrap("volume", require(script.VolumePanel), "volumeButton", nil, nil, "afterPlay")({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	volumeButton = volumeButton,
	isMusicUnavailable = SoundModule.isMusicUnavailable,
	onMusicAvailability = SoundModule.onMusicAvailability,
	makeSliderRow = VisualHelpersModule.makeSliderRow,
	showConfirmDialog = ConfirmDialogModule.showConfirmDialog, -- Reset sound asks first
	VOLUME_ICONS = SoundModule.VOLUME_ICONS,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})
end, function(e)
	warn("[Client] VolumePanel panel failed to build: " .. tostring(e))
end)

-- ===== Run Setup overlay =====
-- Extracted into Client/RunSetup.lua. Fully self-contained (only opened
-- from the menu's "New Run..." button), so nothing needs to come back out
-- of the require() call.
xpcall(function()
require(script.LazyPanel).wrap("runsetup", require(script.RunSetup), "menuNewRunButton")({ -- built on the first click of New Run...
	screenGui = screenGui,
	root = root,
	menuFrame = MenuScreen.menuFrame,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	playSfx = SoundModule.playSfx,
	SOUND_IDS = SoundModule.SOUND_IDS,
	DeckVariants = DeckVariants,
	DifficultyTiers = DifficultyTiers,
	getLatestState = function() return latestState end, -- Stakes: highestStakeUnlocked
	StartRunRemote = StartRunRemote,
	backgroundMusic = SoundModule.backgroundMusic,
	menuNewRunButton = MenuScreen.menuNewRunButton,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
	revealStagger = VisualHelpersModule.revealStagger,
	-- PHASE A (Spectacle pass): the OTHER "Biggest Hand" reset path --
	-- see RunRecap.lua's own header for why this needs 2 call sites, not
	-- just the gameover->playing transition render() already covers.
	onBeginRun = function()
		pcall(require(script.OverlayManager).closeAllExcept, "") -- Begin Run: no Preview mode or fading panel survives into the run
		print("[RunReset] table scene reset: Begin Run")
		PhaseAModule.resetRun()
		require(script.GameplayScene).get().reset()
	end,
})
end, function(e)
	warn("[Client] RunSetup panel failed to build: " .. tostring(e))
end)

-- ===== Menu -> game transition, volume cycling =====

-- volumeButton's click used to cycle loud/quiet/mute right here -- it now
-- opens VolumePanel.lua's real slider panel instead (that module wires
-- the click itself), so there's nothing left to connect in this file.

-- ===== Client-side state =====
-- (latestState itself now declared near the top of the file -- see the
-- comment there.)

local selected = {} -- [handIndex] = true
local hoveredIndex = nil -- single index or nil; only one card can be "pointed at"
local cardButtons = {} -- [handIndex] = TextButton
local cardScales = {} -- [handIndex] = UIScale
-- LAYOUT FEATURE 4 (Sort Hand): [handIndex] = visual left-to-right position
-- (1, 2, 3, ...). Needed because the hover neighbor-lift effect below has to
-- compare who's actually NEXT TO whom on screen, not whose server-side hand
-- index happens to be numerically close -- those two stop matching as soon
-- as a sort mode is active.
local cardVisualPosition = {}

-- Tracks what the hand actually WAS last rebuild (order-independent), so
-- the deal-in animation below only plays when the cards themselves
-- changed (a fresh hand after Play/Discard) -- not on every single
-- rebuildHand() call, which also fires for unrelated state pushes (buying
-- in the shop, equipping a theme) and for Sort Hand clicks, where the
-- exact same cards just need to reflow, not re-deal from the deck.
local lastHandSignature = nil

-- PERF (technical-debt pass): lastHandSignature above only ever gated the
-- deal-in animation offset -- rebuildHand() itself still destroyed and
-- rebuilt every single card Instance (and unconditionally wiped `selected`/
-- `hoveredIndex`) on EVERY call, including the ~18 unrelated state pushes
-- (buying in the Shop, equipping a Theme, etc. -- see Server/init.server.lua's
-- pushState call sites) that fire render() -> rebuildHand() without the hand
-- itself changing at all. That was also a latent UX bug: a Shop purchase
-- mid-hand-selection would silently clear your card selection. This second
-- signature adds handSortMode (Sort Hand needs a real rebuild even when the
-- cards are identical, since only the display order changed) and gates the
-- whole destroy/rebuild block on it -- an unrelated render now leaves the
-- existing card Instances, and the player's in-progress selection, alone.
local lastHandRenderSignature = nil

-- Set right before firing PlayHand/Discard to the number of cards being
-- replaced -- consumed by the very next rebuildHand() to animate ONLY the
-- newly-drawn replacement cards, not the ones you kept. nil (not just
-- unset-and-ignored) whenever a full fresh hand should deal in instead
-- (round start / Next Round / Restart / New Run), since those don't go
-- through Play/Discard at all.
local pendingNewCardCount = nil

local BASE_SCALE = 1.0
local HOVER_SCALE = 1.05
local SELECTED_SCALE = 1.08 -- a picked card lifts 24 px, grows a little and gets the gold outline (the fan leaves room for 1.08)
local SELECTED_HOVER_SCALE = 1.1

-- FEATURE 2: card hover "fan" -- hovering a card lifts it; its immediate
-- neighbors lift a little too, falling off with distance, like fanning a
-- hand of cards toward your thumb. Pure position/scale tweening, no color
-- or transparency tricks, so this is safe against the addGloss-style bug.
local HOVER_LIFT = 12 -- Gameplay v2 feel: hover 12 px (1.05, 0.15 s), selected 24 px (1.08, elastic 0.3 s), neighbours spread 6 px (Engine/FeelTuning, Engine/ScoreSnap)
local SELECTED_LIFT = 24
local HOVER_FALLOFF_DISTANCE = 2 -- neighbors within this many slots lift a bit too

-- ===== Collection Gallery overlay =====
-- Extracted into Client/Collection.lua. Fully self-contained (only opened
-- from its own corner button), so nothing needs to come back out of the
-- require() call -- see Collection.lua's own StateUpdatedRemote comment
-- for how it now keeps itself live-refreshed without needing anything
-- back out of here (capturing the return value as a new top-level local
-- here blew straight through Lua's 200-local ceiling -- this file is
-- already right up against it, same lesson as ArtAssets.lua's).
-- Lazy: built on the first open of the Collection or of any page it owns (Card Sets, Badges, Rewards, Flair, Legend, Stats).
do
	local lazyCollection = require(script.LazyPanel).wrap("collection", require(script.Collection), { "collectionButton", "menuCollectionButton" },
	{ "cosmeticSets", "badges", "collectionRewards", "flair", "legend", "stats" }, require(script.CollectionWarm).warm)({
	addTooltip = addTooltip,
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	collectionButton = collectionButton,
	menuCollectionButton = MenuScreen.menuCollectionButton,
	particleBurst = ParticleBurstModule.burst, -- Flair panel previews
	-- ACHIEVEMENTS + TITLES (Phase 16): required inline rather than as
	-- its own top-level local -- init.client.lua is already right up
	-- against Lua's 200-local-per-chunk ceiling (Menu.lua's header
	-- comment has the fuller explanation), and nothing else client-side
	-- needs this module.
	Achievements = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Achievements")),
	EquipTitleRemote = remotes:WaitForChild("EquipTitle"),
	-- BUGFIX (Ahmed's report, see Collection.lua's own comment on this
	-- same dep for the full story): reusing the ALREADY-declared
	-- top-level `StateUpdatedRemote` local from this file's top (zero new
	-- locals) so Collection.lua can keep its own panel live-refreshed
	-- without init.client.lua's render() needing to call back out to it.
	StateUpdatedRemote = StateUpdatedRemote,
	getLatestState = function()
		return latestState
	end,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})
-- A Collection milestone can arrive before the panel was ever opened: build it then and show the toast (it is a one-shot notice).
StateUpdatedRemote.OnClientEvent:Connect(function()
	task.defer(function()
		local notice = latestState and latestState.collectionMilestoneNotice
		if notice and not lazyCollection.api() then
			lazyCollection.build()
			local api = lazyCollection.api()
			if api and api.notice then api.notice(notice) end
		end
	end)
end)
end

-- ===== Daily Challenge Leaderboard overlay (Phase 11) =====
-- Extracted into Client/DailyLeaderboard.lua. Fully self-contained (only
-- opened from Settings' Leaderboards button), so nothing needs to come back out of
-- the require() call -- same pattern as Collection.lua just above.
require(script.LazyPanel).wrap("dailyLeaderboard", require(script.DailyLeaderboard), { "leaderboardButton", "menuTickerButton" }, nil, nil, "afterPlay")({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	leaderboardButton = settingsLeaderboardButton,
	menuTickerButton = MenuScreen.menuTickerButton,
	GetDailyLeaderboardRemote = remotes:WaitForChild("GetDailyLeaderboard"),
	GetWeeklyLeaderboardRemote = remotes:WaitForChild("GetWeeklyLeaderboard"),
	GetEndlessLeaderboardRemote = remotes:WaitForChild("GetEndlessLeaderboard"),
	localPlayer = player,
	popIn = VisualHelpersModule.popIn,
	popOut = VisualHelpersModule.popOut,
	addButtonHoverScale = VisualHelpersModule.addButtonHoverScale,
})

-- ===== "Unlocked!" popup + Round reward popup =====
-- Extracted into Client/UnlockPopup.lua and Client/RoundRewardPopup.lua.
-- render() further down still needs to call UnlockPopupModule.showUnlockPopup()/
-- RoundRewardPopupModule.showRoundReward() (and tracks its own lastOwnedPatronIds/
-- hasRenderedOnce/lastPhase state to know when to), so
-- both functions come back out of their require() calls.
local UnlockPopupModule = require(script.UnlockPopup)({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	tweenTo = VisualHelpersModule.tweenTo,
})

local RoundRewardPopupModule = require(script.RoundRewardPopup)({
	screenGui = screenGui,
	polishPanel = VisualHelpersModule.polishPanel,
	tweenTo = VisualHelpersModule.tweenTo,
	playSfx = SoundModule.playSfx,
	SOUND_IDS = SoundModule.SOUND_IDS,
})

-- ===== Road Ahead (journey/roadmap) overlay =====
-- Extracted into Client/Journey.lua. render() still needs to check
-- JourneyOverlay.journeyBackdrop.Visible and call JourneyOverlay.refreshJourney(), so both come back out
-- of the require() call, same pattern as Shop.lua. Purely informational
-- now -- skipping a round lives on its own dedicated screen (ROUND SELECT
-- FEATURE, right below) -- so it no longer needs RoundRewardPopupModule.showRoundReward or a way
-- to fire SkipRound.
local JourneyOverlay = require(script.Journey)({
	screenGui = screenGui,
	getBestHand = function() return PhaseAModule.getBest() end, -- Night victory recap
	polishPanel = VisualHelpersModule.polishPanel,
	polishButton = VisualHelpersModule.polishButton,
	roundCorner = VisualHelpersModule.roundCorner,
	addSoftShadow = VisualHelpersModule.addSoftShadow,
	playClickSfx = SoundModule.playClickSfx,
	tweenTo = VisualHelpersModule.tweenTo,
	DifficultyTiers = DifficultyTiers,
	BossRounds = BossRounds,
	RunStateEngine = RunStateEngine,
	Players = Players,
	player = player,
	journeyButton = journeyButton,
	menuJourneyButton = MenuScreen.menuJourneyButton,
	getLatestState = function()
		return latestState
	end,
	getCurrentTheme = function()
		return currentTheme
	end,
	addTooltip = addTooltip,
	StateUpdatedRemote = StateUpdatedRemote,
})

-- ===== Round Select screen =====
-- Extracted into Client/RoundSelect.lua. render() needs to toggle
-- RoundSelectOverlay.roundSelectFrame.Visible and call RoundSelectOverlay.rebuildRoundSelect() whenever
-- phase == "roundSelect", so both come back out of the require() call.
-- Needs RoundRewardPopupModule.showRoundReward/UnlockPopupModule.showUnlockPopup as deps (for its Tag-result
-- confirmation popups), which is why this is required down here, after
-- RoundRewardPopupModule/UnlockPopupModule above have already run.
-- Built on its first need (the first Round Select), not at startup: the shell below is all the hub and InputGuard see until then, and
-- its Visible is mirrored onto the real frame. The three round cards and their buttons are hundreds of instances (Client/RoundSelect).
local RoundSelectOverlay = (function()
	local shell = Instance.new("Frame")
	shell.Name = "RoundSelectShell"
	shell.Size = UDim2.fromOffset(0, 0)
	shell.BackgroundTransparency = 1
	shell.BorderSizePixel = 0
	shell.Active = false
	shell.Visible = false
	shell.Parent = root
	local api = { roundSelectFrame = shell }
	local function ensure()
		if api.real then return api.real end
		api.real = require(script.RoundSelect)({
			root = root,
			SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH,
			polishPanel = VisualHelpersModule.polishPanel,
			polishButton = VisualHelpersModule.polishButton,
			roundCorner = VisualHelpersModule.roundCorner,
			playClickSfx = SoundModule.playClickSfx,
			tweenTo = VisualHelpersModule.tweenTo,
			addTooltip = addTooltip,
			BossRounds = BossRounds,
			RunStateEngine = RunStateEngine,
			SelectRoundRemote = SelectRoundRemote,
			SkipRoundRemote = SkipRoundRemote,
			showConfirmDialog = ConfirmDialogModule.showConfirmDialog, -- a rare Tag asks before the skip
			showRoundReward = RoundRewardPopupModule.showRoundReward,
			showUnlockPopup = UnlockPopupModule.showUnlockPopup,
			showWarning = showWarning,
			getLatestState = function()
				return latestState
			end,
		})
		api.real.roundSelectFrame.Visible = shell.Visible
		return api.real
	end
	function api.rebuildRoundSelect(...) return ensure().rebuildRoundSelect(...) end
	api.ensure = ensure
	shell:GetPropertyChangedSignal("Visible"):Connect(function()
		if api.real then api.real.roundSelectFrame.Visible = shell.Visible end
	end)
	pcall(function() require(script.LazyPanel).addPrefetch("roundSelect", ensure, true, function() return api.real ~= nil end) end) -- built in idle time once Play was pressed
	return api
end)()
do -- overlays disable the gameplay hit areas (deck pile, hand, Play/Discard/Sort); see Client/InputGuard.lua
	local okGuard, errGuard = pcall(function()
		local guardLock = require(script.InputGuard).install({
			root = root,
			overlays = { RoundSelectOverlay.roundSelectFrame, Shop.shopFrame, GameOverPanel.gameOverFrame },
			guarded = { root:FindFirstChild("DeckWidget"), handFrame, actionFrame },
			menuGuarded = MenuScreen.menuFrame,
			tooltip = screenGui:FindFirstChild("Tooltip"),
		})
		require(script.PopupShield).install(screenGui, root) -- popup roots are Active: nothing behind them gets clicks
		pcall(function() require(script.PopupLayers).install(screenGui) end) -- boss and HUD layers hide while any popup is open
		require(script.PopupDismiss).install(screenGui, root) -- Escape and a click on the dark area exit every popup; Studio lists the exits
		local keys = require(script.TableKeys) -- keyboard and gamepad: what each key means is Engine/TableKeyMap; the handlers are wired next to the buttons
		keys.actions.popupOpen = function() return guardLock:isLocked() or MenuScreen.menuFrame.Visible end
		keys.actions.back = function() require(script.PopupDismiss).escape() end
		keys.install()
		require(script.GamepadMenuNav).install(function() return MenuScreen.menuFrame end, function() return keys.actions.isActive ~= nil and keys.actions.isActive() == true end) -- D-pad focus ring on the Menu and popups
	end)
	if not okGuard then warn("[Client] InputGuard failed: " .. tostring(errGuard)) end

	pcall(function() require(script.PlayerMedallion).install(root) end) -- headshot at the top of the left panel
	pcall(function() -- tutorial targets owned by other modules (Client/TutorialBus.lua)
		local bus = require(script.TutorialBus)
		bus.register("menuPlay", MenuScreen.menuPlayButton)
		bus.register("selectButton", function()
			for _, d in ipairs((RoundSelectOverlay.real or RoundSelectOverlay).roundSelectFrame:GetDescendants()) do
				if d.Name == "SelectButton" and d:IsA("TextButton") and d.Visible then
					-- the round's own plates (name, Tag, target) are lit with Select: the line says "Pick The Corner Table",
					-- and with the button alone its caption sat on top of that very name
					local lit = { d }
					for _, plateName in ipairs({ "RoomLabel", "TagLabel", "TargetLabel" }) do
						local plate = d.Parent:FindFirstChild(plateName)
						if plate and plate:IsA("GuiObject") and plate.Visible then lit[#lit + 1] = plate end
					end
					return lit
				end
			end
			return nil
		end)
	end)
	pcall(function() -- Daily / Weekly / Seed starts from the menu (Client/ChallengeStart.lua)
		require(script.ChallengeStart).init({
			root = root, menuFrame = MenuScreen.menuFrame, music = SoundModule.backgroundMusic,
			remotes = {
				daily = remotes:WaitForChild("StartDailyChallenge"),
				weekly = remotes:WaitForChild("StartWeeklyChallenge"),
				seed = remotes:WaitForChild("StartSeedRun"),
			},
			getState = function() return latestState end,
			warn = function(line) showWarning(line) end,
		})
	end)
	pcall(function() -- narrow windows and phones: stats drawer, wider hand, scaled button row (Client/CompactLayout.lua)
		require(script.CompactLayout).install({ root = root, handFrame = handFrame, actionFrame = actionFrame, SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH })
	end)
	pcall(function() require(script.PatronRow).install({ root = root, handFrame = handFrame, tooltip = addTooltip, tavernAnchor = function() return SidebarModule.blindInfoLabel end }) end) -- big Patron cards above the hand
	pcall(function() -- painted table foreground, hand on the rail (Client/PlayScenePaint.lua)
		require(script.PlayScenePaint).install({ root = root, handFrame = handFrame, actionFrame = actionFrame, SIDEBAR_WIDTH = SidebarModule.SIDEBAR_WIDTH, deckWidget = DeckWidgetModule.deckWidgetButton.Parent })
	end)
	pcall(function() -- Concept T painted play screen: HUD plates, room, image buttons (Client/ConceptTPlay.lua)
		require(script.ConceptTPlay).install({ root = root, handFrame = handFrame, actionFrame = actionFrame, playButton = playButton, discardButton = discardButton,
			deckWidget = DeckWidgetModule.deckWidgetButton.Parent, settingsButton = settingsButton,
			selectedCount = function() local n = 0 for _ in pairs(selected) do n = n + 1 end return n end, firstCard = function() return cardButtons[1] end, cards = function() return cardButtons end })
	end)
	pcall(function() -- Gameplay v2 table: TavernKit plates over the candlelit scene, real buttons on layout rects (Client/Gameplay2.lua)
		require(script.Gameplay2).install({ root = root, handFrame = handFrame, actionFrame = actionFrame, playButton = playButton, discardButton = discardButton,
			deckWidget = DeckWidgetModule.deckWidgetButton.Parent,
			selectedCount = function() local n = 0 for _ in pairs(selected) do n = n + 1 end return n end, firstCard = function() return cardButtons[1] end, selectedIndices = function() local t = {} for i in pairs(selected) do t[#t + 1] = i end table.sort(t) return t end })
	end)
	pcall(function() -- calm parallax, lamp light pool and deal arc (Client/PlayMotion.lua)
		require(script.PlayMotion).install({ root = root, handFrame = handFrame, deckWidget = DeckWidgetModule.deckWidgetButton.Parent })
	end)
	pcall(function() -- flavor and motion for Play Hand, Discard, Rank and Suit (Client/ActionButtonFX.lua)
		local sortFrame = nil
		for _, c in ipairs(actionFrame:GetChildren()) do
			if c:IsA("Frame") then sortFrame = c end
		end
		require(script.ActionButtonFX).install({
			play = playButton, discard = discardButton,
			rank = sortFrame:FindFirstChild("SortRank", true), suit = sortFrame:FindFirstChild("SortSuit", true),
			burst = ParticleBurstModule.burst,
		})
	end)
end

local lastOwnedPatronIds = {}
local hasRenderedOnce = false
local lastPhase = nil

-- POLISH PASS: SidebarModule.sidebar pulse tracking -- Tips/Hands/Discards/Patron-slot
-- flashes below (see the LAYOUT FEATURE 5 / SidebarModule.tipsLabel/SidebarModule.handsDiscardsLabel
-- assignments in render()) only fire when a value actually changed since
-- the last render, and never on the very first render (same
-- `hasRenderedOnce` guard FEATURE 12 above already uses for the Unlocked
-- popup) -- otherwise every single state push, even ones that don't touch
-- these values at all (buying a Theme, opening a menu), would re-flash
-- them for no reason.
local lastTipsValue = nil
local lastHandsRemaining = nil
local lastDiscardsRemaining = nil
local lastPatronSlotOwned = {}
local SIDEBAR_TIPS_GAIN_COLOR = Color3.fromRGB(255, 214, 130) -- gold, matches the Tips/reward color used everywhere else
local SIDEBAR_SPEND_COLOR = Color3.fromRGB(200, 90, 80) -- muted red, "you just spent/lost some"

local function selectedIndicesArray()
	local out = {}
	for index in pairs(selected) do
		table.insert(out, index)
	end
	-- BUGFIX (Ahmed's playtest -- scoring choreography popped cards in a
	-- seemingly random order instead of left-to-right): this used to sort
	-- by raw hand index (table.sort(out) with no comparator = numeric
	-- ascending), NOT by where the cards actually sit on screen. Sort Hand
	-- (the Rank/Suit buttons) reorders the on-screen DISPLAY without
	-- changing any card's underlying hand index, so as soon as a non-
	-- default sort was active, the raw-index order sent here could be a
	-- totally different order than what's visually laid out left to
	-- right. That order flows straight through: this array becomes both
	-- the cardIndices sent to PlayHandRemote AND (via computeHandPreview)
	-- HandEvaluator.evaluate's `cards` input, whose `scoringCards` order
	-- Scoring.calculate's breakdown -- and therefore ScorePopup.lua's
	-- entire reveal sequence -- plays back verbatim. Sorting by
	-- cardVisualPosition (the same left-to-right on-screen order
	-- buildScoreSourceInfo already uses to lay out the played-card row)
	-- instead of raw index makes the highlight order always match the
	-- row's actual left-to-right layout, whatever the current sort mode.
	table.sort(out, function(a, b)
		return (cardVisualPosition[a] or a) < (cardVisualPosition[b] or b)
	end)
	return out
end

-- usePop: true gives a snappy "Back" easing overshoot (used on click),
-- false gives a smooth hover-in/out (used on MouseEnter/MouseLeave).
local function refreshCardVisual(index, usePop)
	local button = cardButtons[index]
	local scaleObject = cardScales[index]
	if not button or not scaleObject then
		return
	end

	local isSelected = selected[index] == true
	local isHovering = hoveredIndex == index

	-- A hover only changes the hovered card: no neighbour lift or slide (Engine/HandHover.neighbourOffset is always 0).
	local fanLift, spreadX = 0, 0

	local targetScale
	if isSelected and isHovering then
		targetScale = SELECTED_HOVER_SCALE
	elseif isSelected then
		targetScale = SELECTED_SCALE
	elseif isHovering then
		targetScale = HOVER_SCALE
	else
		targetScale = BASE_SCALE
	end

	local selLift = SELECTED_LIFT
	if isSelected then local ok, v = pcall(function() local s = button.Parent; return require(script.Gameplay2).selectedLift(SELECTED_LIFT, s.AbsolutePosition.Y + s.AbsoluteSize.Y / 2 + (s:GetAttribute("FanY") or 0) - button.AbsoluteSize.Y / (2 * (scaleObject.Scale > 0 and scaleObject.Scale or 1))) end); if ok and v then selLift = v end end -- capped per card: top stays 10 px under the "N of Target" line
	do local edge = button:FindFirstChild("PickEdge"); if edge then edge.Visible = isSelected; if isSelected then pcall(function() local es = edge:FindFirstChildOfClass("UIStroke"); local ink = require(script.SetInk).get(); if es then es.Color = ink and ink.accent or Color3.fromRGB(240, 200, 90) end end) end end end -- gold 3 px edge above the neighbours (see build)
	local lift = require(ReplicatedStorage.Shared.Engine.HandLift).cardLift(isSelected, isHovering, selLift, HOVER_LIFT) + fanLift -- a hover on another card never drops a picked one

	do -- the lift: a pick settles with an elastic 0.3 s, a hover or a drop eases 0.15 s; Calm mode sets it at once (Engine/ScoreSnap.TABLE)
		local liftGoal = { Position = UDim2.new(0.5, (button.Parent:GetAttribute("FanX") or 0) + spreadX, 0.5, (button.Parent:GetAttribute("FanY") or 0) - lift) }
		if require(script.ClientSettings).get("reduceShake") == true then
			button.Position = liftGoal.Position
		else
			local feel = require(ReplicatedStorage.Shared.Engine.ScoreSnap).TABLE
			local pick = isSelected and usePop
			VisualHelpersModule.tweenTo(button, liftGoal, pick and feel.select.dur or feel.hover.dur, pick and Enum.EasingStyle.Elastic or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		end
	end
	require(script.PlayRailLip).setShadow(button.Parent, isSelected, lift)
	button.Parent:SetAttribute("LiftAt", os.clock())
	button.Parent:SetAttribute("Picked", isSelected)
	do local slot = button.Parent; local base = slot:GetAttribute("BaseZ"); if base == nil then base = slot.ZIndex; slot:SetAttribute("BaseZ", base) end; slot.ZIndex = isSelected and base + 40 or base end -- a picked card draws above its neighbours
	button.Parent:SetAttribute("LiftY", lift) -- the deal landing in PlayMotion keeps a picked card lifted (Engine/HandLift)
	if usePop then pcall(function() local y0 = button.AbsolutePosition.Y; task.delay(0.3, function() print(string.format("[HandLift] %s absY %d -> %d (card %d)", button:GetFullName(), math.floor(y0), math.floor(button.AbsolutePosition.Y), index)) end) end) end
	if usePop then pcall(function() print(string.format("[HandLift] card %d selected=%s liftY=%d top=%d", index, tostring(isSelected), math.floor(lift), math.floor(button.AbsolutePosition.Y))) end) end

	-- SELECTION/HOVER CUE: see the UIStroke's own comment back in
	-- rebuildHand for why this moved off button.BackgroundColor3. Looked
	-- up rather than tracked in a parallel table, same pattern
	-- VisualHelpers.lua's own functions use for UIScale (:FindFirstChildOfClass).
	local stroke = button:FindFirstChild("SelectionStroke")
	if stroke then
		local look = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("CardLook")).edge(isSelected, isHovering) -- thin warm gold
		VisualHelpersModule.tweenTo(stroke, {
			Color = Color3.fromRGB(look.rgb[1], look.rgb[2], look.rgb[3]),
			Thickness = look.thickness,
			Transparency = look.transparency,
		}, 0.15)
		if usePop and isSelected then pcall(function() print(string.format("[PickStroke] card %d enabled=%s thickness=%s mode=%s parent=%s abs=%dx%d bgT=%s", index, tostring(stroke.Enabled), tostring(look.thickness), tostring(stroke.ApplyStrokeMode), stroke.Parent and stroke.Parent.Name or "nil", math.floor(button.AbsoluteSize.X), math.floor(button.AbsoluteSize.Y), tostring(button.BackgroundTransparency))) end) end
	end

	if require(script.ClientSettings).get("reduceShake") == true then
		scaleObject.Scale = targetScale
	elseif usePop and isSelected then
		VisualHelpersModule.tweenTo(scaleObject, { Scale = targetScale }, 0.3, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
	elseif usePop then
		VisualHelpersModule.tweenTo(scaleObject, { Scale = targetScale }, 0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	else
		VisualHelpersModule.tweenTo(scaleObject, { Scale = targetScale }, 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
end

local settleHover -- repaint only the cards near the old and the new hovered card (Engine/HandHover), once per change; settleHover(true) forgets the painted hover (the hand was rebuilt)
do
	local hoverShown = nil -- the card whose hover look is painted now
	settleHover = function(reset)
		if reset then hoverShown = nil return end
		if hoverShown == hoveredIndex then return end
		local list = require(ReplicatedStorage.Shared.Engine.HandHover).affected(cardVisualPosition, hoverShown, hoveredIndex, HOVER_FALLOFF_DISTANCE)
		hoverShown = hoveredIndex
		for _, index in ipairs(list) do refreshCardVisual(index, false) end
	end
end

-- LAYOUT FEATURE 6 (and 7's score popup below): the one place that knows
-- how to preview a hand's score. Mirrors RunState.lua's playHand exactly:
-- same HandEvaluator.evaluate + Scoring.calculate calls, same context shape
-- (handsRemaining is "if I played this NOW", i.e. one less than current,
-- since that's what the real call would see). ownedPatrons has to be
-- turned from the server's lightweight {id,name,description} payload back
-- into real Patron instances via Patrons.getById, since only the real
-- instances carry the .effect(...) function Scoring.calculate needs.
-- Returns nil if cardIndices doesn't resolve to a previewable hand.
-- SCORING JUICE fix: this used to only pass a handful of the fields
-- RunState.playHand's own Scoring.calculate call passes -- missing
-- heldCards (Iron Garnish), handLevels, ownedPatronSpecials, Sugar
-- Shield's brittleShielded flag, the active Boss Round's debuff, and the
-- Boss Round's post-hoc chips/mult scaling. That was already a latent gap
-- before this pass (the OLD single-flash popup could show a slightly-off
-- number in those situations too), but the new sequenced breakdown reveal
-- makes it a lot more visible, so this now mirrors RunState.playHand's
-- context construction (see RunState.lua) field-for-field.
local function computeHandPreview(cardIndices)
	-- The numbers come from Engine/HandPreview: the rules RunState.playHand pays by, held to it by the test
	-- "Hand preview: what it shows is what the hand pays". This used to be a second copy of that scoring, written here.
	if not latestState then
		return nil
	end
	local ok, preview = pcall(require(ReplicatedStorage.Shared.Engine.HandPreview).compute, latestState, cardIndices)
	if not ok or not preview then
		return nil
	end
	local wild = preview.wildcardResolution
	if wild then
		wild.label = require(ReplicatedStorage.Shared.Engine.PlayReport).wildcardLabel(wild) -- one wording, also used for the server's report
	end
	return preview
end

-- SCORING JUICE, full choreography pass: snapshot every hand card's ON-
-- SCREEN button as a screen-space "ghost" clone BEFORE firing PlayHand --
-- the server round-trip's response triggers rebuildHand(), which destroys
-- every card button in handFrame (including cards that are about to be
-- kept, not just played), often well before ScorePopup's animated reveal
-- finishes. Ghosts are cloned Instances parented straight to `root` (not
-- handFrame), positioned with an absolute pixel Position/Size baked in at
-- clone time, so they're completely immune to rebuildHand()'s destroy loop
-- and to the hand re-flowing/re-sorting underneath them. Played cards'
-- REAL buttons are hidden immediately (their ghost visually replaces them
-- in place); held cards' real buttons stay visible and untouched -- their
-- ghost only exists to show a brief Iron Garnish highlight/number-float
-- overlay, and starts invisible.
local function buildScoreSourceInfo(indices, wild) -- wild: the preview's wildcardResolution, when this play locks the True Wildcard in
	if not latestState then
		return { cardGhosts = {}, patronSlotFrames = {} }
	end

	local playedSet = {}
	for _, index in ipairs(indices) do
		playedSet[index] = true
	end

	local cardGhosts = {}
	for index, card in ipairs(latestState.hand) do
		local button = cardButtons[index]
		if button and button.Parent then
			local isPlayed = playedSet[index] == true
			local absPos = button.AbsolutePosition
			local absSize = button.AbsoluteSize
			local ghost = button:Clone()
			ghost.Name = "ScoreGhost"
			ghost.Active = false
			ghost.AutoButtonColor = false
			for _, d in ipairs(ghost:GetChildren()) do -- the real card's pick outline, hover rim and contact shadow are not the ghost's: a copy drew them at the card's old size and tilt
				if d:IsA("UIStroke") or d.Name == "HoverRim" or d.Name == "HoverBrighten" or d.Name == "HoverShineClip" or d.Name == "ContactShadow" then d:Destroy() end
			end
			ghost.AnchorPoint = Vector2.new(0, 0)
			ghost.Position = UDim2.fromOffset(absPos.X, absPos.Y)
			ghost.Size = UDim2.fromOffset(absSize.X, absSize.Y)
			ghost.ZIndex = 30
			-- BUGFIX (Nov 1 2026, played cards lose their art): this
			-- ScreenGui uses Global ZIndex layering, where a child does NOT
			-- inherit its parent's layer. The cloned CardArt image kept its
			-- hand-card ZIndex of 1, so it drew far BELOW the ghost's own
			-- ZIndex-30 white fill and vanished. Lift every cloned piece up
			-- with the ghost (keeping their order); the dim/highlight
			-- overlays ScorePopup adds at 31/32 and the rank/suit face at
			-- 40 still sit above the art as intended.
			for _, piece in ipairs(ghost:GetDescendants()) do
				if piece:IsA("GuiObject") then
					piece.ZIndex = 30 + math.max(0, piece.ZIndex - 1)
				end
			end
			-- BUGFIX (Ahmed's report, repeated twice now: played cards
			-- still render blank/white during the score reveal, even
			-- though the hand itself always shows readable rank/suit
			-- text, and even after forcing the CLONED RankSuit label's
			-- Visible back to true -- that alone wasn't enough, which
			-- means something else (most likely one of ScorePopup.lua's
			-- own per-ghost overlay Frames -- ensureDimOverlay/
			-- ensureHighlightOverlay, both parented on top of this clone
			-- at a higher ZIndex for their focus-dim/highlight-flash
			-- beats) can end up covering it. Rather than keep chasing
			-- exactly which overlay and exactly when, this gives up on
			-- trusting anything inherited from the clone at all: a brand
			-- new label, built fresh from this card's own real
			-- rank/suit, parented LAST so it's always the topmost sibling
			-- (ZIndex 40 -- above the ghost's own art/text AND above
			-- every overlay ScorePopup.lua creates at ghost.ZIndex+1/+2).
			-- A played ghost is short-lived and destroyed right after its
			-- reveal finishes, so there's no later moment this ever needs
			-- to be hidden again -- it only ever needs to be correct.
			--
			-- REFERENCE-MATCH PASS: same idea, now with the full card
			-- layout. CardFace.build destroys the cloned "CardFace" first,
			-- so the ghost never shows a doubled-up face.
			-- The run's True Wildcard is a Mystery card in the hand. Its ghost was drawn with the rank and suit it was
			-- dealt with (which the hand never shows), so a Four of a Kind of Eights was revealed with a 4 of Hearts in
			-- it. A played one shows the card it locks in as, the card the banner names (Engine/PlayReport.ghostFace).
			local faceRank, faceSuit, mystery = require(ReplicatedStorage.Shared.Engine.PlayReport).ghostFace(card, isPlayed, wild)
			require(script.CardFace).build(
				ghost,
				RANK_NAMES[faceRank] or tostring(faceRank),
				SUIT_SYMBOLS[faceSuit] or "?",
				RED_SUITS[faceSuit] == true,
				40,
				mystery,
				card
			)
			-- Held-card ghosts start hidden -- the real card is still
			-- visible and correct in the hand; this ghost only appears for
			-- its own brief Iron Garnish beat. Played-card ghosts start
			-- visible immediately, replacing the (about to be hidden) real
			-- button in place.
			ghost.Visible = isPlayed
			ghost.Parent = root

			local scale = ghost:FindFirstChildOfClass("UIScale")
			if not scale then
				scale = Instance.new("UIScale")
				scale.Parent = ghost
			end

			table.insert(cardGhosts, {
				card = card,
				ghost = ghost,
				scale = scale,
				isPlayed = isPlayed,
				visualPosition = cardVisualPosition[index] or index,
			})

			if isPlayed then
				button.Visible = false
			end
		end
	end

	-- visualPosition (left-to-right ON-SCREEN order, see cardVisualPosition
	-- above) drives the played row's left-to-right reveal, matching how the
	-- cards actually looked in-hand -- NOT click/selection order, which can
	-- be any order the player happened to click them in.
	table.sort(cardGhosts, function(a, b)
		return a.visualPosition < b.visualPosition
	end)

	-- Patron SidebarModule.sidebar slot i always mirrors state.ownedPatrons[i] (see
	-- Sidebar.lua) -- map patronId -> that live Frame reference so
	-- ScorePopup can pulse the right seat. These Frames are NOT cloned --
	-- they're permanent, never destroyed/recreated, so a live reference is
	-- safe to hand off and animate directly.
	local patronSlotFrames = {}
	for i, patron in ipairs(latestState.ownedPatrons or {}) do
		local slot = SidebarModule.patronSlots[i]
		if slot then
			patronSlotFrames[patron.id] = slot.frame
		end
	end

	for id, frame in pairs(require(script.PatronRow).frames()) do patronSlotFrames[id] = frame end -- the big cards take the scoring beats
	return { cardGhosts = cardGhosts, patronSlotFrames = patronSlotFrames }
end

local function refreshScorePreview()
	if not latestState then
		SidebarModule.scorePreviewLabel.Text = "0  x  0"
		return
	end

	local selectedIndices = {}
	for index in pairs(selected) do
		table.insert(selectedIndices, index)
	end
	pcall(function()
		local PR = require(game:GetService("ReplicatedStorage").Shared.Engine.PlayRules)
		local okPlay = #selectedIndices == 0 or PR.allows(latestState, #selectedIndices)
		require(script.ActionButtonFX).setSelection(#selectedIndices, okPlay) -- Play/Discard light up or dim (a round's card-count rule keeps Play dim)
		if #selectedIndices > 0 and not okPlay then SidebarModule.scorePreviewLabel.Text = PR.hint(latestState) or "Select cards..." end
	end)

	local preview = computeHandPreview(selectedIndices)
	require(script.HandHighlight).set(preview and preview.name or nil)
	pcall(function() require(script.PatronRow).setPreview(preview) end) -- the Mult panel by the Patron display shows this same preview
	pcall(function() require(script.HandReadout).set(playButton, nil, nil) end) -- the old line above Play Hand stays hidden: the one readout is the plate under the round plate
	pcall(function() -- v2: hand name, level, chips and mult over the centre score, plus the marks and boon bonus line
		local bonus = require(game:GetService("ReplicatedStorage").Shared.Engine.PreviewBonuses).line(latestState, selectedIndices)
		require(script.Gameplay2).setPreview(preview, latestState and latestState.handLevels, bonus)
	end)
	if not preview then
		SidebarModule.scorePreviewLabel.Text = "Select cards..."
		return
	end

	-- Floor before %d -- chips/mult/score can all end up fractional (a
	-- Rainbow/Iron-Garnish-style xmult, or a Boss Round's chips/mult
	-- halving applied to an odd number), and Lua 5.3's %d hard-errors on
	-- a non-integral float. (See ScorePopup.lua's same guard on the
	-- sequenced reveal's own numbers.)
	SidebarModule.scorePreviewLabel.Text = string.format(
		"%s\n%d x %d = %d",
		preview.name,
		math.floor(preview.chips + 0.5),
		math.floor(preview.mult + 0.5),
		math.floor(preview.score + 0.5)
	)
end

local function onCardClicked(index)
	if not latestState or not RunStateEngine.phaseAllowsCardActions(latestState.phase) then
		return
	end
	if not Shop.tutorial.allows("card", { index = index }) then
		return -- tutorial: only the scripted cards can be picked
	end
	if selected[index] then
		selected[index] = nil
	else
		-- Cap selection at 5 cards (max hand size in this game).
		local count = 0
		for _ in pairs(selected) do
			count = count + 1
		end
		if count >= 5 then
			showWarning("You can play up to 5 cards. Put one back first.")
			return
		end
		selected[index] = true
	end
	SoundModule.playCue(selected[index] and "card_select" or "card_deselect") -- putting a card back has its own softer cue
	refreshCardVisual(index, true)
	pcall(function() require(script.HandLiftReport).print(handFrame, index) end)
	refreshScorePreview()

	-- INTERACTIVE TUTORIAL: a no-op unless the walkthrough is both active
	-- AND currently sitting on its "select cards" step -- see that
	-- module's own header. Recounts rather than reusing `count` above
	-- since that local is only computed on the "selecting" branch, not
	-- the "deselecting" one.
	local selectedCount = 0
	for _ in pairs(selected) do
		selectedCount = selectedCount + 1
	end
	local preview = selectedCount > 0 and computeHandPreview(selectedIndicesArray())
	local weakHand = preview and preview.name == "High Card" and latestState.discardsRemaining > 0
	Shop.tutorial.notifySelectionChanged(selectedCount, weakHand, selected)
end

-- LAYOUT FEATURE 4 (Sort Hand): returns an array of indices INTO handData,
-- in the order cards should be displayed left-to-right. Purely a display
-- order -- handData itself (the server's actual hand array) is never
-- reordered, so selection/PlayHand/Discard (which work off the ORIGINAL
-- index, not visual position) stay correct regardless of sort mode.
local RANK_SORT_INDEX = {}
for i, rank in ipairs(Deck.RankOrder) do
	RANK_SORT_INDEX[rank] = i
end
local SUIT_SORT_INDEX = {}
for i, suit in ipairs(SUIT_DISPLAY_ORDER) do
	SUIT_SORT_INDEX[suit] = i
end

local function sortedHandIndices(handData, sortMode)
	local order = {}
	for i in ipairs(handData) do
		table.insert(order, i)
	end
	if sortMode == "rank" then
		table.sort(order, function(a, b)
			local cardA, cardB = handData[a], handData[b]
			local rankA, rankB = RANK_SORT_INDEX[cardA.rank] or 99, RANK_SORT_INDEX[cardB.rank] or 99
			if rankA ~= rankB then
				return rankA < rankB
			end
			return (SUIT_SORT_INDEX[cardA.suit] or 99) < (SUIT_SORT_INDEX[cardB.suit] or 99)
		end)
	elseif sortMode == "suit" then
		table.sort(order, function(a, b)
			local cardA, cardB = handData[a], handData[b]
			local suitA, suitB = SUIT_SORT_INDEX[cardA.suit] or 99, SUIT_SORT_INDEX[cardB.suit] or 99
			if suitA ~= suitB then
				return suitA < suitB
			end
			return (RANK_SORT_INDEX[cardA.rank] or 99) < (RANK_SORT_INDEX[cardB.rank] or 99)
		end)
	end
	return order
end

-- Order-independent so a Sort Hand click (same cards, different order)
-- doesn't register as a "new" hand -- see lastHandSignature above.
local function handSignature(handData)
	local parts = {}
	for _, card in ipairs(handData) do
		table.insert(parts, card.suit .. tostring(card.rank))
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

local function rebuildHand(handData, phase)
	-- CARD ART: function-scoped, NOT a new top-level local (this file is
	-- right up against Lua's 200-local-per-chunk ceiling). require() is
	-- cached by Roblox, so once per rebuildHand is cheap.
	local cardArtModule = require(script.ArtAssets)
	local cardFaceTemplate = cardArtModule.cardFaceTemplate
	local cardFaceModule = require(script.CardFace)

	local newSignature = handSignature(handData)
	local isNewHand = newSignature ~= lastHandSignature
	lastHandSignature = newSignature
	-- FLOW FIX: deal animations (fly-in, DealFlip) only run while the phase
	-- is "playing". A skip deals the next round's hand while Round Select is
	-- up; build it silently now and forget the signatures, so pressing Select
	-- rebuilds the hand as a fresh deal with the animation.
	local mayAnimate = RunStateEngine.phaseAllowsCardActions(phase)
	if not mayAnimate then
		isNewHand = false
		lastHandSignature = nil
		pendingNewCardCount = nil
	end

	-- See lastHandRenderSignature's comment above. Skips the whole
	-- destroy/rebuild below when neither the hand's cards nor its sort mode
	-- have changed since the last call -- cardButtons/cardScales/
	-- cardVisualPosition/selected/hoveredIndex are all left exactly as they
	-- were, so an unrelated render (Shop purchase, Theme equip, a Tips
	-- pulse, ...) no longer costs a full hand rebuild or clears the
	-- player's selection.
	local renderSignature = newSignature .. "|" .. tostring(handSortMode)
	if renderSignature == lastHandRenderSignature then
		return
	end
	lastHandRenderSignature = mayAnimate and renderSignature or nil

	-- dealFromIndex: raw hand indices >= this are the ones that should fly
	-- in. If pendingNewCardCount is set, only the trailing N raw indices
	-- (the newly-drawn replacements -- see removeIndicesFromHand in
	-- RunState.lua) deal in; everything before that is a KEPT card and
	-- should just be redrawn in place. Otherwise (round start / Next Round
	-- / Restart / New Run) the whole hand is fresh, so deal everyone in.
	local dealFromIndex = 1
	if isNewHand and pendingNewCardCount then
		dealFromIndex = math.max(1, #handData - pendingNewCardCount + 1)
	end
	pendingNewCardCount = nil

	for _, child in ipairs(handFrame:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	cardButtons = {}
	cardScales = {}
	cardVisualPosition = {}
	selected = {}
	hoveredIndex = nil; settleHover(true)

	local displayOrder = sortedHandIndices(handData, handSortMode)

	for visualPosition, index in ipairs(displayOrder) do
		local card = handData[index]

		-- A fixed-size "slot" keeps UIListLayout stable; the button inside
		-- it can grow past the slot's bounds on hover/select without
		-- shoving the other cards around.
		local slot = Instance.new("Frame")
		-- Real size is set by CardFace.layoutHand after the loop (fits the
		-- window); this is just a sane starting value.
		slot.Size = UDim2.new(0, 84, 0, 122)
		slot.BackgroundTransparency = 1
		slot.LayoutOrder = visualPosition
		slot:SetAttribute("HandIndex", index) -- stable tag for the tutorial spotlight (hand is rebuilt every deal)
		slot.Parent = handFrame
		require(script.PlayRailLip).addCardShadow(slot) -- soft contact shadow under the card, behind it

		local button = Instance.new("TextButton")
		button.Size = UDim2.fromScale(1, 1)
		button.Position = UDim2.fromScale(0.5, 0.5)
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 20
		-- Fallback fill -- shown if cardFaceTemplate below is ever the
		-- "rbxassetid://0" placeholder or fails to load (see
		-- Client/ArtAssets.lua). No longer tweened for selection; see the
		-- UIStroke-based cue below and in refreshCardVisual.
		button.BackgroundColor3 = currentTheme.colors.cardBase
		-- Own Text left blank -- rank/suit render via cardRankSuitLabel
		-- below instead, a CHILD of button, so it's guaranteed to draw on
		-- top of cardArt regardless of how a TextButton's own Text and its
		-- children's render order interact.
		button.Text = ""
		button.Parent = slot
		-- VisualHelpersModule.roundCorner, not VisualHelpersModule.polishButton: VisualHelpersModule.polishButton now also adds the
		-- gold-chrome UIStroke, and a card already has its own
		-- SelectionStroke below -- the card art shouldn't get a permanent
		-- gold border, and the selection cue needs to be its only stroke.
		VisualHelpersModule.roundCorner(button, 8)

		-- CARD ART: the single blank-centered card-face template (see
		-- ArtAssets.lua's header), the same image for all 52 cards --
		-- rank/suit is cardRankSuitLabel's text on top of it. Stretch, not
		-- Crop, so the whole template fits the portrait button. ZIndex 1 -- one
		-- below cardRankSuitLabel and the Garnish/Special/Stamp badge
		-- further below (both ZIndex 2) -- so it's always a backdrop,
		-- never covering the text or badge. VisualHelpersModule.roundCorner matches
		-- VisualHelpersModule.polishButton's own radius above so the image's corners read as
		-- rounded too, without needing button.ClipsDescendants (untouched
		-- elsewhere).
		local cardArt = Instance.new("ImageLabel")
		cardArt.Name = "CardArt"
		cardArt.Size = UDim2.fromScale(1, 1)
		cardArt.BackgroundTransparency = 1
		cardArt.BorderSizePixel = 0
		cardArt.ScaleType = Enum.ScaleType.Stretch
		cardArt.Image = cardFaceTemplate
		cardArt.ImageColor3 = Color3.fromRGB(table.unpack(require(game:GetService("ReplicatedStorage").Shared.Engine.CardFaceArt).PARCHMENT.base)) -- warm parchment (Concept T): the pure ivory face glared next to the warm painted room (menu and table share this warmth)
		cardArt.Visible = cardFaceTemplate ~= "" -- missing Image id: the button's flat ivory fill shows
		cardArt.ZIndex = 1
		cardArt.Parent = button
		do -- crop off the picture's opaque checker margin (the pale corner blocks), see Engine/CardFaceArt
			local r = require(game:GetService("ReplicatedStorage").Shared.Engine.CardFaceArt).rect()
			cardArt.ImageRectOffset, cardArt.ImageRectSize = Vector2.new(r.x, r.y), Vector2.new(r.w, r.h)
		end
		VisualHelpersModule.roundCorner(cardArt, 6)

		-- The card's rank/suit -- always shown. Not a fallback anymore:
		-- the face template's center is blank on purpose, so this text IS
		-- how every card reads its rank/suit, art or no art.
		--
		-- REFERENCE-MATCH PASS (Nov 1 2026): a real card layout instead of
		-- one centered "A\n♥" label -- corner rank + small suit, big
		-- center suit, small bottom-right suit. See Client/CardFace.lua.
		local isHiddenWildcard = card.isTrueWildcard and not card.wildcardLocked
		cardFaceModule.build(
			button,
			RANK_NAMES[card.rank] or tostring(card.rank),
			SUIT_SYMBOLS[card.suit] or "?",
			RED_SUITS[card.suit] == true,
			2,
			isHiddenWildcard,
			card -- Garnish / Special / Stamp: the universal pattern is drawn from it (Engine/SpecialPatterns)
		)
		if isHiddenWildcard or card.garnish or card.special or card.stamp or card.mark then -- the Mystery card and every finished card explain themselves on hover (touch uses the long press, Engine/TouchGestures)
			pcall(function()
				local TG = require(ReplicatedStorage.Shared.Engine.TouchGestures)
				local CW = require(ReplicatedStorage.Shared.Engine.CardWords)
				addTooltip(button, function() return TG.isMystery(card) and TG.MYSTERY_TIP or CW.tooltip(card) end)
			end)
		end

		-- PHASE C ("mind-blowing plan" Signature Mechanic): the one True
		-- Wildcard card shows "???" instead of its real dealt rank/suit
		-- right up until it actually resolves (RunState.playHand) --
		-- its real identity isn't the point yet, so showing it would just
		-- spoil the reveal. The card-face template carries no rank/suit of
		-- its own, so swapping this label's text is all it takes.
		-- (Handled by CardFace.build's hiddenWildcard argument above.)

		-- SELECTION/HOVER CUE (redesign for the card-art rollout): this
		-- used to be button.BackgroundColor3 tweening between the theme's
		-- cardBase/cardSelected colors -- completely invisible now that
		-- cardArt sits on top of it. Replaced with a UIStroke glow, tweened
		-- in refreshCardVisual below -- stays visible with or without the
		-- art image, and reads at least as clearly as the old color swap
		-- did. Starts fully transparent; refreshCardVisual dials it in the
		-- moment this card is first hovered/selected.
		do -- the card button has no corner of its own: give it the pick edge's radius so the selection stroke follows the card shape and its rotation
			local bc = Instance.new("UICorner"); bc.Name = "CardCorner"; bc.CornerRadius = UDim.new(0.06, 0); bc.Parent = button
		end
		local cardStroke = Instance.new("UIStroke")
		cardStroke.Name = "SelectionStroke"
		cardStroke.Color = currentTheme.colors.cardSelected
		cardStroke.Thickness = 1
		cardStroke.Transparency = 1
		cardStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		cardStroke.Parent = button
		do -- the pick edge: a see-through frame at a high ZIndex so the neighbour's card art (also absolute under Global) cannot cover it
			local e = Instance.new("Frame"); e.Name = "PickEdge"; e.BackgroundTransparency = 1; e.BorderSizePixel = 0; e.Active = false
			e.Size = UDim2.fromScale(1, 1); e.ZIndex = button.ZIndex + 60; e.Visible = false
			local ec = Instance.new("UICorner"); ec.CornerRadius = UDim.new(0.06, 0); ec.Parent = e
			local es = Instance.new("UIStroke"); es.Color = Color3.fromRGB(240, 200, 90); es.Thickness = 3; es.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; es.Parent = e
			e.Parent = button
		end

		-- PHASE 1B: Garnish/Special/Stamp visual treatment. Doesn't need
		-- full card art (see the feature-expansion project doc's stated v1
		-- scope) -- just a small corner badge with the relevant icon(s) so a
		-- modified card visibly reads as modified in the hand. Priority
		-- order (rarest/most-impactful first) when a card has more than one:
		-- Special, then Stamp, then Garnish.
		if card.garnish or card.special or card.stamp or card.isTrueWildcard then
			local icons = {}
			-- PHASE C: the True Wildcard's own marker always leads -- it's
			-- a once-per-run identity, not a stacking modifier, so it
			-- reads first regardless of whatever else this card also
			-- carries (before OR after it resolves -- see the RankSuit
			-- "???" override above for the part that's ONLY pre-resolution).
			if card.isTrueWildcard then
				table.insert(icons, "🎴")
			end
			if card.special and Card.Specials[card.special] then
				table.insert(icons, Card.Specials[card.special].icon)
			end
			if card.stamp and Card.Stamps[card.stamp] then
				table.insert(icons, Card.Stamps[card.stamp].icon)
			end
			if card.garnish and Card.Garnishes[card.garnish] then
				table.insert(icons, Card.Garnishes[card.garnish].icon)
			end

			local badge = Instance.new("TextLabel")
			badge.AnchorPoint = Vector2.new(1, 0)
			badge.Position = UDim2.new(1, -2, 0, 2)
			badge.Size = UDim2.new(0, 0, 0, 18)
			badge.AutomaticSize = Enum.AutomaticSize.X
			badge.BackgroundTransparency = 1
			badge.Font = Enum.Font.GothamBold
			badge.TextSize = 14
			badge.TextColor3 = Color3.fromRGB(255, 255, 255)
			badge.TextStrokeTransparency = 0.3
			badge.Text = table.concat(icons, "")
			badge.ZIndex = 2
			-- Parented to `button`, NOT `slot` -- button fills slot exactly
			-- (see button.Size/Position above), so the badge's corner
			-- position reads identically either way, BUT `button` is what
			-- ScorePopup.lua's buildScoreSourceInfo clones into a "ghost"
			-- for the scoring choreography (button:Clone()). A `slot`-
			-- parented badge is a sibling of button, not a descendant, so
			-- Instance:Clone() would never carry it over -- every played/
			-- held card ghost shown during Play Hand's reveal sequence
			-- would silently be missing its Garnish/Special/Stamp icon.
			-- Found via independent review before shipping.
			badge.Parent = button
		end

		local scaleObject = Instance.new("UIScale")
		scaleObject.Scale = BASE_SCALE
		scaleObject.Parent = button

		-- LAYOUT FEATURE 8: deal the card in from the deck widget (bottom
		-- right of the screen) instead of it just popping into place --
		-- only for cards that are actually new (index >= dealFromIndex; see
		-- above), so kept cards after a Play/Discard don't re-deal too.
		if isNewHand and index >= dealFromIndex then
			if not require(script.PlayMotion).deal(button, visualPosition, #handData) then -- calm arc from the deck; else the old fly-in
				-- Calm mode and Fast speed: no tween, the card is simply in its place; the 0.04 s stagger is Engine/HandRefill's
				if require(script.ClientSettings).get("reduceShake") == true or require(script.ClientSettings).get("animSpeed") == "fast" then
					slot:SetAttribute("Dealing", nil)
				else
					button.Position = UDim2.new(0.5, 380, 0.5, 50)
					button.Rotation = 14
					local plan = require(ReplicatedStorage.Shared.Engine.HandRefill).schedule(#handData, false)[visualPosition]
					task.delay(plan and plan.delay or 0, function()
						if button.Parent then
							VisualHelpersModule.tweenTo(button, { Position = UDim2.new(0.5, button.Parent:GetAttribute("FanX") or 0, 0.5, button.Parent:GetAttribute("FanY") or 0), Rotation = button.Parent:GetAttribute("FanRot") or 0 }, plan and plan.dur or 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						end
					end)
				end
			end
			-- Cosmetic back-to-face flip (overlay child of the button; no input/state effect).
			pcall(function()
				local cos = latestState and latestState.cosmetics
				require(script.DealFlip).play(button, visualPosition, cos and cos.cardBackId)
			end)
		end

		cardButtons[index] = button
		cardScales[index] = scaleObject
		cardVisualPosition[index] = visualPosition

		button.MouseButton1Click:Connect(function()
			if require(script.HandTouchFX).swallow() then return end -- the click that ends a touch drag or long press is not a tap
			onCardClicked(index)
			pcall(function() -- Studio diagnostic: which card each click toggled and how many are picked now
				local n = 0
				for _ in pairs(selected) do n = n + 1 end
				print(string.format("[HandHit] click card %d (position %d) -> selected=%s, %d picked", index, cardVisualPosition[index] or 0, tostring(selected[index] == true), n))
			end)
		end)
		-- touch: drag to reorder (cosmetic), long press for the card tooltip (Engine/TouchGestures)
		pcall(function()
			require(script.HandTouchFX).attach(handFrame, slot, button, {
				card = card,
				onReorder = function(map)
					for i, pos in pairs(map) do cardVisualPosition[i] = pos end
				end,
			})
		end)
		pcall(function() -- gold outline on hover (no fill, no grow: the lift is the hand's own), nothing at rest (HoverGlowFX)
			require(script.HoverGlowFX).attach(card, { hit = button, strokeOnly = true, radius = 8, zIndex = card.ZIndex + 3 })
		end)
		button.MouseEnter:Connect(function()
			if require(script.ModalStage).blocks(button) then return end -- a modal is open: hand cards ignore hover
			hoveredIndex = index
			settleHover()
		end)
		button.MouseLeave:Connect(function()
			if hoveredIndex == index then
				hoveredIndex = nil
				task.defer(function() settleHover() end) -- moving straight onto the next card settles once, on its Enter
			end
		end)
	end

	-- REFERENCE-MATCH PASS: size cards to the window + draw the tray.
	cardFaceModule.layoutHand(handFrame)
	pcall(function() require(script.Gameplay2).rehideHand() end) -- a rebuild while a hand is scoring keeps the new cards out from under the played row
end

refreshHandSort = function()
	if latestState and not require(script.RevealHold).holding() then -- (the table stays as it is while a round-ending hand's reveal plays)
		local keep = {} -- a sort only reorders the cards: the picked ones stay picked (Engine/HandSelection)
		for i in pairs(selected) do keep[i] = true end
		rebuildHand(latestState.hand, latestState.phase)
		local restored = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HandSelection")).restore(keep, #latestState.hand)
		for i in pairs(restored) do selected[i] = true; refreshCardVisual(i, false) end
		if next(restored) then refreshScorePreview() end
	end
end

local function render(state)
	state = require(script.PreviewMode).filter(state) -- Card Set Preview is look-only: a sample hand and numbers while it runs
	latestState = state
	pcall(function() require(script.MusicPanel).setState(state, SoundModule) end) -- Music pack ownership and the chosen track

	-- INTERACTIVE TUTORIAL: started only from the menu's "Tutorial"
	-- button now (no auto-start) -- onRender just lets an in-progress
	-- walkthrough react to the new state (e.g. advance once a hand's dealt).
	Shop.tutorial.onRender(state)

	-- BUGFIX (Ahmed's Studio screenshot): a score reveal sequence can
	-- easily still be mid-animation (several anticipation pauses stacked
	-- up) when the hand that was just played WINS the round and the
	-- server's response pushes phase away from "playing" -- e.g. straight
	-- to "shop". Nothing used to stop the in-flight sequence when that
	-- happened, so its played-card ghosts (parented to `root`, which
	-- stays around underneath every overlay) kept flying around ON TOP of
	-- the Shop screen. Cancel any in-flight popup the instant we're no
	-- longer in "playing" -- cheap and safe to call unconditionally
	-- (ScorePopupModule.cancelScorePopup no-ops visually if nothing was showing).
	if state.phase ~= "playing" then
		ScorePopupModule.cancelScorePopup()
	end

	-- SCORING JUICE: background music track, picked from live state every
	-- render -- SoundModule.setMusicTrack no-ops if it's already the right track, so
	-- calling it unconditionally on every state push is cheap. Priority:
	-- Shop (you're browsing, not playing a hand) beats Boss (the target-
	-- score banner) beats plain Gameplay -- matches which one is actually
	-- true first in RunState's own phase/round flow.
	-- one module picks the bed for the screen and runs the tension layer (Engine/MusicMix rules)
	pcall(function() require(script.MusicMixFX).update(state, SoundModule) end)

	-- visual extras never stop the HUD and the Choice screen below from updating
	local okExtras, errExtras = pcall(function()
		require(script.CosmeticSetsView).apply(state)
		require(script.GameplayScene).get().update(state)
	end)
	if not okExtras then warn("[Client] scene update failed: " .. tostring(errExtras)) end
	pcall(function() require(script.CharacterStage).get().update(state) end) -- live characters (before BossFight so it can hide the portrait)
	pcall(require(script.BossFight).get().update, state) -- visual only, never break render
	pcall(require(script.EndlessChips).update, state) -- Crowd Rule chips and banner, display only
	pcall(require(script.BlessingChip).update, state) -- blessing and curse chip, display only
	pcall(require(script.LoginStreakUI).update, state) -- menu strip and login popup, display only
	pcall(require(script.DailyStrip).update, state) -- daily streak, goal and chest strip on the Night map and Run Over, display only
	pcall(require(script.UnlockToast).update, state) -- "Unlocked: ..." toast, display only
	pcall(require(script.MenuRank).update, state) -- Tavern Rank bar on the menu, display only
	pcall(require(script.MenuRegulars).update, state, MenuScreen.menuFrame) -- Tavern Regulars row on the menu, display only
	pcall(require(script.NextGoalBanner).update, state) -- Next Goal line on the menu, display only
	pcall(require(script.MenuTicker).update, state) -- best Night and best hand line on the menu plate
	pcall(require(script.MenuNewRunGate).update, state, MenuScreen.menuNewRunButton) -- New Run... shows after the first hand is played
	pcall(require(script.StorePanel).update, state) -- keeps an open Store current; opens it once after the second run
	pcall(require(script.NewsPanel).update, state) -- News banner on the menu and the News panel, display only
	pcall(require(script.WhatsNewPlate).update, state) -- the one What's new plate on the menu, display only
	pcall(require(script.FeelHooks).update, state) -- coin, discard and shuffle sounds from state changes, audio only
	pcall(require(script.ChoicePanel).update, state) -- start-of-run draft and event cards, display only
	pcall(require(script.FollowPrompt).update, state) -- one-time experience notifications prompt after the first win
	pcall(require(script.QuestsPanel).update, state) -- keeps an open Quests panel current, display only
	pcall(require(script.DailyRewardsPanel).update, state) -- keeps an open Daily Rewards ladder current, display only
	pcall(require(script.FirstTimeHints).update, state) -- one shot hint bubbles (Engine/Hints.lua), display only
	pcall(require(script.LegendCrest).update, screenGui, state) -- Legend crest and gold aura on the name medallion, display only
	pcall(require(script.FlairFX).setState, state) -- equipped Flair for the popups (visual only)
	pcall(require(script.BossScout).update, screenGui, state) -- Boss Scout banner, Counter chip and Rule Ban tokens

	-- GENRE PARITY: an "Ante counter" (1/8, then Endless Mode) -- once
	-- state.night passes the server's nightCap (default 8), there's no
	-- more "/8" to show (you're past it for good), so switch to an
	-- "(Endless)" tag instead.
	local nightCap = state.nightCap or 8
	local clearedHeader = require(ReplicatedStorage.Shared.Engine.PostBoss).sidebarHeader(state)
	if clearedHeader then
		SidebarModule.nightRoundLabel.Text = clearedHeader
	elseif nightCap >= 999 then -- Boss Rush: no Night total to show
		SidebarModule.nightRoundLabel.Text = string.format("Boss Rush: Boss %d", math.floor(state.night or 1))
	elseif state.night > nightCap then
		SidebarModule.nightRoundLabel.Text = string.format("Night %d (Endless) · Round %d", state.night, state.round)
	else
		SidebarModule.nightRoundLabel.Text = string.format("Night %d/%d · Round %d", state.night, nightCap, state.round)
	end
	-- DAILY CHALLENGE (Phase 11) / WEEKLY CHALLENGE + SEED CODES (Phase
	-- 16): show/hide the SidebarModule.sidebar badge based on whatever the server says
	-- THIS run is -- state.isDaily/dailyDateKey (and their Weekly/Seeded
	-- counterparts) are shipped fresh in every serializeState() call, so
	-- this always reflects the actual current run, including after
	-- "New Run..." swaps a seeded run back out for a normal one.
	SidebarModule.setRunModeBadge(state.isDaily, state.dailyDateKey, state.isWeekly, state.weeklyDateKey, state.isSeeded, state.seedCode, state.dailyModifierInfo)
	root:SetAttribute("ToastScreen", require(ReplicatedStorage.Shared.Engine.ToastPlacement).screenOf(state)) -- toasts never cover titles
	pcall(SettingsOverlay.setBlessing, state.runModifier) -- "This run: <blessing>" row in Settings
	pcall(function() -- the seed / date / week also shows in Settings
		local info = require(ReplicatedStorage.Shared.Engine.SeedDisplay).label(state)
		SettingsOverlay.setRunLabel(info and ("This run  |  " .. info.text) or nil)
	end)
	-- POLISH PASS: flash the Tips box gold on a gain, red on a loss/spend --
	-- and the Hands/Discards box red whenever either ticks down (a hand
	-- played or a discard used). Guarded by hasRenderedOnce so a fresh
	-- render (session start, or resyncing into an already-in-progress run)
	-- never flashes for state that was already true, only for something
	-- that visibly CHANGED.
	if hasRenderedOnce and state.tips ~= lastTipsValue then
		VisualHelpersModule.pulseFrame(SidebarModule.tipsBox, state.tips > lastTipsValue and SIDEBAR_TIPS_GAIN_COLOR or SIDEBAR_SPEND_COLOR)
	end
	lastTipsValue = state.tips
	do
		local tipsText = string.format("Tips: %d", state.tips)
		SidebarModule.setIconText("tips", tipsText, "💰 " .. tipsText, tipsText, SidebarModule.tipsLabel.TextSize)
	end

	if hasRenderedOnce
		and (state.handsRemaining < lastHandsRemaining or state.discardsRemaining < lastDiscardsRemaining) then
		VisualHelpersModule.pulseFrame(SidebarModule.handsDiscardsBox, SIDEBAR_SPEND_COLOR)
	end
	lastHandsRemaining = state.handsRemaining
	lastDiscardsRemaining = state.discardsRemaining
	do
		local handsText = string.format("Hands: %d   Discards: %d", state.handsRemaining, state.discardsRemaining)
		SidebarModule.setIconText("hands", handsText, "🃏 " .. handsText, handsText, SidebarModule.handsDiscardsLabel.TextSize)
	end
	DeckWidgetModule.deckCountLabel.Text = require(ReplicatedStorage.Shared.Engine.DeckCountText).format(countRemainingInDeck(state.deckCounts), state.deckView)

	-- LAYOUT FEATURE 5: fill in the Patron slot icons. Since the Patron
	-- slot cap (RunState.patronSlotLimit, default 5) went in, this row
	-- shows YOUR TABLE -- exactly `slotLimit` boxes, filled with the
	-- Patrons you actually own -- NOT a 22-wide preview of the whole
	-- roster (that "which have I collected" view already lives on the
	-- Collection Gallery screen, where it belongs). Slot i shows
	-- state.ownedPatrons[i] if you own that many, otherwise it's an open
	-- seat; slots past the current limit are hidden entirely so the row
	-- never implies more capacity than you actually have.
	do
		local PatronPlaqueModule = require(script.PatronPlaque)
		local ownedPatrons = state.ownedPatrons or {}
		local slotLimit = math.min(state.patronSlotLimit or #ownedPatrons, SidebarModule.MAX_SIDEBAR_PATRON_SLOTS)
		if SidebarModule.fitSeats then SidebarModule.fitSeats(slotLimit) end
		for i = 1, SidebarModule.MAX_SIDEBAR_PATRON_SLOTS do
			local slot = SidebarModule.patronSlots[i]
			if slot then
				if i > slotLimit then
					slot.frame.Visible = false
				else
					slot.frame.Visible = true
					local owned = ownedPatrons[i]
					slot.frame:SetAttribute("Owned", owned ~= nil) -- PlayBoardHud keeps an owned pip filled
					if slot.pulse then slot.pulse.Visible = (owned == nil) end
					if owned then
						-- a filled gold pip: the portrait is on the big card in the Patron Row, no second tiny copy here
						slot.frame.BackgroundColor3 = Color3.fromRGB(222, 182, 104)
						slot.label.Text = ""
						PatronPlaqueModule.updateSlot(slot, nil)
						pcall(function()
							local seatRing = slot.frame:FindFirstChildOfClass("UIStroke")
							if seatRing then seatRing.Color = Color3.fromRGB(96, 64, 36) end
						end)
						-- POLISH PASS: a fresh Patron pop into this seat gets a
						-- one-off scale pop (VisualHelpersModule.popScale -- NOT VisualHelpersModule.pulseFrame, since
						-- this frame's BackgroundColor3 is already meaningful
						-- state that flips every render between owned/empty;
						-- VisualHelpersModule.pulseFrame's color-revert-on-settle would fight that).
						if hasRenderedOnce and not lastPatronSlotOwned[i] then
							VisualHelpersModule.popScale(slot.frame, 1.35, 0.3)
						end
					else
						PatronPlaqueModule.updateSlot(slot, nil)
						local emptyRing = slot.frame:FindFirstChildOfClass("UIStroke")
						if emptyRing then
							emptyRing.Color = Color3.fromRGB(96, 64, 36)
						end
						slot.frame.BackgroundColor3 = Color3.fromRGB(196, 168, 118)
						slot.label.Text = "" -- an empty pip: the "+" lives on the free card in the Patron Row
					end
					lastPatronSlotOwned[i] = (owned ~= nil)
				end
			end
		end
		SidebarModule.patronsCountLabel.Text = string.format("%d/%d", #ownedPatrons, slotLimit)
		require(script.PatronRow).update(state)
		-- PATRON BONDS: glowing threads between bonded seats (Client/BondThreads.lua), built lazily, never fatal.
		pcall(function()
			local threads = SidebarModule.bondThreads
			if not threads then
				threads = require(script.BondThreads).new(SidebarModule.sidebar, SidebarModule.patronSlots)
				SidebarModule.bondThreads = threads
			end
			threads.update(state)
		end)
	end

	-- LAYOUT FEATURE 2: reward mirrors RunState.lua's playHand payout exactly
	-- (tipsPerRoundWin, doubled on a Boss Round) so the SidebarModule.sidebar never shows a
	-- number that doesn't match what you actually get paid.
	local reward = RunStateEngine.DefaultConfig.tipsPerRoundWin
	if state.bossModifier or state.isBossRound then
		reward = reward + RunStateEngine.DefaultConfig.tipsPerRoundWin
	end
	SidebarModule.scoreLabel.Text = string.format("Score: %d / %d\nReward: $%d", state.roundScore, state.targetScore, reward)
	SidebarModule.placeRewardIcon(string.format("Reward: $%d", reward))

	if state.bossModifier and not clearedHeader then
		-- REFERENCE-MATCH PASS: name on a bigger first line, rule text
		-- smaller underneath (SidebarModule.blindInfoLabel has RichText on -- escape so
		-- a "&" or "<" in a description can't break the markup).
		local function esc(text)
			return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
		end
		local bossLine = '<b><font size="16">%s%s</font></b>\n<font size="14" color="#E6D2AA">%s</font>'
		local bossName = esc(state.bossModifier.name)
		local bossRule = esc(state.bossModifier.description)
		SidebarModule.setIconText(
			"boss",
			string.format(bossLine, "", bossName, bossRule),
			string.format(bossLine, "👑 ", bossName, bossRule),
			tostring(state.bossModifier.name),
			17
		)
	else
		-- GENRE PARITY: Small Blind (round 1) / Big Blind (everything
		-- else before the Boss) -- matches RoundSelect.lua's round panel
		-- labels and the 1x/2x score multiplier each one actually gets
		-- (see RunState.blindMultiplierFor).
		-- No crown on a normal round: set the text directly, and make sure
		-- a crown left over from a Boss Round is hidden.
		local postTitle, postRule = require(ReplicatedStorage.Shared.Engine.PostBoss).sidebarRule(state)
		SidebarModule.blindInfoLabel.Text = string.format(
			'<font size="17">%s</font>\n<font size="13" color="#E6D2AA">%s</font>',
			postTitle or (state.round == 1 and "Small Round" or string.format("Big Round %d", state.round)),
			postRule or "No special rules this round."
		)
		SidebarModule.hideLineIcon("boss")
	end

	-- PHASE A (Spectacle pass): one-shot "arrival" beat the first time a
	-- NEW Boss Round shows up -- see BossIntro.lua's header. Gated on
	-- hasRenderedOnce for the same reason the "Unlocked!" popup below is --
	-- resuming/reconnecting mid-Boss-Round shouldn't replay the intro.
	if hasRenderedOnce then
		-- The scene walk-in (GameplayScene) plays first; the intro follows when it ends.
		local scene = require(script.GameplayScene).get()
		if scene.walkInActive() then
			scene.afterWalkIn(function(latest)
				PhaseAModule.announceBossIfNew(latest)
			end)
		else
			PhaseAModule.announceBossIfNew(state)
		end
	end

	rebuildHand(state.hand, state.phase)
	-- Cards the Boss Round switches off are dimmed and tagged "No score". Done here, not inside rebuildHand: the hand is
	-- not rebuilt when only the round's rule changed (a Rule Ban lifts it mid-round), and the marks must follow.
	require(script.CardOutMark).refresh(handFrame, state)
	-- rebuildHand resets `selected` to empty on an actual hand change, and
	-- otherwise leaves it (and the preview) exactly as the player left it --
	-- either way, recomputing here keeps the preview in sync.
	refreshScorePreview()

	if JourneyOverlay.journeyBackdrop.Visible then
		JourneyOverlay.refreshJourney() -- keep "you are here" accurate if it's open across a round change
	end

	-- FEATURE 12: detect newly-owned Patrons and celebrate the first
	-- one with an "Unlocked!" popup. Skipped on the very first render
	-- (session start) so the default theme/starting state doesn't look
	-- "unlocked".
	do
		local ownedPatronIds = {}
		local newPatron = nil
		for _, patron in ipairs(state.ownedPatrons or {}) do
			ownedPatronIds[patron.id] = true
			if hasRenderedOnce and not lastOwnedPatronIds[patron.id] and not newPatron then
				newPatron = patron
			end
		end

		if newPatron then
			local okTier, tier = pcall(function()
				return require(ReplicatedStorage.Shared.Engine.CollectionBook).rarityForId("patrons", newPatron.id)
			end)
			UnlockPopupModule.showUnlockPopup(newPatron.name, newPatron.description, okTier and tier or nil)
		end

		lastOwnedPatronIds = ownedPatronIds
		hasRenderedOnce = true
	end

	-- INTERACTIVE TUTORIAL: captured here, BEFORE lastPhase gets reassigned
	-- just below (same "true previous phase" need as RoundSelectOverlay.rebuildRoundSelect's
	-- own comment a few lines down) -- notifyEnteredShop() itself fires
	-- later, after Shop.rebuildShop(state) actually builds shopBuyListFrame's
	-- rows, not here.
	local justEnteredShop = state.phase == "shop" and lastPhase ~= "shop" and hasRenderedOnce

	-- Round reward popup: fire once, right on the transition INTO "shop"
	-- (i.e. the round was just won), not on every re-render while already
	-- shopping (e.g. after buying a Patron, phase is still "shop").
	if state.phase == "shop" and lastPhase ~= "shop" and hasRenderedOnce and RoundRewardPopupModule.showRoundReward then
		-- BUGFIX: `reward` above only ever mirrored the flat/boss-doubled
		-- payout, so it silently under-reported Patron onRoundWin bonuses
		-- and the universal interest rule -- state.lastRoundReward (set by
		-- RunState.playHand) is the ACTUAL total Tips gained, so prefer it
		-- and only fall back to the old estimate if it's somehow missing.
		local actualReward = state.lastRoundReward or reward
		-- GENRE PARITY: this is also the one moment a win at nightCap
		-- (state.night hasn't advanced past it yet -- that only happens
		-- once "Next Round" is clicked) is visible, so give it a
		-- celebratory headline instead of the usual "Round Complete!".
		-- Can only ever be true for ONE shop visit per run -- state.night
		-- only increases, so this exact equality never holds again.
		local title = nil
		if state.wonRun and state.night == (state.nightCap or 8) then
			title = string.format("🏆 Night %d Cleared: Endless Mode Unlocked!", state.night)
		end
		RoundRewardPopupModule.showRoundReward(actualReward, title, state.lastInterest or 0, state.bossModifier ~= nil)
	end

	-- ROUND SELECT FEATURE: rebuild BEFORE `lastPhase` gets reassigned just
	-- below, so RoundSelectOverlay.rebuildRoundSelect receives the TRUE previous phase (see its
	-- own header comment for why it needs that to tell a confirmed skip
	-- apart from a normal play-through that also ends up back on this
	-- screen).
	if state.phase == "roundSelect" then
		RoundSelectOverlay.rebuildRoundSelect(state, lastPhase)
	end
	-- PHASE A (Spectacle pass): a fresh run starting right after a
	-- gameover screen (by far the common "Play Again" path) clears last
	-- run's "Biggest Hand" stat before GameOver.lua could ever show it
	-- again. The OTHER reset path (RunSetup.lua's "Begin Run", for
	-- starting a new run without ever reaching gameover) is wired via
	-- onBeginRun below.
	if lastPhase == "gameover" and state.phase ~= "gameover" then
		print("[RunReset] table scene reset: a new run began after Run Over")
		PhaseAModule.resetRun()
		require(script.GameplayScene).get().reset()
	end
	lastPhase = state.phase

	RoundSelectOverlay.roundSelectFrame.Visible = (state.phase == "roundSelect")
	pcall(require(script.SidebarSlide).set, root, SidebarModule.SIDEBAR_WIDTH, state.phase == "roundSelect" or state.phase == "shop") -- stats panel away on Round Select and the Counter
	pcall(function() require(script.ConceptTPlay).update(state) end) -- Concept T play screen last, so its layout wins
	pcall(function() require(script.Gameplay2).update(state) end) -- Gameplay v2 (default); the Concept T screen above stands down unless GAMEPLAY_V1
	pcall(function() local BD = require(script.BoardDrawer) BD.install(root) BD.update(state) end) -- left board drawer: handle, chip, slide
	Shop.shopFrame.Visible = (state.phase == "shop")
	GameOverPanel.gameOverFrame.Visible = (state.phase == "gameover")
	if state.phase == "shop" then
		Shop.rebuildShop(state)
		Shop.rebuildMyPatronsTab(state)
		Shop.rebuildMyRecipesTab(state)
		if justEnteredShop then
			Shop.tutorial.notifyEnteredShop()
		end
	else
		-- Left the shop (round advanced, or the run ended) -- close the
		-- Recipe card/suit picker if it was left open, so it doesn't show up
		-- stale (still mid-selection for a recipe from last visit) the next
		-- time the shop opens.
		closeRecipeTargetPanel()
	end

	-- BUGFIX: this used to set gameOverLabel.Text directly, but
	-- gameOverLabel was never actually destructured from GameOverPanel (see
	-- that module's header comment) -- so this line threw "attempt to
	-- index nil with 'Text'" on every single state push once phase ==
	-- "gameover", right up until whatever the LAST successful render() call
	-- managed to draw stayed frozen (in practice, the panel's original
	-- build-time static text, never the dynamic Night/Round line). Fixed by
	-- moving this panel's own text/stats/reveal-animation logic into
	-- GameOver.lua's GameOverPanel.refreshGameOver, which owns its own labels directly.
	if state.phase == "gameover" then
		GameOverPanel.refreshGameOver(state, PhaseAModule.getBest())
	end
end

-- ===== Wire up buttons =====

do -- the Play Hand click handler is shared with DebugGoto playhand so Studio runs the same beats
	local function onPlayClick()
	if not latestState or not RunStateEngine.phaseAllowsCardActions(latestState.phase) then
		return
	end
	if not Shop.tutorial.allows("play") then return end
	local indices = selectedIndicesArray()
	if #indices < 1 then
		showWarning(require(game:GetService("ReplicatedStorage").Shared.Engine.PlayRules).hint(latestState) or "Select 1-5 cards first.")
		pcall(function() require(script.Gameplay2).shakeFor("play") end)
		return
	end
	do -- the round's card-count rule (Full Table, One at a Time, Four on Top, minimums): never send a play the server refuses
		local okCount, why = require(game:GetService("ReplicatedStorage").Shared.Engine.PlayRules).allows(latestState, #indices)
		if not okCount then
			showWarning(why)
			return
		end
	end
	do -- one send per table state: a two finger tap or tap plus key never plays the replacement cards (Engine/PlayGate)
		local Gate = require(game:GetService("ReplicatedStorage").Shared.Engine.PlayGate)
		if not Gate.shared():try(os.clock(), Gate.key(latestState)) then return end
	end
	SoundModule.playCue("card_play")

	-- LAYOUT FEATURE 7: pop the score BEFORE firing the remote, off the same
	-- preview computation the SidebarModule.sidebar already uses -- see computeHandPreview.
	local preview = computeHandPreview(indices)

	if preview then
		-- PHASE A (Spectacle pass, see claude/mind-blowing-plan.md): decide
		-- "legendary" here, not inside ScorePopup.lua, since it needs
		-- latestState.targetScore -- a dependency ScorePopup.lua
		-- deliberately doesn't take (see its own comment). Relative to the
		-- round's OWN target rather than a fixed score, so this keeps
		-- meaning "a genuinely overkill hand" at Night 1 AND at Night
		-- 8/Endless Mode, where target scores are an order of magnitude
		-- apart (see RunState.targetScoreFor). The xmult check catches the
		-- other case: a single huge multiplier chain feels legendary even
		-- on an easy early round that a big score alone wouldn't flag.
		--
		-- PLAYTEST FEEDBACK (Ahmed, right after this first shipped): 1.5x/
		-- xmult>=3 fired constantly once a deck was reasonably built (his
		-- screenshot: 376 vs a 240 target, just 1.57x) -- "too much", it
		-- "stays like this the whole time" because a new one kept
		-- retriggering before the last one finished. Raised meaningfully
		-- so this is a genuinely rare, special moment again, not a
		-- once-or-twice-a-round occurrence.
		-- Score juice inputs (ScorePopup finale: NEW BEST, target-clear pulse).
		preview.targetScore = latestState.targetScore
		preview.roundScoreBefore = latestState.roundScore or 0
		preview.isRunStart = latestState.night == 1 and latestState.round == 1 and (latestState.roundScore or 0) == 0

		-- BUGFIX (Ahmed's report, "SFX doesn't work anymore and when you
		-- play a card, nothing shows" -- right after the card-art rollout):
		-- buildScoreSourceInfo/ScorePopupModule.showScorePopup is pure animation/choreography
		-- -- the card-art rollout added a Clone() of a now-more-complex card
		-- button (CardArt image, RankSuit label, SelectionStroke) plus new
		-- overlay-Frame logic in ScorePopup.lua, any one of which erroring
		-- on some particular hand (a nil/odd card, an asset that hasn't
		-- finished uploading, anything) used to take the ENTIRE click
		-- handler down with it -- which skipped not just the popup's OWN
		-- tick/thud SFX (explaining "SFX doesn't work") but also the
		-- PlayHandRemote:FireServer call below (explaining "nothing shows"
		-- -- the hand doesn't even advance). pcall isolates the
		-- choreography so a bug in the JUICE can never again block the
		-- actual Play Hand action -- worst case now is a silent/missing
		-- popup with the hand still advancing normally and the real error
		-- logged to Output (warn(), not a hard error) so it's easy to spot
		-- and fix for real, instead of silently eating the whole turn.
		--
		-- sourceInfo built ONLY once we know the popup will actually show --
		-- buildScoreSourceInfo hides the played cards' real buttons, so
		-- skipping it on a nil preview avoids ever leaving a card
		-- permanently hidden with nothing showing in its place.
		local ok, sourceInfoOrErr = pcall(buildScoreSourceInfo, indices, preview.wildcardResolution)
		if ok then
			-- SERVER REPORT (Client/PlayReveal.lua, Engine/PlayReport.lua): the reveal waits one round trip for
			-- state.lastPlay and plays what the server really scored (a Lucky hit or a shattered card is the server's
			-- roll, never a second roll made here). With no report in time it plays this preview, which rolls no luck.
			local PlayReport = require(ReplicatedStorage.Shared.Engine.PlayReport)
			local played, held = PlayReport.split(latestState.hand, indices)
			require(script.PlayReveal).begin({
				preview = preview, played = played, held = held,
				seqBefore = latestState.lastPlay and latestState.lastPlay.seq or nil,
				show = function(final)
					final.isLegendary = PlayReport.isLegendary(final.score, final.targetScore, final.breakdown)
					PhaseAModule.recordHand(final)
					-- the board keeps the score from before this hand until the reveal's payout lands (Client/ScoreLand)
					pcall(function() require(script.ScoreLand).hold(final.roundScoreBefore) end)
					local ok2, err2 = pcall(ScorePopupModule.showScorePopup, final, sourceInfoOrErr)
					if not ok2 then
						warn("[WildcardTavern] ScorePopupModule.showScorePopup errored, hand still playing normally: " .. tostring(err2))
						pcall(function() require(script.ScoreLand).land() end) -- no reveal: nothing for the board to wait for
					end
					return ok2 -- false: no reveal is playing, so the next screen must not wait for one (Client/RevealHold)
				end,
			})
		else
			warn("[WildcardTavern] buildScoreSourceInfo errored, hand still playing normally: " .. tostring(sourceInfoOrErr))
		end
	end

	-- The server (RunState.playHand -> removeIndicesFromHand) always keeps
	-- surviving cards in their original relative order and appends the
	-- newly-drawn replacements at the END of state.hand -- so the next
	-- rebuildHand() knows exactly how many trailing raw indices are the
	-- freshly dealt ones. See pendingNewCardCount / dealFromIndex there.
	pendingNewCardCount = #indices

	PlayHandRemote:FireServer(indices)
	pcall(function() -- no reply in 6 s: a calm "did not go through" toast with Try again
		require(script.FriendlyErrorFX).expect("play", function() PlayHandRemote:FireServer(indices) end)
	end)
	Shop.tutorial.notifyHandPlayed()
end
playButton.MouseButton1Click:Connect(onPlayClick)
require(script.TableKeys).actions.play = onPlayClick -- Space / Return / gamepad X
pcall(function() -- Studio-only: DebugGoto playhand selects cards and calls this
	local DG = require(script.DebugGoto)
	DG.playSelected = function(n)
		for k in pairs(selected) do selected[k] = nil end
		for i = 1, n do selected[i] = true end
		onPlayClick()
	end
end)
end

require(script.TableKeys).actions.discard = function() -- the Discard button and the D / X / gamepad Y keys run this same function
	if not latestState or not RunStateEngine.phaseAllowsCardActions(latestState.phase) then
		return
	end
	if not Shop.tutorial.allows("discard") then return end
	if latestState.discardsRemaining <= 0 then
		showWarning("No discards left this round.")
		return
	end
	local indices = selectedIndicesArray()
	if #indices < 1 then
		showWarning("Select 1-5 cards to discard.")
		pcall(function() require(script.Gameplay2).shakeFor("discard") end)
		return
	end
	local function doDiscard()
		do -- same gate as Play Hand: a double tap discards once
			local Gate = require(game:GetService("ReplicatedStorage").Shared.Engine.PlayGate)
			if not Gate.shared():try(os.clock(), Gate.key(latestState)) then return end
		end
		SoundModule.playSfx(SoundModule.SOUND_IDS.discard)
		pendingNewCardCount = #indices -- see the matching comment on Play Hand above
		pcall(function() -- discarded cards arc to the deck pile (Client/CardFlights.lua, none in calm mode or Fast speed)
			local flying = {}
			for _, i in ipairs(indices) do flying[#flying + 1] = cardButtons[i] end
			local px, py = require(script.Gameplay2).discardPoint() -- v2 table: the pile at the bottom right
			require(script.CardFlights).discard(root, flying, DeckWidgetModule.deckWidgetButton.Parent, px and { x = px, y = py } or nil)
		end)
		DiscardRemote:FireServer(indices)
		Shop.tutorial.notifyDiscardUsed()
	end
	-- Settings > Gameplay > Confirm Before Discard.
	if require(script.ClientSettings).get("confirmDiscard") then
		local count = math.floor(#indices)
		local copy = require(game:GetService("ReplicatedStorage").Shared.Engine.ConfirmCopy).discard(count)
		ConfirmDialogModule.showConfirmDialog(copy.message, doDiscard, copy)
	else
		doDiscard()
	end
end
discardButton.MouseButton1Click:Connect(require(script.TableKeys).actions.discard)

do -- keyboard and gamepad handlers that need the hand (Client/TableKeys.lua, Engine/TableKeyMap.lua)
	local keys = require(script.TableKeys).actions
	keys.isActive = function() return latestState ~= nil and RunStateEngine.phaseAllowsCardActions(latestState.phase) end
	keys.handCount = function() return latestState and latestState.hand and #latestState.hand or 0 end
	local function indexAt(pos) -- the card shown at on-screen position pos (a sorted hand shows cards out of hand order)
		for index in ipairs(latestState and latestState.hand or {}) do
			if (cardVisualPosition[index] or index) == pos then return index end
		end
		return nil
	end
	keys.pick = function(pos)
		local index = indexAt(pos)
		if index then onCardClicked(index) end
	end
	keys.highlight = function(pos) -- the gamepad highlight reuses the hover lift
		local old = hoveredIndex
		hoveredIndex = pos and indexAt(pos) or nil
		if old then refreshCardVisual(old, false) end
		if hoveredIndex then refreshCardVisual(hoveredIndex, false) end
	end
	keys.patron = function() -- Q: bring the Patron Power panel back, or say the tip in a line when it is not due
		local PanelFX = require(script.PatronPowerPanelFX)
		local Rules = require(game:GetService("ReplicatedStorage").Shared.Engine.PatronPowerPanel)
		if not (PanelFX.reopen and PanelFX.reopen()) then showWarning(Rules.BODY) end
	end
end

Shop.nextRoundButton.MouseButton1Click:Connect(function()
	if not Shop.tutorial.allows("nextRound") then return end
	SoundModule.playClickSfx()
	AdvanceRoundRemote:FireServer()
	Shop.tutorial.notifyNextRoundClicked()
end)

GameOverPanel.playAgainButton.MouseButton1Click:Connect(function()
	SoundModule.playClickSfx()
	pcall(require(script.OverlayManager).closeAllExcept, "") -- ends Card Sets Preview mode and closes any panel, so no backdrop is left up over the new run
	RestartRunRemote:FireServer()
end)

-- Back to Tavern: same as Settings > Main Menu, sends nothing to the server.
GameOverPanel.tavernButton.MouseButton1Click:Connect(function()
	SoundModule.playClickSfx()
	pcall(require(script.OverlayManager).closeAllExcept, "")
	root.Visible = false
	MenuScreen.menuFrame.Visible = true
end)

-- PAID CONTINUE: the server prompts the Developer Product purchase and
-- grants it in ProcessReceipt; the next state push takes us back to play.
-- No new top-level locals here: this script's main chunk is at Luau's
-- 200-local limit.
GameOverPanel.continueButton.MouseButton1Click:Connect(function()
	SoundModule.playClickSfx()
	remotes:WaitForChild("RequestContinue"):FireServer()
end)

-- SERVER-REPLY TIMEOUT: menu buttons that need the server go inactive until a
-- StateUpdated arrives; after 5s with no reply they show a message and re-enable.
do
	local REPLY_TIMEOUT = 5
	local stateCount = 0
	StateUpdatedRemote.OnClientEvent:Connect(function()
		stateCount += 1
	end)
	local function guard(button, needsFreshState)
		button.MouseButton1Click:Connect(function()
			if not button.Active then
				return
			end
			if not needsFreshState and latestState ~= nil then
				return -- already have server data, nothing to wait for
			end
			local startCount = stateCount
			button.Active = false
			task.delay(REPLY_TIMEOUT, function()
				button.Active = true
				if stateCount == startCount then
					showWarning("The tavern server isn't answering yet. Please try again in a moment.")
				end
			end)
			-- Re-enable early as soon as the reply lands.
			task.spawn(function()
				local t = 0
				while t < REPLY_TIMEOUT and stateCount == startCount do
					t += 0.1
					task.wait(0.1)
				end
				button.Active = true
			end)
		end)
	end
	guard(MenuScreen.menuPlayButton, false)
	guard(MenuScreen.menuJourneyButton, false)
	guard(MenuScreen.menuDailyChallengeButton, true)
	guard(MenuScreen.menuWeeklyChallengeButton, true)
end

task.spawn(function() pcall(function() require(script.FriendlyErrorFX).watchLoading() end) end) -- "Loading your save" while a slow load waits

StateUpdatedRemote.OnClientEvent:Connect(function(state)
	pcall(function() -- a reply arrived: nothing is pending, and a save that cannot happen is told once in plain words
		local fe = require(script.FriendlyErrorFX)
		fe.arrived()
		fe.watchState(state)
	end)
	require(script.ClientSettings).loadFromServer(state.settings)
	if state.onboardingHint then
		-- After the score reveal, which would otherwise cover the banner.
		local hint = state.onboardingHint
		task.delay(4.5, function()
			showWarning(hint)
		end)
	end
	local revealStarted = false
	pcall(function() revealStarted = require(script.PlayReveal).onState(state) == true end) -- a held score reveal starts now, with the server's report
	-- A hand that ends the round or the run keeps the table up until its reveal has landed (Client/RevealHold): drawing
	-- the next screen at once cut that reveal off in the frame it began. A state that is kept back still becomes
	-- latestState now, so nothing at the table takes input while the reveal plays.
	if require(script.RevealHold).deliver(state, revealStarted, render) then
		latestState = state
	end
end)

pcall(function() require(script.DebugGoto).setRenderer(render, function() return latestState end, { showScorePopup = ScorePopupModule.showScorePopup, packSelect = Shop.debugPackSelect, packConfirm = Shop.debugPackConfirm }) end) -- Studio-only screens
pcall(function() require(script.PreviewMode).setRenderer(render) end) -- Preview mode draws the real state again when it ends
do -- the Menu stays usable until Play: no table or run modal over it after an abandon (Client/MenuGate.lua, Engine/MenuGate.lua)
	local ok, err = pcall(function()
		require(script.MenuGate).install({ screenGui = screenGui, root = root, menuFrame = MenuScreen.menuFrame, rerender = function()
			if latestState then render(latestState) end
		end })
	end)
	if not ok then warn("[Client] MenuGate failed: " .. tostring(err)) end
end

do -- STATE RESYNC: the push sent at join can land before this listener exists, which left an empty table behind Play.
	-- Ask once now, and again every 2 s until a state has arrived (the server answers with the current table).
	local request = remotes:WaitForChild("RequestState")
	task.spawn(function()
		for _ = 1, 8 do
			if latestState ~= nil then return end
			request:FireServer()
			task.wait(2)
		end
	end)
end
do -- Studio trace: Play pressed but the run never showed (prints the open popup stack so the blocker can be named)
	MenuScreen.menuPlayButton.MouseButton1Click:Connect(function()
		pcall(function() require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ContentArt")).releaseDeferred(4); require(script.LazyPanel).playPressed() end) -- Collection and account art load after the table is up; Round Select builds in idle time
		task.delay(2, function()
			if latestState == nil then
				warn("[Play trace] no table state received 2 s after Play (asking the server again)")
				remotes:WaitForChild("RequestState"):FireServer()
				return
			end
			local gui = screenGui
			local choiceUp = gui:FindFirstChild("ChoiceBackdrop")
			if latestState.choice and choiceUp and not choiceUp.Visible and not MenuScreen.menuFrame.Visible then
				local open = {}
				for _, child in ipairs(gui:GetChildren()) do
					if child:IsA("GuiObject") and child.Visible and child.Name:sub(-8) == "Backdrop" then open[#open + 1] = child.Name end
				end
				warn("[Play trace] choice pending but not shown; open popups: " .. (#open > 0 and table.concat(open, ", ") or "none"))
				pcall(require(script.ChoicePanel).refresh)
			end
		end)
	end)
end
