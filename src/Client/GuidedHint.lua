--[[
	Client/GuidedHint.lua
	The guided first hand hint (Engine/GuidedHand): a small two line parchment plate between the Patron row and the hand and a gold
	outline on the first card, then on Play Hand, until the first hand is played. Display only: it never takes clicks and never
	changes the run. The outline pulses only when Calm mode is off.

	update(layer, state, selectedCount, firstCard, playButton, r, cards)   r = Layout rects of the screen (pixels); cards = the hand's card
	buttons (the first two get the outline). A small Skip plate beside the hint ends it; it is the only thing here that takes a click.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Guided = require(Engine:WaitForChild("GuidedHand"))
local ClientSettings = require(script.Parent.ClientSettings)
local FxLoop = require(script.Parent.FxLoop)

local M = {}
local plate, line1, line2, outline, outline2, outlineOn, skipBtn
local pulseLoop
local extra = {} -- steady outlines on the rest of the best play
local skipped = false -- Skip hides the hint for the rest of this session; the server flag already makes it once per profile

local GOLD = Color3.fromRGB(246, 196, 70)

-- A UIStroke straight on a card button never painted (the card art and face are its children, and the button itself draws no ring), so each
-- outline lives on its own empty ring Frame (z 70, rounded like the card) that is parented to the card: place(stroke, card) / place(stroke, nil).
local rings = setmetatable({}, { __mode = "k" })
local function ringOf(stroke)
	local f = rings[stroke]
	if not f then
		f = Instance.new("Frame")
		f.Name = "GuidedRing"
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Active = false
		f.ZIndex = 70
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = f
		stroke.Parent = f
		rings[stroke] = f
	end
	return f
end
local function place(stroke, target)
	ringOf(stroke).Parent = target
end

local function build(layer)
	plate = Instance.new("Frame")
	plate.Name = "GuidedHint"
	plate.AnchorPoint = Vector2.new(0.5, 0)
	plate.BackgroundColor3 = Color3.fromRGB(46, 28, 14)
	plate.BackgroundTransparency = 0.05
	plate.BorderSizePixel = 0
	plate.Active = false
	plate.ZIndex = 30
	plate.Parent = layer
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = plate
	local st = Instance.new("UIStroke"); st.Color = GOLD; st.Thickness = 2; st.Parent = plate; local plateStroke = st
	pcall(function() require(script.Parent.TavernKit).painted(plate, "wh_target") end) -- painted frame, flat plate if it does not load
	local function line(name, y, size, color)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.GothamBold
		t.TextSize = size
		t.TextColor3 = color
		t.TextTransparency = 0
		t.TextStrokeTransparency = 1
		t.Size = UDim2.new(0.9, 0, 0.5, 0)
		t.Position = UDim2.new(0.05, 0, y, 0)
		t.ZIndex = 31
		t.Parent = plate
		return t
	end
	line1 = line("Line1", 0, 18, Color3.fromRGB(255, 244, 214))
	line2 = line("Line2", 0.5, 15, Color3.fromRGB(235, 218, 180))
	pcall(function() -- equipped Card Set ink and plate at 7:1, classic unchanged
		require(script.Parent.HintSkin).bind(plate, plateStroke, { line1, line2 }, {
			plate = plate.BackgroundColor3, edge = GOLD, ink = Color3.fromRGB(255, 244, 214) })
	end)
	outline = Instance.new("UIStroke")
	outline.Name = "GuidedOutline"
	outline.Color = GOLD
	outline.Thickness = 4
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- Contextual strokes a TextButton's (empty) text, so no gold ring ever showed on the card
	outline.Enabled = false
	outline2 = outline:Clone()
	outline2.Name = "GuidedOutline2"
	skipBtn = Instance.new("TextButton")
	skipBtn.Name = "GuidedSkip"
	skipBtn.ZIndex = 32
	pcall(function() require(script.Parent.TavernKit).skin(skipBtn, "Skip", "secondary") end)
	skipBtn.Parent = layer
	pcall(function() require(script.Parent.TavernKit).painted(skipBtn, "wh_btn_dark") end)
	-- readable on any plate: solid dark fill, cream text, 16 px (the painted dark plate alone left dim text on dark)
	skipBtn.BackgroundColor3 = Color3.fromRGB(44, 30, 18)
	skipBtn.BackgroundTransparency = 0
	skipBtn.TextColor3 = Color3.fromRGB(250, 235, 200)
	skipBtn.TextTransparency = 0
	skipBtn.TextStrokeTransparency = 1
	skipBtn.TextSize = 16
	skipBtn.Font = Enum.Font.GothamBold
	skipBtn.ZIndex = 34
	local shade = skipBtn:FindFirstChild("Shade") -- the skin's dark gradient also tints the words (cream came out dim brown)
	if shade then shade:Destroy() end
	skipBtn.MouseButton1Click:Connect(function() skipped = true; M.hide() end)
end

function M.hide()
	if plate then plate.Visible = false end
	if skipBtn then skipBtn.Visible = false end
	if pulseLoop then pulseLoop.cancel(); pulseLoop = nil end
	outlineOn = nil
	if outline then outline.Enabled = false; place(outline, nil) end
	if outline2 then outline2.Enabled = false; place(outline2, nil) end
	for _, o in ipairs(extra) do o.Enabled = false; place(o, nil) end
end

function M.update(layer, state, selectedCount, firstCard, playButton, r, cards, portrait)
	local calm = ClientSettings.get("reduceShake") == true
	local hint = Guided.hint(state and state.guidedFirstHand == true, state and state.handsPlayedTotal, selectedCount, calm)
	if not plate or plate.Parent ~= layer then build(layer) end
	if not hint or skipped then
		M.hide()
		return
	end
	if line1.Text ~= hint.line1 then pcall(function() require(script.Parent.Cue).play("chip", 0.8) end) end -- a new guided line ticks softly (it used to appear silently)
	plate.Visible = true
	line1.Text, line2.Text = hint.line1, hint.line2
	local pr = portrait and portrait.plate or Guided.plateRect(r, layer.AbsoluteSize.Y)
	-- a short window leaves under 44 px: one line only, so nothing is cut
	local one = pr.h < 44
	line2.Visible = not one
	line1.Size = UDim2.new(1, -16, one and 1 or 0.5, 0)
	line1.TextSize = one and math.max(14, math.min(18, pr.h - 6)) or 18
	plate.Size = UDim2.fromOffset(pr.w, pr.h)
	plate.Position = UDim2.fromOffset(pr.x + pr.w / 2, pr.y)
	local sr = portrait and portrait.skip or Guided.skipRect(pr, layer.AbsoluteSize.X, r.hand and r.hand.y)
	skipBtn.Visible = true
	skipBtn.Size = UDim2.fromOffset(math.max(44, sr.w), math.max(44, sr.h))
	skipBtn.Position = UDim2.fromOffset(sr.x, sr.y)
	local best = hint.target == "card" and state and Guided.bestPlay(state.hand) or nil
	local target = hint.target == "card" and firstCard or playButton
	outline2.Enabled = false
	place(outline2, nil)
	for _, o in ipairs(extra) do o.Enabled = false; place(o, nil) end
	if best and cards then -- outline the cards of the best legal hand (Engine/GuidedHand.bestPlay); steady, so Calm mode is static
		local first = cards[best.indices[1]]
		if first and first.Parent then target = first end
		for k = 2, #best.indices do
			local c = cards[best.indices[k]]
			if c and c.Parent then
				local o = extra[k - 1]
				if not o then o = outline:Clone(); o.Name = "GuidedOutlineBest"; extra[k - 1] = o end
				o.Transparency = 0
				place(o, c)
				o.Enabled = true
			end
		end
	elseif hint.target == "card" and cards and cards[2] and cards[2].Parent then
		place(outline2, cards[2])
		outline2.Enabled = true
	end
	if target and target.Parent then
		if ringOf(outline).Parent ~= target then place(outline, target) end
		outline.Enabled = true
		if hint.pulse and outlineOn ~= target then
			outlineOn = target
			outline.Transparency = 0
			if pulseLoop then pulseLoop.cancel() end
			local t0 = os.clock()
			pulseLoop = FxLoop.add(function()
				if not outline or ringOf(outline).Parent == nil or not outline.Enabled then pulseLoop = nil; return true end
				if ClientSettings.get("reduceShake") == true then -- Calm mode switched on: a steady outline, loop ends
					outline.Transparency = 0
					pulseLoop = nil
					return true
				end
				outline.Transparency = 0.3 + 0.3 * math.sin((os.clock() - t0) * math.pi / 0.7) -- 0 to 0.6 over 1.4 s, on the one loop
			end, 0.05)
		elseif not hint.pulse then
			outlineOn = nil
			if pulseLoop then pulseLoop.cancel(); pulseLoop = nil end
			outline.Transparency = 0
		end
	end
end

-- Phone portrait (older play screen, under 720 wide): same hint, placed from the live hand and button rows (Engine/GuidedHand.portraitRects).
function M.updatePortrait(layer, state, deps, size)
	local show = deps.selectedCount and state and state.phase == "playing" and state.guidedFirstHand == true and deps.handFrame.Visible and deps.actionFrame
	if not show then
		if plate then M.hide() end
		return
	end
	local o = layer.AbsolutePosition
	local function rect(f) return { x = f.AbsolutePosition.X - o.X, y = f.AbsolutePosition.Y - o.Y, w = f.AbsoluteSize.X, h = f.AbsoluteSize.Y } end
	local inset = game:GetService("GuiService"):GetGuiInset().Y
	local pr = Guided.portraitRects(size.X, size.Y, rect(deps.handFrame), rect(deps.actionFrame), inset + 4)
	M.update(layer, state, deps.selectedCount(), deps.firstCard and deps.firstCard(), deps.playButton, nil, deps.cards and deps.cards(), pr)
end

return M
