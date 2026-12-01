--[[
	Client/ScorePopup.lua
	The step-by-step scoring sequence -- Play Hand triggers a step-by-step
	choreography: the played cards lift into a row, each scoring card (left
	to right) pops/highlights while its own chip/mult number flies up into
	the HUD, held cards get a brief in-place nudge for Iron Garnish, owned
	Patrons pulse in the sidebar when their bonus fires, then a finale slams
	the real total home and the played cards drop away.

	FULL CHOREOGRAPHY PASS (this rewrite): Ahmed pasted a very detailed
	field-by-field breakdown of that sequence and asked for the full thing,
	after being warned it's a real architecture change (a genuine
	played-card row that survives the server round-trip) rather than a
	quick tweak to the existing HUD-only popup. Kept from the prior pass,
	unchanged in spirit: color-coded elastic numbers (blue Chips / red Mult
	/ purple XMult), an escalating-pitch tick sound per entry, screen shake
	+ particle bursts scaled to payout size, an anticipation pause before a
	big XMult, and a pitched-down "thud" finale.

	NEW this pass, tracing each breakdown entry back to what caused it (see
	Scoring.lua's `breakdown[i].source` -- the whole reason that field
	exists is to make this file possible without any id-plumbing):
	  - Played cards are cloned into screen-space "ghost" Instances (see
	    init.client.lua's buildScoreSourceInfo) that lift into a centered
	    row above the hand the instant Play Hand is clicked -- immune to
	    rebuildHand() destroying the real hand out from under the
	    animation the moment the server responds.
	  - The active scoring card's ghost pops/scales/flashes while its
	    number visibly flies from the card to the matching Chips/Mult box
	    (split out of the old single "chips x mult" label into two boxes
	    specifically so there's a real blue box and a real red box to fly
	    into, matching the spec).
	  - The OTHER played cards dim slightly while one is active -- a
	    "focus" cue standing in for the spec's camera micro-zoom. This is
	    a deliberate substitute, not a shortcut: the game is pure 2D UI
	    and never touches the Camera/character, so "focus" here is a
	    UI-only dim/highlight trick, same philosophy as screenShake
	    jittering the UI root instead of the camera.
	  - Held cards get a smaller in-place highlight for Iron Garnish
	    (no row, they never left the hand).
	  - Owned Patrons pulse their actual Sidebar seat (scale + color
	    flash) when their bonus/Special fires, with their own number
	    flying from the seat to the HUD.
	  - `kind = "tips"` entries (new in Scoring.lua this pass -- Gold
	    Stamp / Lucky Garnish procs / a Patron's flat tips bonus) get a
	    small floating "+N Tips" flash instead of flying into a box (there
	    isn't a dedicated Tips box in this popup).
	  - Brittle Garnish cards that broke this hand (preview.brokenCards)
	    get a shatter effect and are destroyed early instead of joining
	    the calmer end-of-sequence drop-off.
	  - At the very end, played-card ghosts drop off toward the deck
	    widget (bottom-right -- the same landmark new cards deal IN from),
	    mirroring "played cards drop into the discard pile."

	Every one of the above degrades gracefully to the OLD center-HUD-only
	behavior if a ghost/slot can't be found (e.g. sourceInfo wasn't passed,
	or a card reference doesn't match anything) -- see findGhostForCard/
	patronSlotFrames lookups below returning nil. Nothing here can hard
	fail just because the choreography's optional pieces didn't resolve.

	The running chips/mult totals shown DURING the sequence are computed by
	replaying the same breakdown the engine returned (summing every
	"chips" entry and multiplying every "xmult" entry into "mult" gives
	back EXACTLY preview.chips/preview.mult -- see Scoring.calculate's own
	comment on why breakdown is purely additive data), so there's no way
	for the animation to end on a different number than what you actually
	get paid. The finale re-sets the boxes to preview.chips/preview.mult
	directly anyway, as a belt-and-suspenders guard against float drift.

	A hand with lots of Patrons/Garnishes can generate a LOT of breakdown
	entries (worst case: 5 cards x up to ~3 triggers each, plus 5 Patrons x
	up to ~3 bonuses each plus a Special = 50+). MAX_ANIMATED_ENTRIES caps
	how many get their own animated beat so one huge hand can't turn into
	a multi-second slog -- everything past the cap still counts toward the
	running/final totals, it just doesn't get its own pop/tick/shake/fly.

	Extracted out of init.client.lua as part of splitting the client script
	into smaller, per-feature files. showScorePopup is called from
	playButton's click handler elsewhere in init.client.lua, so it comes
	back out of the require() call.

	deps fields:
		root           -- Frame, the popup's parent AND the screen-shake target
		tweenTo        -- function(instance, props, duration, easingStyle?, easingDirection?)
		screenShake    -- function(target, intensity, duration?) -- see VisualHelpers.lua
		particleBurst  -- function(screenPosition, color, count, options?) -- see ParticleBurst.lua
		playPitched    -- function(sound, pitch?, volume?) -- see Sound.lua
		chipTickSound, multTickSound, xmultTickSound, payoutThudSound -- Sound instances, see Sound.lua
		deckWidgetButton -- optional GuiObject, drop-off target for played ghosts (bottom-right deck widget)
		hasFastForwardPass -- optional function() -> boolean, live getter -- QoL Game Pass
		                       (Phase 9): with Animation Speed "Fast", upgrades the speed-up
		                       to the pass's full divisor (see pace()). Checked once at the top of each
		                       showScorePopup call, not per-entry -- a hand already mid-reveal
		                       finishes at whatever pace it started at.

	Returns:
		{
			showScorePopup = function(preview, sourceInfo),
			-- preview: { name, chips, mult, score, breakdown, brokenCards }
			--   from computeHandPreview(). breakdown/brokenCards may be nil
			--   (e.g. if the preview computation failed) -- the popup
			--   still shows correctly, it just skips straight to the finale.
			-- sourceInfo: { cardGhosts, patronSlotFrames } from
			--   init.client.lua's buildScoreSourceInfo(indices), called
			--   right before this. May be omitted/nil -- everything below
			--   just falls back to the old center-HUD-only behavior.
		}
]]

return function(deps)
	local root = deps.root
	local tweenTo = deps.tweenTo
	local screenShake = deps.screenShake
	local particleBurst = deps.particleBurst
	local playPitched = deps.playPitched
	local SoundFX = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("SoundFX"))
	local CueBridge = require(script.Parent.Cue)
	local chipTickSound = deps.chipTickSound
	local multTickSound = deps.multTickSound
	local xmultTickSound = deps.xmultTickSound
	local payoutThudSound = deps.payoutThudSound
	local deckWidgetButton = deps.deckWidgetButton
	local hasFastForwardPass = deps.hasFastForwardPass
	local Snap = require(script.Parent.ScoreSnapFX) -- the pop, float labels, count up, xmult punch (Engine/ScoreSnap has the numbers)
	Snap.init({ root = root, screenShake = screenShake })

	-- Blue = Chips, Red = Mult, Purple = XMult, Green = Tips -- Blue/Red/
	-- Purple straight from Ahmed's original juice spec; Tips added this
	-- pass (green is the standard "money" association, and it's clearly
	-- distinct from the other three so it never reads as a chips/mult
	-- entry by mistake).
	local KIND_COLORS = {
		chips = Color3.fromRGB(110, 180, 255),
		mult = Color3.fromRGB(255, 110, 110),
		xmult = Color3.fromRGB(200, 130, 255),
		tips = Color3.fromRGB(130, 230, 150),
	}
	local FINALE_DEFAULT = Color3.fromRGB(255, 214, 130)
	local FINALE_COLOR = FINALE_DEFAULT -- reassigned per hand from the equipped Flair (Engine/Flair.lua Score Numbers)
	local SHATTER_COLOR = Color3.fromRGB(210, 230, 255)

	-- PHASE A (Spectacle pass, Oct 2026, see claude/mind-blowing-plan.md):
	-- "Legendary Hand" moment -- a short freeze-frame beat BEFORE the
	-- normal reveal sequence starts, for a genuinely huge hand. Whether a
	-- given hand qualifies is decided by the CALLER (init.client.lua sets
	-- preview.isLegendary -- it has latestState.targetScore, which this
	-- module deliberately doesn't take as a dep), so this file only ever
	-- reacts to that one boolean field, same as every other optional
	-- preview/sourceInfo field this file already degrades gracefully
	-- without (see the file header).
	--
	-- PLAYTEST FEEDBACK (Ahmed, right after this first shipped): the
	-- first version also boosted every per-entry/finale shake+particle
	-- for a legendary hand's WHOLE reveal, on top of the freeze-frame --
	-- reported as "the multipliers are moving by so fast now, I liked it
	-- before where it was slower and you can take in the effects." That
	-- boost is gone (see entryMagnitude's call site and the finale below)
	-- -- a legendary hand's ENTIRE distinction is now the freeze-frame
	-- beat at the start; the reveal that follows is identical to a normal
	-- hand's, same intensity Ahmed already tuned it to.
	local LEGENDARY_BANNER_COLOR = Color3.fromRGB(255, 221, 140)
	local LEGENDARY_FLASH_COLOR = Color3.fromRGB(255, 225, 160)
	local LEGENDARY_FREEZE_HOLD = 0.45 -- how long the banner lingers before the normal per-entry reveal continues

	-- PHASE C ("mind-blowing plan" Signature Mechanic): the True Wildcard's
	-- OWN one-time freeze-frame beat -- same shape as the Legendary Hand
	-- banner above (built once, reused), but its own color (a distinct
	-- purple/violet, not gold, so the two never read as the same event)
	-- and dynamic text set fresh each time it fires, since WHICH card it
	-- became is different every run. See showScorePopup's wildcardResolution
	-- block below for when this actually plays -- driven by
	-- Client/init.client.lua's computeHandPreview, which only ever sets
	-- preview.wildcardResolution the ONE time this card is actually played
	-- unresolved (never from the live sidebar preview, which never calls
	-- this file at all).
	local WILDCARD_BANNER_COLOR = Color3.fromRGB(205, 170, 255)
	local WILDCARD_FLASH_COLOR = Color3.fromRGB(190, 160, 255)
	-- How long the banner holds before the reveal goes on. It was 0.5: measured in Studio the line was readable for
	-- about 0.6 s, too short to read which card the Mystery card became, and this happens once in a run. With its
	-- fades (0.12 in, 0.4 out) the banner is on screen for 1.7 s, under its 2.5 s safety net.
	local WILDCARD_FREEZE_HOLD = 1.2

	-- PACING: Ahmed's first playtest of the old HUD-only popup couldn't
	-- read the per-entry text before it was replaced by the next one, and
	-- a later full-sequence playtest still felt too fast across the board
	-- (not just the finale) -- these knobs slow the WHOLE choreography
	-- down, not just any one piece of it. ENTRY_STAGGER is the main knob
	-- if it ever needs adjusting again; MAX_ANIMATED_ENTRIES is kept low
	-- to match, so a big hand's worst-case total duration doesn't balloon
	-- just because each individual beat got slower.
	local MAX_ANIMATED_ENTRIES = 8 -- see file header -- caps worst-case sequence length
	local BASE_PITCH = 1.0
	local PITCH_STEP = 0.045 -- per-entry pitch increment -- "increment sequentially along a musical scale"
	local MAX_PITCH = 1.7
	local HIGH_TIER_XMULT = 2 -- xmult entries at/above this get an anticipation pause before they land
	-- PACING: Ahmed's report -- playing a single card as a High Card hand
	-- (e.g. "Ace of Clubs +11 Chips") still went by so fast he had to
	-- screenshot it to read it, even at 0.75s. A short hand only has 1-2
	-- entries total, so there's nothing else filling the sequence to make
	-- it feel deliberate -- the one line that matters needs to actually
	-- hold long enough to read on its own, not just relative to a longer
	-- sequence. Bumped again to 1.3s.
	local ENTRY_STAGGER = 0.9 -- seconds each scoring line stays up (Engine/ScorePopupRules.HOLD, tested)
	local ANTICIPATION_PAUSE = 0.4 -- a short breath before a big xmult lands
	local FLY_DURATION = 0.4 -- < ENTRY_STAGGER, so a flying number always lands before the next entry starts
	local GHOST_LIFT_DURATION = 0.4 -- played row "lift out of hand" tween
	local DROPOFF_DURATION = 0.4 -- played row "drop into discard" tween at the end
	-- BUGFIX (report: "the sound effect... with the explosions doesn't
	-- fit"): dropOffPlayedGhosts used to fire in the exact same instant as
	-- the finale's payout thud + particle burst below, which made the loud
	-- "explosion" read as if it belonged to the cards quietly sliding back
	-- to the deck. This short gap lets the burst/thud land and read as its
	-- OWN beat (the payout landing) before the calmer drop-off starts.
	local DROPOFF_START_DELAY = 0.3
	local GHOST_HARD_TIMEOUT = 12 -- last-resort backstop, see showScorePopup's per-ghost task.delay
	-- PACING: how long the finale's final "Chips x Mult" stays on screen
	-- before the popup hides. Was 1.1s originally, 1.6s, then 2.6s in
	-- earlier pacing passes. Trimmed back down to 1.8s here -- Ahmed's
	-- report was that once the played cards drop off toward the deck, the
	-- lingering "Chips x Mult" readout with nothing else happening felt
	-- unnecessary. Now that dropOffPlayedGhosts actually cleans its ghosts
	-- up as soon as they land (see that function's BUGFIX comment) instead
	-- of leaving them frozen at the deck for the rest of this linger, the
	-- dead-air problem is smaller, but the linger itself still doesn't need
	-- to run the full 2.6s to be readable.
	local FINALE_LINGER = 1.0 -- Engine/GameSpeed.BASE.finale

	-- QoL Game Pass (Fast Forward, Phase 9): every task.wait/tween duration
	-- above gets funneled through pace() rather than used directly, so
	-- there's exactly one place that decides how fast the choreography
	-- runs. The divisor (PlayerProfile.animationPaceDivisor: Animation
	-- Speed setting + Fast Forward pass) shrinks every one of those durations by
	-- the same factor -- same relative pacing/
	-- readability the constants above were carefully tuned for (see their
	-- own comments), just compressed, not reshuffled. currentPaceDivisor
	-- is re-read once at the top of each showScorePopup call (not
	-- per-entry) so a hand already mid-reveal can't change speed partway
	-- through if ownership happens to resolve mid-sequence.
	local ClientSettings = require(script.Parent.ClientSettings)
	local HandFlow = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("HandFlow"))
	local PlayerProfileEngine = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayerProfile"))
	local currentPaceDivisor = 1
	local beatRepeats, lastHandName, beatSkip, beatSkipConn = 0, nil, false, nil -- Engine/ScorePacing: same hand again is quicker, a tap skips the gaps
	local function pace(duration)
		if currentPaceDivisor == 1 then
			return duration
		end
		return duration / currentPaceDivisor
	end

	local POPUP_H = 112
	local READOUT_INK = Color3.fromRGB(40, 24, 12)
	local scorePopup = Instance.new("Frame")
	scorePopup.Name = "ScorePopup"
	-- The readout sits ABOVE the played cards (layoutPlayedRow sets Position from the row's top edge),
	-- never over the hand: event line, a parchment pill with Chips x Mult, then the hand name on a dark pill.
	scorePopup.Size = UDim2.new(0, 360, 0, POPUP_H)
	scorePopup.AnchorPoint = Vector2.new(0.5, 0)
	scorePopup.Position = UDim2.new(0.5, 0, 0, 120)
	scorePopup.BackgroundTransparency = 1
	scorePopup.Visible = false
	scorePopup.ZIndex = 25
	scorePopup.Parent = root

	local scorePopupHandName = Instance.new("TextLabel")
	local handPill = Instance.new("Frame")
	handPill.Name = "HandPill"
	handPill.AnchorPoint = Vector2.new(0.5, 0)
	handPill.Position = UDim2.new(0.5, 0, 0, 80)
	handPill.Size = UDim2.new(0, 260, 0, 30)
	handPill.BackgroundColor3 = Color3.fromRGB(44, 28, 16)
	handPill.BackgroundTransparency = 0.05
	handPill.BorderSizePixel = 0
	handPill.ZIndex = 24
	handPill.Parent = scorePopup
	local handPillCorner = Instance.new("UICorner")
	handPillCorner.CornerRadius = UDim.new(0.5, 0)
	handPillCorner.Parent = handPill
	scorePopupHandName.Size = UDim2.new(1, 0, 1, 0)
	scorePopupHandName.BackgroundTransparency = 1
	scorePopupHandName.Font = Enum.Font.GothamBold
	scorePopupHandName.TextSize = 20
	scorePopupHandName.TextColor3 = Color3.fromRGB(255, 230, 180)
	scorePopupHandName.TextStrokeColor3 = Color3.fromRGB(30, 18, 8) -- dark brown outline: readable over the gold Golden Gala room
	scorePopupHandName.TextStrokeTransparency = 0.15
	scorePopupHandName.Text = ""
	scorePopupHandName.ZIndex = 25
	scorePopupHandName.Parent = handPill

	-- Per Card Set colours (Engine/ThemeScenes.scoreStyle): dark set plate, accent outline and name at 7:1; classic keeps its own look
	local setInkAccent = nil
	local handSetEdge = Instance.new("UIStroke")
	handSetEdge.Name = "SetOutline"
	handSetEdge.Thickness = 2
	handSetEdge.Enabled = false
	handSetEdge.Parent = handPill
	local function applySetInk()
		setInkAccent = nil
		handSetEdge.Enabled = false
		handPill.BackgroundColor3 = Color3.fromRGB(44, 28, 16)
		scorePopupHandName.TextColor3 = Color3.fromRGB(255, 230, 180)
		pcall(function()
			local st = require(script.Parent.SetInk).get() -- Client/SetInk: the set's plate and accent, nil for classic
			if not st then return end
			setInkAccent = st.accent
			handPill.BackgroundColor3 = st.plate
			handSetEdge.Color = st.accent
			handSetEdge.Enabled = true
			scorePopupHandName.TextColor3 = st.accent
		end)
	end

	-- SCORING JUICE, full choreography pass: split out of the old single
	-- "chips x mult" label into a real blue Chips box / red Mult box, so
	-- flying numbers have an actual matching box to merge into (Ahmed's
	-- spec: "the blue Chips box and red Mult box pop directly into the
	-- HUD" / "slam together... as the math completes").
	local readoutPill = Instance.new("Frame")
	readoutPill.Name = "ReadoutPill"
	readoutPill.AnchorPoint = Vector2.new(0.5, 0)
	readoutPill.Position = UDim2.new(0.5, 0, 0, 26)
	readoutPill.Size = UDim2.new(0, 260, 0, 50)
	readoutPill.BackgroundColor3 = Color3.fromRGB(218, 196, 152)
	readoutPill.BorderSizePixel = 0
	readoutPill.ZIndex = 24
	readoutPill.Parent = scorePopup
	local readoutCorner = Instance.new("UICorner")
	readoutCorner.CornerRadius = UDim.new(0.5, 0)
	readoutCorner.Parent = readoutPill
	local readoutEdge = Instance.new("UIStroke")
	readoutEdge.Color = Color3.fromRGB(196, 154, 76) -- gold edge
	readoutEdge.Thickness = 2
	readoutEdge.Parent = readoutPill
	local function readoutOutline(label)
		local o = Instance.new("UIStroke")
		o.Name = "ReadoutOutline"
		o.Color = READOUT_INK
		o.Thickness = 2
		o.Transparency = 0.85 -- ink numbers on parchment need no heavy outline
		o.Parent = label
	end
	local chipsLabel = Instance.new("TextLabel")
	chipsLabel.Size = UDim2.new(0, 105, 0, 50)
	chipsLabel.Position = UDim2.new(0, 10, 0, 0)
	chipsLabel.BackgroundTransparency = 1
	chipsLabel.Font = Enum.Font.GothamBold
	chipsLabel.TextSize = 28
	chipsLabel.TextColor3 = Color3.fromRGB(34, 62, 128)
	chipsLabel.TextStrokeTransparency = 1
	chipsLabel.TextXAlignment = Enum.TextXAlignment.Right
	chipsLabel.Text = "0"
	chipsLabel.ZIndex = 25
	chipsLabel.Parent = readoutPill
	readoutOutline(chipsLabel)

	local xLabel = Instance.new("TextLabel")
	xLabel.Size = UDim2.new(0, 30, 0, 50)
	xLabel.Position = UDim2.new(0, 115, 0, 0)
	xLabel.BackgroundTransparency = 1
	xLabel.Font = Enum.Font.GothamBold
	xLabel.TextSize = 26
	xLabel.TextColor3 = Color3.fromRGB(60, 40, 22)
	xLabel.TextStrokeTransparency = 1
	xLabel.TextXAlignment = Enum.TextXAlignment.Center
	xLabel.Text = "x"
	xLabel.ZIndex = 25
	xLabel.Parent = readoutPill
	readoutOutline(xLabel)

	local multLabel = Instance.new("TextLabel")
	multLabel.Size = UDim2.new(0, 105, 0, 50)
	multLabel.Position = UDim2.new(0, 145, 0, 0)
	multLabel.BackgroundTransparency = 1
	multLabel.Font = Enum.Font.GothamBold
	multLabel.TextSize = 28
	multLabel.TextColor3 = Color3.fromRGB(150, 44, 34)
	multLabel.TextStrokeTransparency = 1
	multLabel.TextXAlignment = Enum.TextXAlignment.Left
	multLabel.Text = "0"
	multLabel.ZIndex = 25
	multLabel.Parent = readoutPill
	readoutOutline(multLabel)

	-- Bump targets for flyNumberToBox's "merge into the box" impact -- see
	-- there. Kept on the boxes themselves (not the whole popup) so a
	-- flying chips number bumps ONLY the blue box, not the red one too.
	local chipsScale = Instance.new("UIScale")
	chipsScale.Parent = chipsLabel
	local multScale = Instance.new("UIScale")
	multScale.Parent = multLabel

	-- SCORING JUICE: the per-entry "what just triggered" line -- e.g.
	-- "King of Hearts  +9 Chips" -- color-coded and separately elastic-
	-- popped from the boxes above it. Kept from the prior pass: even with
	-- per-card ghosts now doing most of the visual work, this line is
	-- still the one place the exact text is always guaranteed readable
	-- regardless of whether a ghost/slot happened to be found.
	local scorePopupEventLabel = Instance.new("TextLabel")
	scorePopupEventLabel.Size = UDim2.new(1, 0, 0, 24)
	scorePopupEventLabel.Position = UDim2.new(0, 0, 0, 0)
	scorePopupEventLabel.BackgroundTransparency = 1
	scorePopupEventLabel.Font = Enum.Font.GothamBold
	scorePopupEventLabel.TextSize = 18
	scorePopupEventLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	scorePopupEventLabel.TextStrokeTransparency = 0
	scorePopupEventLabel.TextStrokeColor3 = Color3.fromRGB(25, 15, 8)
	scorePopupEventLabel.Text = ""
	scorePopupEventLabel.ZIndex = 25
	scorePopupEventLabel.Parent = scorePopup

	-- the readout draws in front of the played cards (ghosts are ZIndex 30 in Global layering), and the event line sits on a dark tab
	scorePopupEventLabel:GetPropertyChangedSignal("Text"):Connect(function()
		scorePopupEventLabel.BackgroundTransparency = scorePopupEventLabel.Text == "" and 1 or 0.25
		local edge = scorePopupEventLabel:FindFirstChild("EventEdge")
		if edge then edge.Enabled = scorePopupEventLabel.Text ~= "" end
		pcall(function() -- v2 table: an empty line draws nothing, and while it shows the name banner behind it is hidden (no ghost name or bar)
			local okA, v2 = pcall(function() return require(script.Parent.Gameplay2).isActive() end)
			if not (okA and v2) then return end
			local has = scorePopupEventLabel.Text ~= ""
			scorePopupEventLabel.Visible = has
			local hf = root:FindFirstChild("HandFlair", true)
			if hf then
				local b, n = hf:FindFirstChild("NameBanner"), hf:FindFirstChild("Name")
				if b then b.Visible = not has end
				if n then n.Visible = not has end
			end
		end)
	end)
	scorePopupEventLabel.BackgroundColor3 = Color3.fromRGB(44, 28, 16)
	local eventTabCorner = Instance.new("UICorner")
	eventTabCorner.CornerRadius = UDim.new(0.5, 0)
	eventTabCorner.Parent = scorePopupEventLabel
	scorePopup.ZIndex = 65
	for _, d in ipairs(scorePopup:GetDescendants()) do
		if d:IsA("GuiObject") then d.ZIndex = d.ZIndex + 40 end
	end

	local scorePopupScale = Instance.new("UIScale")
	scorePopupScale.Scale = 1
	scorePopupScale.Parent = scorePopup

	local scorePopupEventScale = Instance.new("UIScale")
	scorePopupEventScale.Scale = 1
	scorePopupEventScale.Parent = scorePopupEventLabel

	-- PHASE A (Spectacle pass): a big slammed-in banner built once here and reused every call (same pattern as scorePopup itself) -- see
	-- showScorePopup's `legendary` block below for when it gets driven. The old flat full-screen colour wash is gone: Client/FlashFX draws
	-- a soft glow, edge vignette and drifting motes instead (nothing over 15 percent opacity across the screen).
	local FlashFX = require(script.Parent.FlashFX)
	local activeFlash = nil -- the effect on screen (stopped when the sequence is cancelled)
	local legendaryBanner = Instance.new("TextLabel")
	legendaryBanner.Name = "LegendaryBanner"
	legendaryBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	legendaryBanner.Position = UDim2.fromScale(0.5, 0.3)
	legendaryBanner.Size = UDim2.new(0, 560, 0, 60)
	legendaryBanner.BackgroundTransparency = 1
	legendaryBanner.Font = Enum.Font.GothamBlack
	legendaryBanner.TextSize = 36
	legendaryBanner.TextColor3 = LEGENDARY_BANNER_COLOR
	-- BUGFIX (Ahmed's Studio screenshot: the banner stayed fully legible
	-- forever, even sitting in the Shop): TextTransparency only hides a
	-- TextLabel's FILL -- the stroke/outline is a separate property that
	-- was left at a permanent 0.1 (90% opaque) here and never touched
	-- anywhere else, so the bold "⚡ LEGENDARY HAND ⚡" outline rendered
	-- forever from the very first time this ever showed, independent of
	-- TextTransparency. Starts at 1 (hidden) like the fill now, and every
	-- place below that shows/hides the banner animates both together.
	legendaryBanner.TextStrokeTransparency = 1
	legendaryBanner.TextStrokeColor3 = Color3.fromRGB(80, 40, 20)
	legendaryBanner.TextTransparency = 1
	legendaryBanner.Text = "⚡ LEGENDARY HAND ⚡"
	legendaryBanner.ZIndex = 34
	legendaryBanner.Parent = root

	local legendaryBannerScale = Instance.new("UIScale")
	legendaryBannerScale.Scale = 1
	legendaryBannerScale.Parent = legendaryBanner

	-- POLISH 1: "NEW BEST!" / "TARGET CLEARED!" banner (hidden until the finale).
	local ScoreJuice = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScoreJuice"))
	local ScoreFeel = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScoreFeel")) -- tier size/color, combo, big-hand shake
	local juiceBest = 0
	local juiceBanner = Instance.new("TextLabel")
	juiceBanner.Name = "ScoreJuiceBanner"
	juiceBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	juiceBanner.Position = UDim2.fromScale(0.5, 0.4)
	juiceBanner.Size = UDim2.new(0, 520, 0, 56)
	juiceBanner.BackgroundTransparency = 1
	juiceBanner.Font = Enum.Font.GothamBlack
	juiceBanner.TextSize = 34
	juiceBanner.TextColor3 = Color3.fromRGB(255, 214, 90)
	juiceBanner.TextStrokeColor3 = Color3.fromRGB(70, 40, 15)
	juiceBanner.TextTransparency = 1
	juiceBanner.TextStrokeTransparency = 1
	juiceBanner.Text = ""
	juiceBanner.ZIndex = 34
	juiceBanner.Parent = root
	-- A dark outline around the letters. The banner pops over the played cards, and gold or green letters with a
	-- hairline edge were hard to read on their cream paper.
	local juiceEdge = Instance.new("UIStroke")
	juiceEdge.Name = "Edge"
	juiceEdge.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	juiceEdge.Color = Color3.fromRGB(46, 30, 18)
	juiceEdge.Thickness = 3
	juiceEdge.Transparency = 1
	juiceEdge.Parent = juiceBanner
	local juiceScale = Instance.new("UIScale")
	juiceScale.Parent = juiceBanner

	-- PHASE C ("mind-blowing plan" Signature Mechanic): the True
	-- Wildcard's own flash/banner, same construction as the Legendary
	-- Hand pair above, its own instances so the two can never fight over
	-- the same TextLabel/Frame if a hand is somehow both at once (rare,
	-- but not impossible -- a locked-in Four of a Kind COULD also clear
	-- the Legendary threshold). wildcardBanner.Text is set fresh per call
	-- in showScorePopup below -- unlike the Legendary banner, there's no
	-- fixed string to set once here.
	local wildcardBanner = Instance.new("TextLabel")
	wildcardBanner.Name = "WildcardBanner"
	wildcardBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	wildcardBanner.Position = UDim2.fromScale(0.5, 0.3)
	wildcardBanner.Size = UDim2.new(0, 560, 0, 70)
	wildcardBanner.BackgroundTransparency = 1
	wildcardBanner.Font = Enum.Font.GothamBlack
	wildcardBanner.TextSize = 30
	wildcardBanner.TextWrapped = true
	wildcardBanner.TextColor3 = WILDCARD_BANNER_COLOR
	-- Same TextTransparency/TextStrokeTransparency-together discipline as
	-- legendaryBanner above (see its own BUGFIX comment) -- both start
	-- hidden, both always animated as a pair, everywhere below.
	wildcardBanner.TextStrokeTransparency = 1
	wildcardBanner.TextStrokeColor3 = Color3.fromRGB(45, 25, 70)
	wildcardBanner.TextTransparency = 1
	wildcardBanner.Text = ""
	wildcardBanner.ZIndex = 34
	wildcardBanner.Parent = root

	local wildcardBannerScale = Instance.new("UIScale")
	wildcardBannerScale.Scale = 1
	wildcardBannerScale.Parent = wildcardBanner

	local scorePopupToken = 0

	-- Ghosts (and their FocusDim overlays) currently "owned" by whichever
	-- sequence is in flight. Always cleared at the START of a new
	-- showScorePopup call (defensive -- a previous sequence that got
	-- interrupted, e.g. the player rushed straight into another hand,
	-- may have left its ghosts behind) so ghosts can never pile up run
	-- over run.
	local liveGhosts = {}

	local function destroyGhosts(ghosts)
		for _, entry in ipairs(ghosts) do
			if entry.ghost and entry.ghost.Parent then
				entry.ghost:Destroy()
			end
		end
	end

	local function tickSoundByName(name)
		if name == "chips" then return chipTickSound end
		if name == "mult" then return multTickSound end
		return xmultTickSound
	end

	local function tickSoundFor(kind)
		if kind == "chips" or kind == "tips" then
			return chipTickSound
		elseif kind == "mult" then
			return multTickSound
		end
		return xmultTickSound
	end

	-- 1,234 below a million, 1.2M from a million (Engine/ScoreText.tally); negatives keep their sign
	local function ScoreTextTally(n)
		local ST = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScoreText"))
		if n < 0 then return "-" .. ST.tally(-n) end
		return ST.tally(n)
	end

	Snap.bind({ chipsLabel = chipsLabel, multLabel = multLabel, chipsScale = chipsScale, multScale = multScale,
		fmt = function(n) return ScoreTextTally(math.floor(n + 0.5)) end })

	local function formatEntryText(entry)
		if entry.kind == "xmult" then
			local PE = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PatronEvents"))
			return string.format("%s  x%s Mult", entry.label, PE.fmt(entry.amount))
		elseif entry.kind == "tips" then
			local sign = entry.amount >= 0 and "+" or ""
			return string.format("%s  %s%s Tips", entry.label, sign, ScoreTextTally(math.floor(entry.amount + 0.5)))
		end
		local verb = entry.kind == "chips" and "Chips" or "Mult"
		local sign = entry.amount >= 0 and "+" or ""
		-- Every current Chips/Mult source in the engine happens to be a
		-- whole number, but nothing guarantees that stays true forever --
		-- floor before %d so a future fractional flat-mult source (a
		-- Garnish/Patron/Special) can't hard-error Lua 5.3's %d mid-reveal.
		return string.format("%s  %s%s %s", entry.label, sign, ScoreTextTally(math.floor(entry.amount + 0.5)), verb)
	end

	-- Rough "how big a deal is this" score, used to scale shake/particle
	-- intensity -- an xmult entry counts for a lot more than a flat chips/
	-- mult bump of the same raw number, matching how much more a
	-- multiplier actually swings the final score.
	local function entryMagnitude(entry)
		if entry.kind == "xmult" then
			return (entry.amount - 1) * 6
		elseif entry.kind == "tips" then
			return math.min(4, math.abs(entry.amount) / 3)
		end
		return math.min(6, math.abs(entry.amount) / 4)
	end

	-- Generic "center point, as a UDim2 offset" helper -- used for particle
	-- burst origins, flying-number start/end points, and label positions
	-- alike, for any GuiObject (the popup itself, a card ghost, a Patron
	-- slot Frame, a HUD box).
	local function centerOf(instance)
		return UDim2.fromOffset(
			instance.AbsolutePosition.X + instance.AbsoluteSize.X / 2,
			instance.AbsolutePosition.Y + instance.AbsoluteSize.Y / 2
		)
	end

	local function findGhostForCard(cardGhosts, card)
		if not cardGhosts or not card then
			return nil
		end
		for _, entry in ipairs(cardGhosts) do
			if entry.card == card then
				return entry
			end
		end
		return nil
	end

	-- ===== Played-card row layout =====

	-- Lifts every PLAYED ghost (already left-to-right sorted, see
	-- init.client.lua's buildScoreSourceInfo) into a centered row well
	-- above the hand/HUD, the instant Play Hand is clicked -- Ahmed's
	-- spec's "the active card nudges upward out of the played row", made
	-- literal instead of the old HUD-only popup's implicit version of it.
	--
	-- BUGFIX (Ahmed's Studio screenshot): this used to place the row at a
	-- fixed FRACTION of root.AbsoluteSize.Y (0.3), independent of where
	-- `scorePopup` itself actually sits (which is positioned with a fixed
	-- PIXEL offset from the bottom, not a fraction). On a shorter/embedded
	-- Studio viewport those two independent guesses collided -- the row
	-- rendered low enough to sit ON TOP of the hand-name/Chips-Mult boxes,
	-- hiding them behind the played cards. Anchoring the row's bottom
	-- edge to `scorePopup`'s OWN measured top edge (not a guess) makes
	-- them mutually exclusive by construction, at any screen size.
	local ROW_CARD_HEIGHT = 100 -- matches rebuildHand's card slot height
	local ROW_MARGIN_ABOVE_POPUP = 24
	local function layoutPlayedRow(playedGhosts)
		local rootSize = root.AbsoluteSize
		-- the played hand lands as a small tilted, slightly overlapping group with a soft shadow (Engine/PlayMotion.stackSpec);
		-- calm mode keeps the flat row
		local stacked = false -- a played hand is a clean row: no overlap, no tilt (the stacked fan read as jumbled)
		local gap = 16
		local PMotion = stacked and require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayMotion")) or nil
		local totalWidth = 0
		for _, entry in ipairs(playedGhosts) do
			totalWidth = totalWidth + entry.ghost.AbsoluteSize.X
		end
		totalWidth = totalWidth + gap * (#playedGhosts - 1)
		-- the played hand gets its own lane between the Patron row and the hand (Engine/PlayedLane), cards at 50 to 75 percent
		local handFrame = root:FindFirstChild("HandFrame", true)
		local okE, nookBottom = pcall(function() return require(script.Parent.PatronRow).bottomEdge() end)
		local g1 = playedGhosts[1] and playedGhosts[1].ghost
		if g1 and handFrame and not g1:GetAttribute("LaneW") then
			g1:SetAttribute("LaneW", g1.AbsoluteSize.X)
			g1:SetAttribute("LaneH", g1.AbsoluteSize.Y)
		end
		local baseW = g1 and g1:GetAttribute("LaneW") or 120
		local baseH = g1 and g1:GetAttribute("LaneH") or 170
		local laneTop = okE and nookBottom and (nookBottom - root.AbsolutePosition.Y) or nil
		local laneHandTop = handFrame and (handFrame.AbsolutePosition.Y - root.AbsolutePosition.Y) or (rootSize.Y - 356)
		local laneReadoutH = POPUP_H
		local okB, band = pcall(function() return require(script.Parent.Gameplay2).playedBand() end)
		if okB and band then -- v2 table: the cards stand under the centre score block and no legacy readout hangs above them
			laneTop, laneHandTop, laneReadoutH = band.top, band.bottom, 0 -- the band may reach into the hand rect (fewer cards stand there while a hand scores)
		end
		local lane = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayedLane")).rect({
			nookBottom = laneTop, handTop = laneHandTop,
			cardW = baseW, cardH = baseH, popupH = laneReadoutH,
			gap = okB and band and 0 or nil, minScale = okB and band and 0.3 or nil, -- v2: the band is already exact
			maxScale = okB and band and require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayedLane")).goalScale(baseW, require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Gameplay2Layout")).PLAYED_GOAL_W) or nil, -- v2: cards reach 90 px wide when the band is tall enough
		})
		local rowY = lane.rowY
		totalWidth = (lane.cardW + gap) * #playedGhosts - gap
		scorePopup.Position = UDim2.new(0.5, 0, 0, lane.readoutY)
		if lane.side and #playedGhosts > 0 then
			-- no room above the cards: the readout stands on the felt beside them (right first, else left), never over a card
			local wide = scorePopup.AbsoluteSize.X
			for _, d in ipairs(scorePopup:GetDescendants()) do -- the label bars are wider than the popup frame itself
				if d:IsA("GuiObject") and d.Visible then wide = math.max(wide, d.AbsoluteSize.X) end
			end
			local half = wide / 2 + 50 -- the label bars stick out about 50 px each side of the pill and are not always measured yet
			local cardsLeft = (rootSize.X - totalWidth) / 2
			local cx = cardsLeft + totalWidth + 16 + half
			if cx + half > rootSize.X - 8 then cx = cardsLeft - 16 - half end
			scorePopup.Position = UDim2.fromOffset(cx, lane.sideY)
		end
		pcall(function() -- v2 table: the trigger line stands ON the hand name banner row (12 px under the Score plate), never over the cards
			local sr = okB and band and require(script.Parent.Gameplay2).scoringRects() or nil
			if not (sr and sr.name) then return end
			local nm = sr.name
			scorePopup.Size = UDim2.new(0, math.min(360, nm.w), 0, POPUP_H)
			do -- the bar is as wide as its text plus 40 px, centred in the popup
				local EngineF = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
				local function fit()
					local w = require(EngineF:WaitForChild("Gameplay2Flair")).triggerBarWidth(scorePopupEventLabel.TextBounds.X, scorePopup.Size.X.Offset)
					scorePopupEventLabel.AnchorPoint = Vector2.new(0.5, 0)
					scorePopupEventLabel.Position = UDim2.new(0.5, 0, 0, 0)
					scorePopupEventLabel.Size = UDim2.new(0, w, 0, 24)
				end
				fit()
				if not scorePopupEventLabel:GetAttribute("BarFit") then
					scorePopupEventLabel:SetAttribute("BarFit", true)
					scorePopupEventLabel:GetPropertyChangedSignal("TextBounds"):Connect(fit)
				end
			end
			scorePopup.Position = UDim2.fromOffset(nm.x + nm.w / 2, nm.y + math.max(0, (nm.h - 24) / 2))
			scorePopupEventLabel.BackgroundTransparency = scorePopupEventLabel.Text == "" and 1 or 0.05
			scorePopupEventLabel.Visible = scorePopupEventLabel.Text ~= ""
			handPill.Visible = false; readoutPill.Visible = false -- the old Chips x Mult box and name strip never show on the v2 table
			local edge = scorePopupEventLabel:FindFirstChild("EventEdge")
			if not edge then
				edge = Instance.new("UIStroke"); edge.Name = "EventEdge"; edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				edge.Color = Color3.fromRGB(214, 170, 80); edge.Thickness = 2; edge.Parent = scorePopupEventLabel
			end
			edge.Enabled = scorePopupEventLabel.Text ~= ""
			if game:GetService("RunService"):IsStudio() then
				task.delay(0.5, function() -- live rects of what could still draw a bar in the scoring row
					for _, o in ipairs({ scorePopupEventLabel, handPill, readoutPill }) do
						warn(string.format("[ScoringLive] %s visible=%s abs=%d,%d %dx%d", o.Name ~= "" and o.Name or "EventLabel", tostring(o.Visible), o.AbsolutePosition.X, o.AbsolutePosition.Y, o.AbsoluteSize.X, o.AbsoluteSize.Y))
					end
				end)
			end
			print(string.format("[ScoringRects] event %d,%d plate-bottom %d banner %d,%d %dx%d cards %d to %d", scorePopup.Position.X.Offset, scorePopup.Position.Y.Offset, sr.plate.y + sr.plate.h, nm.x, nm.y, nm.w, nm.h, sr.band.top, sr.band.bottom))
		end)
		if #playedGhosts == 0 then
			return
		end
		local x = (rootSize.X - totalWidth) / 2
		-- Where this row is, for the finale: the banner and the combo shout share it with the readout (placed at the finale
		-- by Engine/ScoreFeel.finaleRow).
		scorePopup:SetAttribute("RowLeft", x)
		scorePopup:SetAttribute("RowRight", x + totalWidth)
		scorePopup:SetAttribute("RowMid", rowY + lane.cardH / 2)
		scorePopup:SetAttribute("RowHandLeft", handFrame and (handFrame.AbsolutePosition.X - root.AbsolutePosition.X) or 0)
		for i, entry in ipairs(playedGhosts) do
			local dy, rot = 0, nil
			if PMotion then
				local _, sy, sr = PMotion.stackSpec(i, #playedGhosts)
				dy, rot = sy, sr
				if okB and band then dy = math.min(dy, 0) end -- v2 table: the stack never sinks a card under the band, so none reaches the Hands pill
				if not entry.ghost:FindFirstChild("StackShadow") then
					local sh = Instance.new("Frame")
					sh.Name = "StackShadow"
					sh.AnchorPoint = Vector2.new(0.5, 0)
					sh.Position = UDim2.new(0.5, 0, 1, -2)
					sh.Size = UDim2.new(0.86, 0, 0, 14)
					sh.BackgroundColor3 = Color3.new(0, 0, 0)
					sh.BackgroundTransparency = 0.7
					sh.BorderSizePixel = 0
					sh.Active = false
					sh.ZIndex = 29 -- under the ghost (30), in Global layering
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0.5, 0)
					c.Parent = sh
					sh.Parent = entry.ghost
				end
			end
			-- Engine/HandFlow: 0.25 s slide, 0.04 s stagger; calm mode snaps into the row with no tween
			local slide = HandFlow.playSlide(i, #playedGhosts, ClientSettings.get("reduceShake") == true)
			entry.baseX, entry.baseY = x, rowY + dy
			local g, tx, ty, tw, th = entry.ghost, x, rowY + dy, lane.cardW, lane.cardH
			if slide.dur <= 0 then
				g.Size, g.Position = UDim2.fromOffset(tw, th), UDim2.fromOffset(tx, ty)
				if rot then g.Rotation = rot end
			else
				task.delay(pace(slide.delay), function()
					if not g.Parent then return end
					tweenTo(g, { Size = UDim2.fromOffset(tw, th) }, pace(slide.dur))
					tweenTo(g, { Position = UDim2.fromOffset(tx, ty) }, pace(slide.dur), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					if rot then tweenTo(g, { Rotation = rot }, pace(slide.dur)) end
				end)
			end
			x = x + lane.cardW + gap
		end
	end

	-- "Camera Focus" substitute -- see file header. Dims every OTHER played
	-- ghost via a per-ghost overlay Frame (lazily created, cached on the
	-- ghost entry) rather than touching the ghost's own colors, so it can
	-- never interfere with the card's own text/badge/highlight tween.
	local function ensureDimOverlay(entry)
		if entry.dimOverlay then
			return entry.dimOverlay
		end
		local overlay = Instance.new("Frame")
		overlay.Name = "FocusDim"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.new(0, 0, 0)
		overlay.BackgroundTransparency = 1
		overlay.BorderSizePixel = 0
		overlay.ZIndex = entry.ghost.ZIndex + 1
		overlay.Parent = entry.ghost
		entry.dimOverlay = overlay
		return overlay
	end

	local function setPlayedRowFocus(playedGhosts, activeEntry)
		for _, entry in ipairs(playedGhosts) do
			if entry.ghost.Parent then
				local overlay = ensureDimOverlay(entry)
				if Snap.calm() then -- Calm mode: set at once, no tween
					overlay.BackgroundTransparency = entry == activeEntry and 1 or 0.55
				else
					tweenTo(overlay, { BackgroundTransparency = entry == activeEntry and 1 or 0.55 }, 0.12)
				end
				-- the scoring card rises 14 px while it ticks (Engine/HandFlow.tickLift), none in calm mode
				if entry.baseX and entry.baseY then
					local lift = HandFlow.tickLift(entry == activeEntry, ClientSettings.get("reduceShake") == true)
					if lift ~= (entry.liftedBy or 0) then
						entry.liftedBy = lift
						tweenTo(entry.ghost, { Position = UDim2.fromOffset(entry.baseX, entry.baseY - lift) }, 0.08)
					end
				end
			end
		end
	end

	local function clearPlayedRowFocus(playedGhosts)
		for _, entry in ipairs(playedGhosts) do
			if entry.dimOverlay then
				if Snap.calm() then entry.dimOverlay.BackgroundTransparency = 1 else tweenTo(entry.dimOverlay, { BackgroundTransparency = 1 }, 0.2) end
			end
			if entry.baseX and (entry.liftedBy or 0) ~= 0 and entry.ghost.Parent then
				entry.liftedBy = 0
				tweenTo(entry.ghost, { Position = UDim2.fromOffset(entry.baseX, entry.baseY) }, 0.1)
			end
		end
	end

	-- ===== Per-source highlight beats =====

	-- AI ART (card-face template rollout): this used to flash ghost's own
	-- BackgroundColor3 white then back -- which is now completely hidden
	-- once the card-art image sits on top of it (see init.client.lua's
	-- rebuildHand). Same fix as ensureDimOverlay above and for the exact
	-- same reason: a lazily-created per-ghost overlay Frame, so the flash
	-- can never interfere with -- or be hidden behind -- the ghost's own
	-- art/text/badge. ZIndex one above ensureDimOverlay's overlay so a
	-- highlight beat still reads clearly even on a ghost that's
	-- simultaneously NOT focus-dimmed (the common case -- see the call
	-- sites below, which fire setPlayedRowFocus and highlightGhost
	-- together).
	local function ensureHighlightOverlay(entry)
		if entry.highlightOverlay then
			return entry.highlightOverlay
		end
		local overlay = Instance.new("Frame")
		overlay.Name = "ScoreHighlight"
		overlay.Size = UDim2.fromScale(1, 1)
		overlay.BackgroundColor3 = Color3.new(1, 1, 1)
		overlay.BackgroundTransparency = 1
		overlay.BorderSizePixel = 0
		overlay.ZIndex = entry.ghost.ZIndex + 2
		overlay.Parent = entry.ghost
		entry.highlightOverlay = overlay
		return overlay
	end

	local function highlightGhost(entry)
		local ghost = entry.ghost
		local overlay = ensureHighlightOverlay(entry)
		ghost.Visible = true
		if Snap.calm() then -- Calm mode: a static light flash that clears at once, no tween
			overlay.BackgroundTransparency = 0.6
			task.delay(0.12, function() if overlay.Parent then overlay.BackgroundTransparency = 1 end end)
			return
		end
		-- the pop (1.2 and a 4 degree wiggle, 0.18 s) starts on the same frame as the card's note (Engine/ScoreSnap)
		pcall(Snap.pop, entry)
		tweenTo(overlay, { BackgroundTransparency = 0.45 }, 0.08)
		task.delay(0.1, function()
			if ghost.Parent then tweenTo(overlay, { BackgroundTransparency = 1 }, 0.2) end
		end)
		task.delay(0.45, function() if overlay.Parent then overlay.BackgroundTransparency = 1 end end) -- never left white
	end

	local function ensureSlotScale(frame)
		local scale = frame:FindFirstChildOfClass("UIScale")
		if not scale then
			scale = Instance.new("UIScale")
			scale.Parent = frame
		end
		return scale
	end

	-- Rest color + overlap depth per Patron slot Frame, weak-keyed so it
	-- never leaks (same pattern as VisualHelpers.lua's shakeRestPositions).
	-- Needed because `frame` is the PERMANENT Sidebar seat, not a disposable
	-- ghost -- a single Patron can rack up more than one breakdown entry in
	-- one hand (a flat bonus + a Special, say), and nothing debounces
	-- rapid repeated Play Hand clicks, so two pulses on the SAME slot can
	-- easily overlap. Reading frame.BackgroundColor3 fresh each call (the
	-- first version of this function did) would capture an already-
	-- lerped-toward-FINALE_COLOR value as the "base" on the second overlap,
	-- so both resets would converge on the wrong color. Caching the TRUE
	-- rest color once, and only tweening back to it once every overlapping
	-- pulse on that slot has finished (pulseDepth reaches 0), fixes both
	-- problems at once. Found via independent review before shipping.
	local patronSlotRestColors = setmetatable({}, { __mode = "k" })
	local patronSlotPulseDepth = setmetatable({}, { __mode = "k" })

	-- "Joker Activation" equivalent -- scale + color flash on the Patron's
	-- actual, permanent Sidebar seat (never cloned/destroyed, so this is
	-- safe to animate directly and just settles back to normal after).
	local function pulsePatronSlot(frame)
		local scale = ensureSlotScale(frame)
		if not patronSlotRestColors[frame] then
			patronSlotRestColors[frame] = frame.BackgroundColor3
		end
		local restColor = patronSlotRestColors[frame]
		patronSlotPulseDepth[frame] = (patronSlotPulseDepth[frame] or 0) + 1

		tweenTo(scale, { Scale = 1.35 }, 0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tweenTo(frame, { BackgroundColor3 = restColor:Lerp(FINALE_COLOR, 0.6) }, 0.1)
		task.delay(0.16, function()
			patronSlotPulseDepth[frame] = math.max(0, (patronSlotPulseDepth[frame] or 1) - 1)
			if frame.Parent and patronSlotPulseDepth[frame] == 0 then
				tweenTo(scale, { Scale = 1 }, 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				tweenTo(frame, { BackgroundColor3 = restColor }, 0.3)
			end
		end)
	end

	-- Brittle Garnish shattering -- destroyed early (not part of the calmer
	-- end-of-sequence drop-off) since that card is actually leaving the
	-- deck for good, not just going to the discard pile.
	local function shatterGhost(entry)
		local ghost = entry.ghost
		-- No dedicated glass-break sound exists yet -- borrows chipTickSound
		-- (see Sound.lua) pitched way up, which reads close enough as a
		-- "crack" for now. Worth a real dedicated shatter SFX if this ever
		-- gets its own pass.
		playPitched(chipTickSound, 1.9, 0.5)
		particleBurst(centerOf(ghost), SHATTER_COLOR, 14, { spread = 90, duration = 0.4 })
		screenShake(root, 2, 0.12)
		tweenTo(ghost, { Rotation = 12 }, 0.08)
		tweenTo(entry.scale, { Scale = 0 }, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.3, function()
			if ghost.Parent then
				ghost:Destroy()
			end
		end)
	end

	-- ===== Flying numbers =====

	-- Flies a small copy of the entry's text from `fromPos` to the center
	-- of `targetBox` (the blue Chips box or red Mult box), then bumps that
	-- box's own UIScale on arrival -- the "merging into it with a quick
	-- elastic bounce" Ahmed's spec calls for. Purely decorative: the box's
	-- actual running-total TEXT is updated immediately by the caller,
	-- same timing as the old HUD-only popup, so this can never desync
	-- from (or block on) the authoritative number.
	local function flyNumberToBox(fromPos, entry, color, targetBox)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(200, 22) -- wide enough for "3 of Hearts  +3 Chips"
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = fromPos
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16
		label.TextColor3 = color
		label.TextStrokeTransparency = 0.2 -- dark outline keeps 4.5:1 against the felt and cards
		label.Text = formatEntryText(entry)
		label.ZIndex = 60 -- above the played cards
		label.Parent = root

		tweenTo(label, { Position = centerOf(targetBox), TextTransparency = 0.6 }, pace(FLY_DURATION), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(pace(FLY_DURATION), function()
			label:Destroy()
			if targetBox.Parent then
				local boxScale = targetBox:FindFirstChildOfClass("UIScale")
				if boxScale then
					local pop = HandFlow.totalPop(ClientSettings.get("reduceShake") == true)
					if not pop then return end
					tweenTo(boxScale, { Scale = pop.peak }, pop.up)
					task.delay(0.06, function()
						if boxScale.Parent then
							tweenTo(boxScale, { Scale = 1 }, 0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
						end
					end)
				end
			end
		end)
	end

	-- Tips procs have no dedicated HUD box to fly into -- just a small
	-- "+N Tips" flash that floats up and fades near its source.
	local function floatTipsText(fromPos, entry)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(110, 22)
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = fromPos
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16 -- phone floor: no pop-up text under 16 px
		label.TextColor3 = KIND_COLORS.tips
		label.TextStrokeTransparency = 0.2
		label.Text = formatEntryText(entry)
		label.ZIndex = 60 -- above the played cards
		label.Parent = root

		local targetPos = UDim2.new(fromPos.X.Scale, fromPos.X.Offset, fromPos.Y.Scale, fromPos.Y.Offset - 46)
		-- BUGFIX (Phase 9, caught by independent review before shipping):
		-- this was hardcoded (not wrapped in pace()) while every sibling
		-- timed element (flyNumberToBox etc.) was -- with Fast Forward
		-- owned, a Tips proc's float would visibly lag/overlap into the
		-- next beat instead of speeding up with everything else.
		local floatDuration = pace(0.6)
		tweenTo(label, { Position = targetPos, TextTransparency = 1 }, floatDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(floatDuration, function()
			label:Destroy()
		end)
	end

	-- Played ghosts drop toward the deck widget (bottom-right -- the same
	-- landmark new cards deal IN from, see rebuildHand's LAYOUT FEATURE 8)
	-- at the end of the sequence, matching "played cards drop off the
	-- bottom of the screen into the discard pile." Cards that already
	-- shattered (see shatterGhost) are skipped -- their ghost.Parent is
	-- already nil by the time this runs.
	--
	-- BUGFIX (Ahmed's Studio screenshot + report): this used to only tween
	-- each ghost down to Scale 0.5 and stop -- the ghost then just sat
	-- there, small but fully visible, parked at the deck for however long
	-- was left of FINALE_LINGER before the *next* showScorePopup call (or
	-- the end-of-sequence destroyGhosts below) finally cleaned it up. Ahmed
	-- described this as the cards "look like that for a bit instead of
	-- just disappearing after getting back to the deck" -- so now each
	-- ghost shrinks all the way to nothing and gets destroyed the instant
	-- its OWN drop tween finishes, instead of waiting on the shared
	-- end-of-sequence cleanup.
	local function dropOffPlayedGhosts(playedGhosts)
		local targetPos
		if deckWidgetButton and deckWidgetButton.Parent then
			targetPos = centerOf(deckWidgetButton)
		end
		for i, entry in ipairs(playedGhosts) do
			local startDelay = pace((i - 1) * 0.04)
			local dropoffDuration = Snap.calm() and 0 or pace(DROPOFF_DURATION)
			task.delay(startDelay, function()
				local ghost = entry.ghost
				if ghost.Parent then
					local dest = targetPos or UDim2.fromOffset(ghost.Position.X.Offset, root.AbsoluteSize.Y + 120)
					if Snap.calm() then -- Calm mode: the card is just gone, no flight
						ghost.Visible = false
						return
					end
					-- a quick whoosh to the discard: it speeds up as it goes and tilts a little (Engine/ScoreSnap.TABLE.discard)
					tweenTo(ghost, { Position = dest, Rotation = ghost.Rotation + ((i % 2 == 0) and 9 or -9) }, dropoffDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
					tweenTo(entry.scale, { Scale = 0 }, dropoffDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				end
			end)
			task.delay(startDelay + dropoffDuration, function()
				local ghost = entry.ghost
				if ghost.Parent then
					ghost:Destroy()
				end
				for liveIndex, liveEntry in ipairs(liveGhosts) do
					if liveEntry == entry then
						table.remove(liveGhosts, liveIndex)
						break
					end
				end
			end)
		end
	end

	-- preview: { name, chips, mult, score, breakdown, brokenCards } from
	-- computeHandPreview(). chips/mult/score are computed at the moment
	-- Play Hand is clicked, using the exact same scoring call
	-- RunState.playHand makes server-side, so this can never show a number
	-- that doesn't match what you actually get paid.
	-- sourceInfo: { cardGhosts, patronSlotFrames } from
	-- init.client.lua's buildScoreSourceInfo -- may be nil/omitted, in
	-- which case every per-source visual below just no-ops back to the
	-- plain center-HUD reveal.
	-- Set below to cancelScorePopup: how a reveal ends when its choreography errors (see `guarded` in showScorePopup).
	local finishBrokenReveal
	local function showScorePopup(preview, sourceInfo)
		scorePopupToken = scorePopupToken + 1
		local myToken = scorePopupToken
		-- An error anywhere in the choreography must not strand the hand. The True Wildcard's banner once stopped the
		-- whole reveal: the board never counted up, and a hand that ended the round waited out Client/RevealHold's
		-- 12 seconds. Now the error is written to Output and the reveal ends the way a cancelled one does: the score
		-- lands, a kept-back screen opens, the ghosts go. A newer reveal is never touched (the token check).
		local function guarded(body)
			local okBody, bodyErr = pcall(body)
			if not okBody then
				warn("[ScorePopup] the reveal stopped on an error and was ended early: " .. tostring(bodyErr))
				if scorePopupToken == myToken and finishBrokenReveal then finishBrokenReveal() end
			end
		end
		local patronBeatNo = 0 -- Patron beats played this hand (Studio beatslow:freeze stops after the second)
		if game:GetService("RunService"):IsStudio() then
			local nBeats = 0
			for _, e in ipairs(preview.breakdown or {}) do
				if e.source and e.source.type == "patron" then nBeats = nBeats + 1 end
			end
			print("[PatronBeat] events=" .. nBeats)
		end

		-- PHASE A (Spectacle pass): decided once per hand, same timing as
		-- currentPaceDivisor just below -- see this file's "LEGENDARY
		-- BANNER_COLOR" comment above for why this file trusts the caller's
		-- flag instead of re-deriving it.
		local legendary = preview.isLegendary == true

		-- PHASE C ("mind-blowing plan" Signature Mechanic): only set by
		-- Client/init.client.lua's computeHandPreview when THIS exact play
		-- is the one, once-per-run hand that resolves the True Wildcard --
		-- see that function's own comment. { rank, suit, label } or nil.
		local wildcardResolution = preview.wildcardResolution

		-- Settings > Display > Animation Speed, decided once per hand (see
		-- pace()). "fast" is a free mild speed-up; owning the Fast Forward
		-- pass upgrades it to the full one (PlayerProfile.animationPaceDivisor).
		-- ONE factor (Engine/GameSpeed): 1 at normal speed, 1.5 on Fast Forward. pace() applies it once; nothing below divides again.
		currentPaceDivisor = PlayerProfileEngine.scoringPaceDivisor(ClientSettings.get("animSpeed"), false, false)

		do -- pacing: the same hand again and again plays its Patron beats quicker, and a tap or click plays the rest at once
			local Pacing = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScorePacing"))
			beatRepeats = Pacing.nextRepeats(lastHandName, beatRepeats, preview.name)
			lastHandName = preview.name
			beatSkip = false
			if beatSkipConn then beatSkipConn:Disconnect() end
			beatSkipConn = game:GetService("UserInputService").InputBegan:Connect(function(input)
				local t = input.UserInputType
				if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard then beatSkip = true end -- a click, tap or key plays the rest 2x faster
			end)
		end

		-- Defensive cleanup: a previous sequence that got interrupted
		-- (e.g. the player queued up another hand before this one's
		-- reveal finished) may have left ghosts behind -- always start
		-- this call with a clean slate.
		destroyGhosts(liveGhosts)
		liveGhosts = {}

		sourceInfo = sourceInfo or {}
		local cardGhosts = sourceInfo.cardGhosts or {}
		local patronSlotFrames = sourceInfo.patronSlotFrames or {}
		for _, entry in ipairs(cardGhosts) do
			table.insert(liveGhosts, entry)
			-- HARD SAFETY NET (Ahmed's Studio screenshot showed a leaked
			-- ghost surviving into the Shop screen even after the
			-- cancelScorePopup()-on-phase-change fix): no matter what
			-- happens to `myToken`/liveGhosts bookkeeping above, or
			-- whether render() ever actually gets a chance to call
			-- cancelScorePopup for this specific state push, this ghost
			-- can never survive longer than GHOST_HARD_TIMEOUT -- well
			-- past any real sequence's worst-case natural duration (10
			-- animated entries at the slowest realistic pace + the
			-- finale's own linger is nowhere close to this). This only
			-- ever fires if something upstream already went wrong, as a
			-- true last-resort backstop against a PERMANENT leak.
			task.delay(GHOST_HARD_TIMEOUT, function()
				if entry.ghost and entry.ghost.Parent then
					entry.ghost:Destroy()
				end
			end)
		end

		local playedGhosts = {}
		for _, entry in ipairs(cardGhosts) do
			if entry.isPlayed then
				table.insert(playedGhosts, entry)
			end
		end

		-- FLAIR (visual only, Engine/Flair.lua): the Score Numbers color and a few Play Trail particles
		pcall(function()
			local FlairFX = require(script.Parent.FlairFX)
			applySetInk()
			FINALE_COLOR = FlairFX.scoreColor() or setInkAccent or FINALE_DEFAULT
			FlairFX.playTrail(particleBurst, centerOf(scorePopup))
			-- Score Numbers glow on every digit tick (chips and mult), not only the finale
			local glow, flairColor = FlairFX.scoreGlow(), FlairFX.scoreColor()
			for _, digits in ipairs({ chipsLabel, multLabel }) do
				local stroke = digits:FindFirstChild("FlairGlow")
				if glow > 0 and flairColor then
					if not stroke then
						stroke = Instance.new("UIStroke")
						stroke.Name = "FlairGlow"
						stroke.Parent = digits
					end
					stroke.Color = flairColor
					stroke.Thickness = glow
					stroke.Enabled = true
				elseif stroke then
					stroke.Enabled = false
				end
			end
		end)
		scorePopupHandName.Text = preview.name
		applySetInk()
		pcall(function() require(script.Parent.Gameplay2).flair(preview) end) -- v2 table: the name flair above the centre score
		pcall(function() require(script.Parent.AnimPassFX).nameSlam(scorePopupHandName, false) end) -- slam, squash, settle (none in Calm mode)
		scorePopupEventLabel.Text = ""
		do -- the readout opens on the hand's own Chips x Mult, together with its name (Engine/PlayReport.baseOf)
			local openChips, openMult = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayReport")).baseOf(preview.breakdown or {})
			chipsLabel.Text = ScoreTextTally(math.floor(openChips + 0.5))
			multLabel.Text = ScoreTextTally(math.floor(openMult + 0.5))
		end
		scorePopup.Visible = true
		do -- v2 table: the centre block is the one scoring display, so the old Chips x Mult box and hand name strip stay hidden
			local okV, v2 = pcall(function() return require(script.Parent.Gameplay2).isActive() end)
			handPill.Visible = not (okV and v2)
			readoutPill.Visible = not (okV and v2)
		end
		scorePopupScale.Scale = 0.6
		tweenTo(scorePopupScale, { Scale = 1.15 }, 0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

		task.delay(0.18, function()
			if scorePopupToken == myToken then
				tweenTo(scorePopupScale, { Scale = 1 }, 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			end
		end)

		-- Lift the played row up out of the hand right away, so the cards
		-- are already in place by the time the reveal loop starts picking
		-- them out one at a time.
		layoutPlayedRow(playedGhosts)
		local playedAt = os.clock()
		if game:GetService("RunService"):IsStudio() then -- live check: the played cards stand on the felt at 0.5 s and 1.0 s
			for _, at in ipairs({ 0.5, 1.0 }) do
				task.delay(at, function()
					if scorePopupToken ~= myToken then return end
					local parts = {}
					for i, entry in ipairs(playedGhosts) do
						local g = entry.ghost
						if g and g.Parent then
							table.insert(parts, ("%d:%d,%d,%dx%d vis=%s"):format(i, g.AbsolutePosition.X, g.AbsolutePosition.Y, g.AbsoluteSize.X, g.AbsoluteSize.Y, tostring(g.Visible)))
						else
							table.insert(parts, ("%d:gone"):format(i))
						end
					end
					print(("[PlayedCards] t=%.1f %s"):format(at, table.concat(parts, " | ")))
				end)
			end
		end

		task.spawn(guarded, function()
			-- PHASE A (Spectacle pass): freeze-frame beat, fires BEFORE the
			-- normal per-entry reveal starts -- a big slammed-in banner, a
			-- hard screen flash, a heavier shake, a low "boom" stinger (the
			-- existing payout thud, pitched down further -- no new asset
			-- needed), and a scatter of extra particle bursts across the
			-- whole screen. Everything from here through the end of this
			-- hand's reveal also gets boosted shake/particle magnitude --
			-- see entryMagnitude's call sites below.
			-- PHASE C ("mind-blowing plan" Signature Mechanic): the True
			-- Wildcard's own freeze-frame, fires BEFORE the Legendary beat
			-- (and before the normal per-entry reveal) if both happen to
			-- land on the same hand -- a once-per-run moment earns going
			-- first. Same shape as the Legendary block just below, its own
			-- instances/color/hold.
			if wildcardResolution then
				-- one message in the centre at a time: wait (briefly) for the Announcer's turn, free the slot when the banner is gone
				local wildcardTicket
				do
					local okA, Announcer = pcall(function() return require(script.Parent.Announcer) end)
					if okA then
						wildcardTicket = Announcer.request("wildcard", 3, 2.6)
						wildcardTicket.wait(1.5)
					end
				end
				if scorePopupToken ~= myToken then
					if wildcardTicket then wildcardTicket.release() end
					return
				end
				wildcardBanner.TextTransparency = 1
				wildcardBanner.TextStrokeTransparency = 1
				wildcardBannerScale.Scale = 0.4
				-- (.label comes from the hub's preview or from Engine/PlayReport.apply; a table without one is still named)
				local wildName = wildcardResolution.label
					or require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayReport")).wildcardLabel(wildcardResolution)
					or "a new card"
				wildcardBanner.Text = "🎴 TRUE WILDCARD LOCKS IN:\n" .. tostring(wildName) .. "!"

				-- HARD SAFETY NET, same pattern as the Legendary banner's
				-- own timeout just below -- this can never stay on screen
				-- longer than this, full stop.
				task.delay(2.5, function()
					wildcardBanner.TextTransparency = 1
					wildcardBanner.TextStrokeTransparency = 1
				end)
				playPitched(payoutThudSound, 0.5, 0.85)
				CueBridge.play("legendary_moment") -- the win sting +5, a low thud and a two note chime (+12 and +19)
				CueBridge.duck()
				screenShake(root, 8, pace(0.3))
				particleBurst(centerOf(scorePopup), WILDCARD_FLASH_COLOR, 12, { spread = 100, duration = 0.55 })

				if activeFlash then activeFlash.stop() end
				activeFlash = FlashFX.play(root, "wildcard", centerOf(scorePopup), { zIndex = 33, banner = wildcardBanner })

				tweenTo(wildcardBanner, { TextTransparency = 0, TextStrokeTransparency = 0.1 }, pace(0.12))
				tweenTo(wildcardBannerScale, { Scale = 1.15 }, pace(0.22), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				task.delay(pace(0.22), function()
					if scorePopupToken == myToken then
						tweenTo(wildcardBannerScale, { Scale = 1 }, pace(0.14), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					end
				end)

				task.wait(pace(WILDCARD_FREEZE_HOLD))
				if wildcardTicket then wildcardTicket.release() end
				if scorePopupToken ~= myToken then
					return
				end
				tweenTo(wildcardBanner, { TextTransparency = 1, TextStrokeTransparency = 1 }, pace(0.4))
			end

			if legendary then
				legendaryBanner.TextTransparency = 1
				legendaryBanner.TextStrokeTransparency = 1
				legendaryBannerScale.Scale = ClientSettings.get("reduceShake") == true and 1 or 0.4 -- Calm mode: the banner just fades in, no pop

				-- HARD SAFETY NET, same pattern as the ghosts' own
				-- GHOST_HARD_TIMEOUT below: no matter what else goes wrong
				-- (a bug in the token bookkeeping, an interrupted sequence
				-- that skips the normal fade-out above), this banner can
				-- never stay on screen longer than this, full stop.
				task.delay(2.5, function()
					legendaryBanner.TextTransparency = 1
					legendaryBanner.TextStrokeTransparency = 1
				end)
				playPitched(payoutThudSound, 0.55, 0.8)
				CueBridge.play("legendary_moment")
				CueBridge.duck()
				screenShake(root, 9, pace(0.35))
				particleBurst(centerOf(scorePopup), LEGENDARY_FLASH_COLOR, 10, { spread = 90, duration = 0.5 })
				for _ = 1, 4 do
					local randomPos = UDim2.fromScale(0.15 + math.random() * 0.7, 0.15 + math.random() * 0.55)
					particleBurst(randomPos, (math.random() > 0.5) and FINALE_COLOR or Color3.fromRGB(200, 130, 255), 14, { spread = 140, duration = 0.6 })
				end

				if activeFlash then activeFlash.stop() end
				activeFlash = FlashFX.play(root, "legendary", centerOf(scorePopup), { zIndex = 33, banner = legendaryBanner })

				tweenTo(legendaryBanner, { TextTransparency = 0, TextStrokeTransparency = 0.1 }, pace(0.12))
				if ClientSettings.get("reduceShake") ~= true then -- Calm mode: no pop
					tweenTo(legendaryBannerScale, { Scale = 1.15 }, pace(0.22), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					task.delay(pace(0.22), function()
						if scorePopupToken == myToken then
							tweenTo(legendaryBannerScale, { Scale = 1 }, pace(0.14), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
						end
					end)
				end

				task.wait(pace(LEGENDARY_FREEZE_HOLD))
				if scorePopupToken ~= myToken then
					return
				end
				tweenTo(legendaryBanner, { TextTransparency = 1, TextStrokeTransparency = 1 }, pace(0.4))
			end

			task.wait(pace(0.2)) -- let the hand-name pop land before the numbers start ticking

			local breakdown = preview.breakdown or {}
			local animatedCount = math.min(#breakdown, MAX_ANIMATED_ENTRIES)
			-- The hand's own Chips and Mult are already on the readout (set with the hand name, see the reset above), so the
			-- count starts from "10 x 2" and every tick after it is a card or a Patron doing something: no "0 x 0", no two
			-- empty ticks before anything interesting happens (Engine/PlayReport.baseOf).
			local baseChips, baseMult, baseCount = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayReport")).baseOf(breakdown)
			local runningChips, runningMult, runningXMult = baseChips, baseMult, 1
			local tallySounds = SoundFX.tallyPlan(breakdown, baseCount) -- one sound per entry: card ladder notes and fixed accents
			local holdCount = 0 -- entries that hold the line a beat each (Patron beats keep their own gap); 5 cards finish in 1.25 s, never over 1.4 s (Engine/ScoreSnap.cadence)
			for i = baseCount + 1, math.min(#breakdown, animatedCount) do
				local e = breakdown[i]
				if not (e.source and e.source.type == "patron") then holdCount = holdCount + 1 end
			end

			for i = baseCount + 1, #breakdown do
				local entry = breakdown[i]
				if scorePopupToken ~= myToken then
					return
				end

				local prevChips, prevMult = math.floor(runningChips + 0.5), math.floor(runningMult * runningXMult + 0.5)
				if entry.kind == "chips" then
					runningChips = runningChips + entry.amount
				elseif entry.kind == "mult" then
					runningMult = runningMult + entry.amount
				elseif entry.kind == "xmult" then
					runningXMult = runningXMult * entry.amount
				end
				-- "tips" entries deliberately don't touch chips/mult/xmult --
				-- they don't affect the score math, just the Tips reward.

				local isPatronEntry = entry.source ~= nil and entry.source.type == "patron"
				if i <= animatedCount or isPatronEntry then -- Patron beats are never cut by the entry cap
					-- PACING: a brief anticipation pause right before a
					-- big XMult hits, so the payout feels like it's
					-- building instead of ticking along at a flat rate.
					if entry.kind == "xmult" and entry.amount >= HIGH_TIER_XMULT then
						task.wait(pace(ANTICIPATION_PAUSE))
						if scorePopupToken ~= myToken then
							return
						end
					end

					local color = KIND_COLORS[entry.kind] or FINALE_COLOR
					scorePopupEventLabel.Text = formatEntryText(entry)
					scorePopupEventLabel.TextColor3 = Color3.fromRGB(255, 244, 214) -- cream on a dark outline: the kind colour read at 2:1 on the sky

					-- VISUALS: elastic pop on the event line + color coding
					-- (kept from the prior pass -- always fires regardless
					-- of whether a ghost/slot is found below, so the text
					-- readout is never dependent on the choreography
					-- resolving correctly).
					scorePopupEventScale.Scale = 0.5
					tweenTo(scorePopupEventScale, { Scale = 1 }, 0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

					-- AUDIO: pitch climbs a little with every consecutive
					-- trigger in this sequence, resetting fresh on the next
					-- Play Hand (myToken/i are both per-sequence, not global).
					-- SOUND PASS: a half step up per tick (capped at +12 semitones), the volume climbing a little, and an xmult tick an octave
					-- over the last mult tick (Engine/SoundFX.tick)
					-- Scoring sound (Engine/SoundFX.tallyPlan): each SCORING CARD is one note on the rising ladder (a retrigger is another note),
					-- so a 1 card hand is one note and a 5 card hand five. Garnish/Special/Stamp extras and Patron triggers are fixed pitch accents
					-- that never move the ladder. (Replaces the per kind ladder, SoundFX.tick("xmult", 1, multTicks), kept in SoundFX for old callers.)
					local plan = tallySounds[i]
					if plan then
						playPitched(tickSoundByName(plan.sound), plan.speed, plan.volume)
					end

					-- SOURCE-AWARE CHOREOGRAPHY: trace this entry back to
					-- the card/Patron that caused it (see Scoring.lua's
					-- breakdown[i].source) and animate THAT specific
					-- on-screen thing, falling back to the plain center
					-- popup above if it can't be found.
					local source = entry.source or { type = "hand" }
					local sourcePos = nil
					local sourceCard = nil -- a played card's ghost: its label floats BELOW the row, clear of the trigger line pill

					if source.type == "card" then
						local ghostEntry = findGhostForCard(cardGhosts, source.card)
						if ghostEntry then
							setPlayedRowFocus(playedGhosts, ghostEntry)
							highlightGhost(ghostEntry)
							sourcePos = centerOf(ghostEntry.ghost)
							sourceCard = ghostEntry.ghost
						end
					elseif source.type == "heldCard" then
						local ghostEntry = findGhostForCard(cardGhosts, source.card)
						if ghostEntry then
							highlightGhost(ghostEntry)
							sourcePos = centerOf(ghostEntry.ghost)
						end
					elseif source.type == "patron" then
						local slotFrame = patronSlotFrames[source.patronId]
						if slotFrame then
							pulsePatronSlot(slotFrame)
							pcall(function() -- Patron Row beat: hop, gold ring, effect pill, the others dim
								patronBeatNo = patronBeatNo + 1
								pcall(function() require(script.Parent.Gameplay2TierFX).noteTrigger() end) -- counted for a Combo pill
								require(script.Parent.PatronRow).trigger(source.patronId, {
									kind = entry.kind == "tips" and "money" or entry.kind, amount = entry.amount, label = entry.label,
									freeze = patronBeatNo == 2 and require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PatronEvents")).slowMode() == "freeze" },
									currentPaceDivisor > 1)
							end)
							-- voice line + hop, once per hand per Patron (cosmetic, never throws)
							pcall(function()
								require(script.Parent.PatronVoice).say(source.patronId, slotFrame, preview)
							end)
							sourcePos = centerOf(slotFrame)
						end
					end

					-- v2 table: the Patron's own pill under its tag rows is the one callout, so no text flies off the portrait
					local okFly, v2Fly = pcall(function() return isPatronEntry and require(script.Parent.Gameplay2).isActive() end)
					local okAny, v2Any = pcall(function() return require(script.Parent.Gameplay2).isActive() end)
					if sourcePos and not (okFly and v2Fly) and not (okAny and v2Any) then -- v2: the one trigger line on the banner row says it, no duplicate floating text
						if entry.kind == "tips" then
							floatTipsText(sourcePos, entry)
						elseif entry.kind == "chips" then
							flyNumberToBox(sourcePos, entry, color, chipsLabel)
						else -- mult or xmult both merge into the red Mult box
							flyNumberToBox(sourcePos, entry, color, multLabel)
						end
					end

					-- PLAYTEST FEEDBACK (Ahmed, right after Phase A shipped):
					-- "the multipliers are moving by so fast now, I liked it
					-- before where it was slower and you can take in the
					-- effects." The per-entry boost that used to live here
					-- (bigger shake/particle caps on a legendary hand) made
					-- THIS already-tuned reveal loop feel more chaotic/rushed
					-- even though its timing (ENTRY_STAGGER etc.) never
					-- actually changed -- extra shake on every single entry
					-- reads as "faster" even at the same pace. Reverted: a
					-- legendary hand's distinction is now ENTIRELY the
					-- freeze-frame beat above (and the finale's below) --
					-- every entry in between plays at the exact same
					-- intensity/pace it always has, legendary or not.
					-- an xmult gets the ring, sparks and a short 2 to 4 px shake; a card's own Chips, Mult or Stamp shows a label above it
					-- (no shake and no particles per card: the juice is the pop and the number, Engine/ScoreSnap)
					pcall(function()
						if entry.kind == "xmult" then
							Snap.punch(entry.amount, sourcePos or centerOf(scorePopup), color)
						end
						if sourceCard and sourceCard.Parent and okAny and v2Any then -- (the old table flies its own text to the box)
							-- starts under the lowest of the card and the trigger line pill and drifts further down, so the two never overlap
							local bottom = sourceCard.AbsolutePosition.Y + sourceCard.AbsoluteSize.Y
							if scorePopupEventLabel.Visible then bottom = math.max(bottom, scorePopupEventLabel.AbsolutePosition.Y + scorePopupEventLabel.AbsoluteSize.Y) end
							local topLeft = sourcePos
							Snap.float(UDim2.fromOffset(topLeft.X.Offset, bottom + 20), Snap.rules.floatText(entry.kind, entry.amount), color, 28)
						end
					end)

					-- Running totals, floored before %d -- xmult chains can
					-- easily be fractional mid-sequence (e.g. a x1.5
					-- Special) even when the eventual final mult happens to
					-- land on a whole number.
					local newChips, newMult = math.floor(runningChips + 0.5), math.floor(runningMult * runningXMult + 0.5)
					chipsLabel.Text = ScoreTextTally(newChips)
					multLabel.Text = ScoreTextTally(newMult)
					pcall(Snap.boxes, entry.kind, entry.amount, prevChips, prevMult, newChips, newMult, math.max(0.08, pace(Snap.rules.cadence(holdCount, false, beatSkip)) * 0.7)) -- counts up and bumps the box that gained
					if isPatronEntry then
						-- Patron beats come 0.24 s apart (0.2 in fast mode); the running numbers count up and bump with each one (Snap.boxes above)
						local PE = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PatronEvents"))
						if not beatSkip and ClientSettings.get("reduceShake") ~= true then task.wait(PE.gap(currentPaceDivisor > 1, beatRepeats)) end
						-- Studio beatslow:freeze: beat 2 stays up and the count up waits until beatslow:off
						while patronBeatNo == PE.FREEZE_AT and PE.slowMode() == "freeze" and scorePopupToken == myToken do task.wait(0.1) end
					else
						task.wait(pace(entry.source and entry.source.type ~= "hand" and Snap.rules.cadence(holdCount, false, beatSkip) or ENTRY_STAGGER))
					end
				end
			end

			pcall(function() -- the boost panel by the Patron row shows this hand's real Chips x Mult while a Patron added to it
				local E = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
				require(script.Parent.PatronRow).setBoost(require(E:WaitForChild("PatronBoost")).summary(breakdown))
				require(script.Parent.PatronRow).setLast({ chips = preview.chips, mult = preview.mult }) -- the hand's final Chips and Mult (boss rules and Bargain included), the same numbers the score used
			end)

			-- Boss Round and Bargain score changes land after the Patron beats, as pills on the tavern plate
			for _, note in ipairs(preview.tavernNotes or {}) do
				if scorePopupToken ~= myToken then return end
				pcall(function()
					local text, hurts = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PatronEvents")).noteText(note)
					require(script.Parent.PatronRow).tavernNote(text, hurts)
				end)
				task.wait(pace(0.3))
			end

			if scorePopupToken ~= myToken then
				return
			end

			-- Brittle Garnish cards that shattered this hand -- shown
			-- right after the reveal loop, right before the finale, so
			-- the "this card broke" beat reads as the last thing that
			-- happened to it.
			if preview.brokenCards then
				for _, brokenCard in ipairs(preview.brokenCards) do
					local ghostEntry = findGhostForCard(cardGhosts, brokenCard)
					if ghostEntry and ghostEntry.ghost.Parent then
						shatterGhost(ghostEntry)
					end
				end
			end

			clearPlayedRowFocus(playedGhosts)

			-- FINALE: the real final numbers (guaranteed correct -- see file
			-- header comment), biggest pop + shake + burst + a pitched-down
			-- "bass thud" to land the payout.
			scorePopupEventLabel.Text = ""
			-- Floor both before %d -- chips can end up fractional too now
			-- (a Boss Round's chips-halving applied to an odd base chips
			-- value), not just mult -- Lua 5.3's %d hard-errors on a
			-- non-integral float.
			chipsLabel.Text = ScoreTextTally(math.floor(preview.chips + 0.5))
			multLabel.Text = ScoreTextTally(math.floor(preview.mult + 0.5))
			pcall(Snap.final, ScoreTextTally(math.floor(preview.chips + 0.5)), ScoreTextTally(math.floor(preview.mult + 0.5))) -- a count up still running lands, then the real numbers
			local okF, v2Finale = pcall(function() return require(script.Parent.Gameplay2).isActive() end)
			v2Finale = okF and v2Finale -- the v2 table shakes with the total's slam (Gameplay2ScoreFX, 0.25 s later, scaled to the hand), not here
			-- GAME FEEL: the finale pop grows with the hand's share of the Target, its hand name takes the tier's color,
			-- a big hand (half the Target or more) gets an extra slam, and the combo counter ticks up (visual only).
			local feelTier = ScoreFeel.tierFor(preview.score, preview.targetScore)
			local feelColor = ScoreFeel.tierColor(feelTier)
			if feelTier <= 1 and setInkAccent then
				scorePopupHandName.TextColor3 = setInkAccent -- small hand: the set accent; bigger hands keep their tier colour
			else
				scorePopupHandName.TextColor3 = Color3.fromRGB(feelColor[1], feelColor[2], feelColor[3])
			end
			scorePopupScale.Scale = ScoreFeel.popScale(feelTier)
			do
				local slam = ScoreFeel.slamFor(feelTier)
				if slam > 0 and currentPaceDivisor == 1 and not v2Finale then -- Reduce shake is honored inside screenShake; Fast skips it
					screenShake(root, slam + 3, 0.22)
				end
				pcall(function()
					-- The finale's pieces share the played cards' row and never touch (Engine/ScoreFeel.finaleRow): the readout
					-- stays where it stands, the banner keeps clear of it, the combo shout starts beyond the cards and the banner.
					-- ("TARGET CLEARED!" was half hidden under the readout; the shout sat on the Patron row's name plates.)
					local bannerText = (ScoreJuice.isNewBest(preview.score, preview.isRunStart and 0 or juiceBest) and "NEW BEST!")
						or (ScoreJuice.clearsTarget(preview.roundScoreBefore, preview.score, preview.targetScore) and "TARGET CLEARED!") or nil
					local rootPos, rootSize = root.AbsolutePosition, root.AbsoluteSize
					local bannerCy = 0.4 * rootSize.Y -- the v2 table moves the banner to the top of its stage, under the Patron pill rows
					pcall(function()
						local Eng = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
						if require(Eng:WaitForChild("FeatureFlags")).gameplay() == 2 then
							bannerCy = require(Eng:WaitForChild("Gameplay2Layout")).bannerY(rootSize.X, rootSize.Y)
						end
					end)
					local bandTop, bandBottom = bannerCy - 28, bannerCy + 28 -- the banner's own band
					local readoutLeft, readoutRight = nil, nil
					local middle = scorePopup.AbsolutePosition.X + scorePopup.AbsoluteSize.X / 2 - rootPos.X
					for _, partName in ipairs({ "ReadoutPill", "HandPill" }) do
						local part = scorePopup:FindFirstChild(partName)
						if part and part.Visible then
							local top = part.AbsolutePosition.Y - rootPos.Y
							if top < bandBottom and top + part.AbsoluteSize.Y > bandTop then
								-- (this part of the readout is in the banner's band; 1.25: the readout swells that far when the round is cleared)
								local reach = part.Size.X.Offset / 2 * 1.25
								readoutLeft = math.min(readoutLeft or (middle - reach), middle - reach)
								readoutRight = math.max(readoutRight or (middle + reach), middle + reach)
							end
						end
					end
					local plan = ScoreFeel.finaleRow({
						screenW = rootSize.X, cardsLeft = scorePopup:GetAttribute("RowLeft"), cardsRight = scorePopup:GetAttribute("RowRight"),
						handLeft = scorePopup:GetAttribute("RowHandLeft"), bannerHalf = bannerText and ScoreFeel.bannerHalf(bannerText) or 0,
						readoutLeft = readoutLeft, readoutRight = readoutRight,
					})
					juiceBanner.Position = UDim2.new(0, plan.bannerX, 0, bannerCy)
					juiceBanner:SetAttribute("Tag", false)
					juiceBanner.Size = UDim2.new(0, 520, 0, 56); juiceBanner.TextSize = 34
					pcall(function() -- v2 table: the banner is a small tag in the Score plate's progress row, 12 px inside the border
						if not bannerText then return end
						local row = root:FindFirstChild("ScoreProgress", true)
						if not (row and row.Visible and row.AbsoluteSize.X > 0) then return end
						local ClearTag = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ClearTag"))
						local tag = ClearTag.fit({ x = row.AbsolutePosition.X - rootPos.X, y = row.AbsolutePosition.Y - rootPos.Y, w = row.AbsoluteSize.X, h = row.AbsoluteSize.Y }, bannerText)
						juiceBanner.Size = UDim2.fromOffset(tag.w, tag.h)
						juiceBanner.TextSize = tag.size
						juiceBanner.TextWrapped = false
						juiceBanner.Position = UDim2.fromOffset(tag.cx, tag.cy)
						juiceBanner:SetAttribute("Tag", true)
						row.TextTransparency = 1 -- the tag stands in the progress row; the line is back after 2.5 s
						task.delay(2.5, function() if row.Parent then row.TextTransparency = 0.1 end end)
						print(("[ClearTag] %s cx=%d cy=%d w=%d h=%d size=%d row w=%d fits=%s"):format(bannerText, tag.cx, tag.cy, tag.w, tag.h, tag.size, row.AbsoluteSize.X, tostring(tag.fits)))
					end)
					if bannerText then pcall(function() require(script.Parent.PatronVoice).suppress(2.5) end) end -- no speech bubble beside the banner
					require(script.Parent.ComboCounter).stand({
						side = plan.side, edge = plan.comboEdge, limit = plan.limit,
						y = scorePopup:GetAttribute("RowMid") or (0.4 * rootSize.Y),
					})
				end)
				pcall(function()
					require(script.Parent.ComboCounter).hand(preview.score, (preview.roundScoreBefore or 0) <= 0)
				end)
			end
			tweenTo(scorePopupScale, { Scale = 1 }, 0.22, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
			tweenTo(chipsScale, { Scale = 1.3 }, 0.1)
			tweenTo(multScale, { Scale = 1.3 }, 0.1)
			task.delay(0.1, function()
				if scorePopupToken == myToken then
					tweenTo(chipsScale, { Scale = 1 }, 0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					tweenTo(multScale, { Scale = 1 }, 0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				end
			end)

			-- POLISH (Phase 14 playtest feedback): payoutThudSound used to be
			-- "magic_bomb" pitched way down (0.55x) to fake a heavy impact --
			-- reported as "way too aggressive, sounds like a kamehameha."
			-- It's now "cash register" (see Sound.lua), a completely
			-- different sound family that doesn't need disguising -- just a
			-- gentle 0.85x to land it with a touch of weight.
			playPitched(payoutThudSound, 0.85, 0.6)
			pcall(function() require(script.Parent.Cue).play("score_total") end) -- the total lands (silent if the id is empty)
			pcall(function() require(script.Parent.ScoreLand).land() end) -- the board's round score counts up now, with the payout
			CueBridge.coinCascade(0.35) -- the payout landing: 3 coins 60 ms apart at slightly different pitch
			CueBridge.sting(preview.name) -- a hand-type sting by tier (the biggest tier also ducks the music)

			-- PLAYTEST FEEDBACK: same revert as the per-entry loop above --
			-- the finale's own boost is gone too. A legendary hand's whole
			-- distinction is the freeze-frame beat at the very start now;
			-- everything from here on (including this finale) plays
			-- identically to a normal hand's reveal.
			local finalMagnitude = math.min(10, preview.score / 40)
			if not v2Finale then screenShake(root, math.min(10, 3 + finalMagnitude), 0.3) end
			particleBurst(centerOf(scorePopup), FINALE_COLOR, math.min(24, 8 + math.floor(finalMagnitude)), { spread = 110, duration = 0.6 })
			pcall(function() require(script.Parent.FlairFX).finisher(particleBurst, centerOf(scorePopup), preview, ScoreJuice.clearsTarget(preview.roundScoreBefore, preview.score, preview.targetScore)) end) -- equipped Finisher: any clearing hand, stronger on big hands

			-- POLISH 1: record hand flourish + target-cleared pulse (rules in
			-- Engine/ScoreJuice). Slow-motion beat is a short hold with the
			-- popup scaled up; skipped on Fast pace (currentPaceDivisor > 1).
			do
				if preview.isRunStart then
					juiceBest = 0
				end
				local newBest = ScoreJuice.isNewBest(preview.score, juiceBest)
				local clears = ScoreJuice.clearsTarget(preview.roundScoreBefore, preview.score, preview.targetScore)
				juiceBest = math.max(juiceBest, preview.score)
				pcall(function() require(script.Parent.TavernLifeFX).warmFlash(root, preview.score, preview.targetScore) end) -- brief warm wash on a big hand
				if newBest or clears then
					local color = newBest and Color3.fromRGB(255, 214, 90) or Color3.fromRGB(150, 235, 150)
					juiceBanner.Text = newBest and "NEW BEST!" or "TARGET CLEARED!"
					juiceBanner.TextColor3 = color
					juiceBanner.TextTransparency = 0
					juiceBanner.TextStrokeTransparency = 0.2
					juiceEdge.Transparency = 0
					juiceScale.Scale = 0.5
					tweenTo(juiceScale, { Scale = juiceBanner:GetAttribute("Tag") and 1 or 1.1 }, pace(0.25), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
					playPitched(payoutThudSound, 1.25, 0.5)
					if clears then
						CueBridge.play("win", 0.6) -- the round win: the win sting and a coin cascade, the music ducks for the beat
						CueBridge.coinCascade(0.3)
						CueBridge.duck()
					end
					screenShake(root, ScoreJuice.shakeFor(preview.score, preview.targetScore), pace(0.3))
					particleBurst(centerOf(scorePopup), color, ScoreJuice.burstFor(preview.score, preview.targetScore), { spread = 140, duration = 0.7 })
					if clears then
						tweenTo(scorePopupScale, { Scale = 1.25 }, pace(0.15))
						task.delay(pace(0.15), function()
							if scorePopupToken == myToken then
								tweenTo(scorePopupScale, { Scale = 1 }, pace(0.3), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
							end
						end)
					end
					if currentPaceDivisor == 1 then
						task.wait(ScoreJuice.slowMoFor(newBest, clears))
					end
					task.delay(pace(1.4), function()
						tweenTo(juiceBanner, { TextTransparency = 1, TextStrokeTransparency = 1 }, pace(0.4))
						tweenTo(juiceEdge, { Transparency = 1 }, pace(0.4))
					end)
					-- Hard safety net like the other banners.
					task.delay(2.5, function()
						juiceBanner.TextTransparency = 1
						juiceBanner.TextStrokeTransparency = 1
						juiceEdge.Transparency = 1
					end)
					if scorePopupToken ~= myToken then
						return
					end
				end
			end

			-- "Played cards drop off the bottom of the screen into the
			-- discard pile" -- used to fire alongside the finale burst/thud
			-- above; now waits DROPOFF_START_DELAY (see that constant) so
			-- it reads as its own separate, calmer beat instead of getting
			-- lumped in with the "explosion."
			local lanePL = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PlayedLane"))
			task.delay(lanePL.holdFor(os.clock() - playedAt, pace(DROPOFF_START_DELAY)), function() -- the cards stay on the felt at least MIN_VISIBLE s
				if scorePopupToken == myToken then
					dropOffPlayedGhosts(playedGhosts)
				end
			end)

			-- Hide AFTER the sequence actually finishes, not on a fixed
			-- timer from when Play Hand was clicked -- a hand loaded with
			-- Patrons/Garnishes (several anticipation pauses stacked up)
			-- can easily take longer than any one fixed delay would assume,
			-- and hiding mid-sequence would cut the reveal off early. Ghost
			-- cleanup piggybacks on this same delay.
			--
			-- BUGFIX: this used to just be pace(FINALE_LINGER), on the
			-- assumption the drop-off tweens were always done well before
			-- it fired. That was already a slightly optimistic guess for a
			-- big hand (5+ played cards' stagger + DROPOFF_DURATION could
			-- exceed FINALE_LINGER, letting destroyGhosts below force-cut a
			-- ghost mid-tween -- an abrupt pop instead of its own shrink-
			-- to-nothing), and adding DROPOFF_START_DELAY above only made
			-- that worse. Computed properly now from the actual number of
			-- played ghosts this hand, so destroyGhosts can never fire
			-- before every ghost's own drop-off tween has genuinely
			-- finished -- small hands are unaffected (FINALE_LINGER still
			-- wins the max()), only big ones get the extra beat they
			-- actually need.
			local worstCaseDropoffTime = pace(DROPOFF_START_DELAY)
				+ pace(math.max(0, #playedGhosts - 1) * 0.04)
				+ pace(DROPOFF_DURATION)
			-- A hand that ended the round kept the next screen back (Client/RevealHold): it opens as this popup hides.
			pcall(function() require(script.Parent.RevealHold).landed(math.max(pace(FINALE_LINGER), worstCaseDropoffTime + 0.05)) end)
			task.delay(math.max(pace(FINALE_LINGER), worstCaseDropoffTime + 0.05), function()
				if scorePopupToken == myToken then
					scorePopup.Visible = false
					pcall(function() require(script.Parent.Gameplay2).setPlaying(false) end)
					destroyGhosts(liveGhosts)
					liveGhosts = {}
				end
			end)
		end)
	end

	-- BUGFIX (Ahmed's Studio screenshot): nothing used to stop an in-flight
	-- reveal sequence if the game moved on to a new phase mid-animation --
	-- e.g. the hand that was just played WON the round, and the server's
	-- response (phase -> "shop") can arrive well before a several-second
	-- reveal sequence (several anticipation pauses stacked up) finishes.
	-- The sequence kept animating right through the phase change, so its
	-- ghosts (parented straight to `root`, which stays around under the
	-- Shop overlay) were still visibly flying around ON TOP of the Shop
	-- screen -- exactly what Ahmed's screenshot showed (a leftover played
	-- card + its flying number stuck floating over the Patron/Pack
	-- listings). Bumping the token immediately invalidates the running
	-- coroutine (it bails at its next per-entry check) and this also does
	-- the same cleanup its normal end-of-sequence path would have done,
	-- right now instead of waiting for a `task.delay` that may never
	-- fire correctly once the coroutine's already bailed early.
	local function cancelScorePopup()
		scorePopupToken = scorePopupToken + 1
		pcall(Snap.cancel)
		-- nothing is left to wait for: the board shows the real total and a kept-back state is drawn (both do nothing
		-- when no reveal was being waited for, which is every ordinary call of this function)
		pcall(function() require(script.Parent.ScoreLand).land() end)
		pcall(function() require(script.Parent.RevealHold).cancelled() end)
		scorePopup.Visible = false
		pcall(function() require(script.Parent.Gameplay2).setPlaying(false) end)
		scorePopupEventLabel.Text = ""
		-- PHASE A (Spectacle pass): defensive reset, same reasoning as the
		-- rest of this function -- a phase change mid-sequence shouldn't be
		-- able to leave a legendary flash/banner stuck visible over
		-- whatever screen comes next. Both TextTransparency (fill) AND
		-- TextStrokeTransparency (outline) -- see this banner's own BUGFIX
		-- comment at its creation for why leaving either one out is exactly
		-- how it got stuck visible in the first place.
		legendaryBanner.TextTransparency = 1
		legendaryBanner.TextStrokeTransparency = 1
		if activeFlash then activeFlash.stop() activeFlash = nil end
		-- PHASE C: same defensive reset for the True Wildcard's own
		-- banner/flash pair -- see wildcardBanner's own comment at its
		-- creation.
		wildcardBanner.TextTransparency = 1
		wildcardBanner.TextStrokeTransparency = 1
		destroyGhosts(liveGhosts)
		liveGhosts = {}
	end
	finishBrokenReveal = cancelScorePopup

	return {
		showScorePopup = showScorePopup,
		cancelScorePopup = cancelScorePopup,
	}
end
