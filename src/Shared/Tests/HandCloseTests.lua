-- Play Hand closes the hand row: the real Client/HandClose and Client/PlayGhosts run against the fake GUI. After a play the cards that
-- stay stand in a closed row (no empty slot between or beside them), fanned for the smaller hand, and slide there from where they stood
-- (no jump on the first frame). One play creates a bounded number of Instances and the slide creates none.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine
local W, GAP, FRAME_W = 90, 6, 900

local function setup(opts)
	opts = opts or {}
	local FakeGui = require(script.Parent.FakeGui)
	local HC = require(ENGINE.HandClose)
	local PM = require(ENGINE.PlayMotion)
	local loops, made = {}, { n = 0 }
	local stubs = {
		ClientSettings = { get = function(k) if k == "reduceShake" then return opts.calm == true end return nil end },
		FxLoop = { add = function(fn) loops[#loops + 1] = fn; return { cancel = function() end } end },
	}
	local env, state = FakeGui.env({ stubs = stubs })
	env.Instance = { new = function(c) made.n = made.n + 1; return FakeGui.new(c) end }
	env.game = { GetService = function(_, name)
		if name == "ReplicatedStorage" then
			local engine = FakeGui.folder({ HandClose = HC, PlayMotion = PM })
			return { WaitForChild = function() return { WaitForChild = function() return engine end } end }
		end
		return state.services[name] or {}
	end }
	local Close = FakeGui.load("src/Client/HandClose.lua", env)
	return FakeGui, Close, HC, PM, loops, made
end

-- a hand of n slots like rebuildHand builds: a slot Frame (HandIndex, LayoutOrder) holding a centred card button and a DepthScale
local function buildHand(FakeGui, n)
	local hand = FakeGui.new("Frame")
	hand.AbsoluteSize = { X = FRAME_W, Y = 200 }
	local list = FakeGui.new("UIListLayout")
	list.Padding = { Scale = 0, Offset = GAP }
	list.Parent = hand
	local slots = {}
	for i = 1, n do
		local slot = FakeGui.new("Frame")
		slot.LayoutOrder = i
		slot:SetAttribute("HandIndex", i)
		slot.AbsoluteSize = { X = W, Y = 130 }
		local btn = FakeGui.new("TextButton")
		btn.Position = { X = { Scale = 0.5, Offset = 0 }, Y = { Scale = 0.5, Offset = 0 } }
		slot:SetAttribute("FanX", 0); slot:SetAttribute("FanY", 0); slot:SetAttribute("FanRot", 0)
		local us = FakeGui.new("UIScale"); us.Name = "DepthScale"; us.Parent = slot
		btn.Parent = slot
		slot.Parent = hand
		slots[i] = slot
	end
	return hand, slots
end

-- what the UIListLayout does: visible slots in LayoutOrder, centred, GAP apart. Returns { [slot] = left x }
local function listLeft(hand)
	local vis = {}
	for _, c in ipairs(hand:GetChildren()) do
		if c:GetAttribute("HandIndex") and c.Visible then vis[#vis + 1] = c end
	end
	table.sort(vis, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
	local total = #vis * W + math.max(0, #vis - 1) * GAP
	local x, out = (FRAME_W - total) / 2, {}
	for _, s in ipairs(vis) do out[s] = x; x = x + W + GAP end
	return out, vis
end

local function withFan(fn)
	local PM = require(ENGINE.PlayMotion)
	local on, fan = PM.HAND_FAN_ENABLED, PM.FAN
	PM.HAND_FAN_ENABLED, PM.FAN = true, { deg = 6.5, dip = 28, tuck = 12, endScale = 0.92 }
	local ok, err = pcall(fn)
	PM.HAND_FAN_ENABLED, PM.FAN = on, fan
	if not ok then error(err, 0) end
end

local function cardCentre(slot, left)
	local b = slot:FindFirstChildOfClass("TextButton")
	return left + W / 2 + b.Position.X.Offset
end

table.insert(tests, { name = "HandClose: after a play the remaining cards stand in a closed, re-fanned row with no empty slot", fn = function()
	if not (io and io.open) then return end
	withFan(function()
		local FakeGui, Close, HC, PM, loops = setup()
		local hand, slots = buildHand(FakeGui, 8)
		local before = listLeft(hand)
		local played = { [2] = true, [3] = true, [6] = true }
		expectTrue(Close.close(hand, played) == 3, "three slots leave the row")
		local after, vis = listLeft(hand)
		expectTrue(#vis == 5, "five cards are left in the row")
		for i = 2, #vis do expectTrue(after[vis[i]] - after[vis[i - 1]] == W + GAP, "no gap between kept cards " .. i) end
		expectTrue(math.abs((after[vis[1]] + (after[vis[5]] + W)) / 2 - FRAME_W / 2) < 0.01, "the closed row is centred")
		for _, i in ipairs({ 2, 3, 6 }) do expectTrue(slots[i].Visible == false, "played slot " .. i .. " is out of the layout") end
		-- the fan is for 5 cards, not 8: ends tilt and dip, the middle card sits level and highest
		local k = 0
		for _, s in ipairs(vis) do
			k = k + 1
			local ox, oy = PM.cardOffset(k, 5)
			expectTrue(s:GetAttribute("FanX") == math.floor(ox + 0.5) and s:GetAttribute("FanY") == math.floor(oy + 0.5), "fan offset of card " .. k)
			expectTrue(math.abs(s:GetAttribute("FanRot") - PM.cardTilt(k, 5)) < 1e-9, "fan tilt of card " .. k)
		end
		expectTrue(vis[3]:GetAttribute("FanY") == 0 and vis[1]:GetAttribute("FanY") > 0, "centre card level, end card dipped")
		-- first frame: nobody jumps. Each kept card is drawn where it stood before the row closed
		for _, s in ipairs(vis) do
			local old = before[s] + W / 2 + 0
			expectTrue(math.abs(cardCentre(s, after[s]) - old) < 1.01, "card " .. s:GetAttribute("HandIndex") .. " starts from where it stood")
		end
		-- the slide runs to the closed fan
		expectTrue(#loops == 1, "one loop moves every kept card")
		local clock = os.clock
		os.clock = function() return clock() + 5 end
		local done = loops[1](0.016)
		os.clock = clock
		expectTrue(done == true, "the slide finishes")
		k = 0
		for _, s in ipairs(vis) do
			k = k + 1
			local b = s:FindFirstChildOfClass("TextButton")
			expectTrue(b.Position.X.Offset == s:GetAttribute("FanX") and b.Position.Y.Offset == s:GetAttribute("FanY"), "card " .. k .. " rests on its fan seat")
			expectTrue(math.abs(b.Rotation - PM.cardTilt(k, 5)) < 1e-9, "card " .. k .. " rests at its fan tilt")
			expectTrue(s:GetAttribute("Closing") == nil, "the depth pass is handed the card back")
		end
	end)
end })

table.insert(tests, { name = "HandClose: calm mode snaps into the closed fan with no loop at all", fn = function()
	if not (io and io.open) then return end
	withFan(function()
		local FakeGui, Close, _, PM, loops = setup({ calm = true })
		local hand = buildHand(FakeGui, 8)
		Close.close(hand, { [1] = true, [4] = true })
		local _, vis = listLeft(hand)
		expectTrue(#vis == 6 and #loops == 0, "six cards left, nothing animates")
		for k, s in ipairs(vis) do
			local b = s:FindFirstChildOfClass("TextButton")
			local ox = PM.cardOffset(k, 6)
			expectTrue(b.Position.X.Offset == math.floor(ox + 0.5) and math.abs(b.Rotation - PM.cardTilt(k, 6)) < 1e-9, "card " .. k .. " is in its seat at once")
			expectTrue(s:GetAttribute("Closing") == nil, "no slide owns it")
		end
	end)
end })

table.insert(tests, { name = "HandClose: the slide and the closing create no Instances, and playing the whole hand leaves nothing behind", fn = function()
	if not (io and io.open) then return end
	local FakeGui, Close, _, _, loops, made = setup()
	local hand = buildHand(FakeGui, 8)
	Close.close(hand, { [1] = true, [2] = true, [3] = true })
	local clock = os.clock
	local t = clock()
	for step = 1, 12 do
		os.clock = function() return t + step * 0.02 end
		loops[1](0.016)
	end
	os.clock = clock
	expectTrue(made.n == 0, "closing and sliding made " .. made.n .. " Instances")
	local hand2 = buildHand(FakeGui, 5)
	expectTrue(Close.close(hand2, { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true }) == 5, "an all-cards play empties the row without error")
end })

-- ===== the card copies one Play Hand makes =====
-- A hand card button like rebuildHand builds it (art, rank label, selection stroke, corner, hover rim, shadow); the face a copy gets is
-- modelled at what Client/CardFace builds on an ivory card (about 30 Instances) so the count is honest without the whole Card Set art.
local FACE_PARTS, BUTTON_PARTS = 30, 9

local function ghostSetup()
	local FakeGui = require(script.Parent.FakeGui)
	local made = { n = 0 }
	local env = FakeGui.env({ stubs = {} })
	env.Instance = { new = function(c) made.n = made.n + 1; return FakeGui.new(c) end }
	local Ghosts = FakeGui.load("src/Client/PlayGhosts.lua", env)
	local CardFace = { build = function(button)
		local old = button:FindFirstChild("CardFace")
		if old then old:Destroy() end
		local face = FakeGui.new("Frame"); face.Name = "CardFace"; made.n = made.n + 1
		for _ = 1, FACE_PARTS - 1 do local p = FakeGui.new("Frame"); made.n = made.n + 1; p.Parent = face end
		face.Parent = button
	end }
	local PlayReport = { ghostFace = function(card) return card.rank, card.suit, false end }
	return FakeGui, Ghosts, CardFace, PlayReport, made
end

local function ghostHand(FakeGui, n)
	local root = FakeGui.new("Frame")
	local hand, buttons, cards, vp = {}, {}, {}, {}
	for i = 1, n do
		local b = FakeGui.new("TextButton")
		b.AbsoluteSize = { X = W, Y = 130 }
		b.AbsolutePosition = { X = (i - 1) * 96, Y = 400 }
		for p = 1, BUTTON_PARTS - 1 do
			local c = FakeGui.new(p == 2 and "UIStroke" or "Frame")
			if p == 3 then c.Name = "HoverRim" end
			c.Parent = b
		end
		local face = FakeGui.new("Frame"); face.Name = "CardFace"; face.Parent = b
		local slot = FakeGui.new("Frame"); b.Parent = slot
		buttons[i] = b; cards[i] = { rank = i, suit = "Hearts" }; vp[i] = i
	end
	return root, cards, buttons, vp
end

table.insert(tests, { name = "Play Hand copies: only the played cards are copied (a held card only when the score names it)", fn = function()
	if not (io and io.open) then return end
	local FakeGui, Ghosts, CardFace, PlayReport = ghostSetup()
	local root, cards, buttons, vp = ghostHand(FakeGui, 8)
	local out = Ghosts.build({ root = root, hand = cards, indices = { 2, 5, 7 }, wild = nil, breakdown = {}, cardButtons = buttons, cardVisualPosition = vp,
		CardFace = CardFace, PlayReport = PlayReport, rankNames = {}, suitSymbols = {}, redSuits = {} })
	expectTrue(#out == 3 and #root:GetChildren() == 3, "three played cards, three copies, no copy of the five held ones")
	for _, e in ipairs(out) do expectTrue(e.isPlayed and e.ghost.Visible, "a played copy is shown") end
	for _, i in ipairs({ 2, 5, 7 }) do expectTrue(buttons[i].Visible == false, "the real played card " .. i .. " is hidden") end
	expectTrue(buttons[1].Visible ~= false, "a held card stays on the table")
	local out2 = Ghosts.build({ root = FakeGui.new("Frame"), hand = cards, indices = { 2 }, breakdown = { { source = { type = "heldCard", card = cards[4] } } },
		cardButtons = buttons, cardVisualPosition = vp, CardFace = CardFace, PlayReport = PlayReport, rankNames = {}, suitSymbols = {}, redSuits = {} })
	expectTrue(#out2 == 2 and out2[2].isPlayed == false and out2[2].ghost.Visible == false, "Iron Garnish: the named held card gets a hidden copy")
end })

table.insert(tests, { name = "Play Hand copies: one 5 card play from an 8 card hand creates at most 200 Instances (40 a card)", fn = function()
	if not (io and io.open) then return end
	local FakeGui, Ghosts, CardFace, PlayReport, made = ghostSetup()
	local root, cards, buttons, vp = ghostHand(FakeGui, 8)
	FakeGui.cloneCount = 0
	made.n = 0
	Ghosts.build({ root = root, hand = cards, indices = { 1, 2, 3, 4, 5 }, breakdown = {}, cardButtons = buttons, cardVisualPosition = vp,
		CardFace = CardFace, PlayReport = PlayReport, rankNames = {}, suitSymbols = {}, redSuits = {} })
	local total = made.n + FakeGui.cloneCount
	print("  [HandClose] one 5 card play creates " .. total .. " Instances")
	expectTrue(total <= 200, "a 5 card play created " .. total .. " Instances (limit 200)")
	expectTrue(total <= require(ENGINE.HandClose).MAX_INSTANCES, "within the engine's published bound")
	-- the old pass also copied the 3 held cards and cloned each old CardFace before destroying it (about 330 for this hand)
	FakeGui.cloneCount = 0; made.n = 0
	local per = total / 5
	expectTrue(per < 40, "per card cost stays under 40, was " .. per)
end })

return tests
