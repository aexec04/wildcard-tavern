--[[
	Client/ScoreSnapFX.lua
	The juice of playing a hand (numbers and tests in Engine/ScoreSnap): the scoring card pop and wiggle, the "+11" that floats up from it,
	the Chips x Mult count up and bump, the xmult ring, sparks and short shake, the total's slam with a gold flash and a tier scaled shake,
	and a confetti burst on a huge hand. Presentation only, nothing here reads or changes a score.

	Cheap on purpose: a few reused float labels, ONE ring and ONE pool of at most 24 spark frames (built the first time they are needed,
	moved by one FxLoop job), no per card instances. Calm mode and Reduce motion (ClientSettings reduceShake): no tween, no spark, no
	shake; the numbers are set at once and a float label just stands still for a beat and goes.

	init(deps)                      deps = { root, screenShake, tweenTo }, once, from ScorePopup
	bind(boxes)                     boxes = { chipsLabel, multLabel, chipsScale, multScale, fmt } the old Chips x Mult readout (Gameplay v1)
	pop(entry)                      a scoring card's ghost pops to 1.2 and wiggles 4 degrees, 0.18 s; false when nothing moved (Calm mode)
	float(pos, text, color)         a label rises from pos (a UDim2 offset in root pixels)
	boxes(kind, amount, oldC, oldM, newC, newM)   count the readout up to the new numbers, bump the box that gained, flash a Mult gain
	punch(amount, pos, color)       xmult: ring, sparks, a 2 to 4 px shake for 0.15 s
	slam(scoreNum, scale, plan, origin)   the total lands (plan from Engine/ScoreSnap.finalPlan); origin is the frame the confetti starts in
	burst(origin, n, colors)        a small pooled burst of sparks from the centre of a frame
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ScoreSnap"))
local ClientSettings = require(script.Parent.ClientSettings)
local FxLoop = require(script.Parent.FxLoop)

local M = {}
M.rules = Rules

local GOLD, DARK, CREAM = Color3.fromRGB(246, 196, 70), Color3.fromRGB(34, 22, 12), Color3.fromRGB(250, 240, 220)
local CHIP_HEX, MULT_HEX, HOT_HEX = "#78B4FF", "#FF7878", "#FFF2C8"
local CONFETTI = { Color3.fromRGB(246, 196, 70), Color3.fromRGB(240, 120, 80), Color3.fromRGB(250, 240, 220), Color3.fromRGB(170, 230, 150), Color3.fromRGB(200, 130, 255) }
local Z = 90

local env = { root = nil, shake = nil }
local boxesBound = nil
local floats, floatNext = {}, 0 -- reused labels, { label, token }
local ring -- one reused ring { frame, stroke, token }
local sparks, sparkLive = {}, false -- the pool: { f, x, y, vx, vy, age, life, g, on }
local count = { token = 0, finish = nil } -- the readout count up in flight
local bumpToken, capBase = 0, nil

function M.init(deps)
	env.root = deps.root
	env.shake = deps.screenShake
	env.tween = deps.tweenTo
end

function M.bind(b) boxesBound = b end

local function calm() return ClientSettings.get("reduceShake") == true end
M.calm = calm

local function tw(inst, props, dur, style, dir)
	local t = TweenService:Create(inst, TweenInfo.new(dur, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

local function rootOf() return env.root and env.root.Parent and env.root or nil end

-- ===== scoring card pop =====
local wiggleSide = 1
function M.pop(entry)
	local plan = Rules.popPlan(calm())
	if not plan or not entry or not entry.scale or not entry.ghost or not entry.ghost.Parent then return false end
	local ghost, sc = entry.ghost, entry.scale
	if entry.snapRot == nil then entry.snapRot = ghost.Rotation end
	local base = entry.snapRot
	wiggleSide = -wiggleSide
	tw(sc, { Scale = plan.peak }, plan.up, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	tw(ghost, { Rotation = base + wiggleSide * plan.wiggle }, plan.up, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(plan.up, function()
		if ghost.Parent then
			tw(sc, { Scale = 1 }, plan.settle, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			tw(ghost, { Rotation = base }, plan.settle, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		end
	end)
	return true
end

-- ===== floating label ("+11", "+4 Mult", "x1.5") =====
local function floatLabel()
	floatNext = floatNext % 4 + 1
	local slot = floats[floatNext]
	if slot and slot.label.Parent then return slot end
	local l = Instance.new("TextLabel")
	l.Name = "ScoreFloat"
	l.Active = false
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromOffset(160, 34)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = Rules.TABLE.float.size
	l.TextStrokeColor3 = DARK
	l.TextStrokeTransparency = 0
	l.ZIndex = Z
	l.Visible = false
	l.Parent = rootOf()
	slot = { label = l, token = 0 }
	floats[floatNext] = slot
	return slot
end

function M.float(pos, text, color, drift) -- drift: px the label travels, negative rises (default), positive sinks
	if not rootOf() or not pos then return end
	local slot = floatLabel()
	local l = slot.label
	local F = Rules.TABLE.float
	slot.token = slot.token + 1
	local my = slot.token
	l.Text = text
	l.TextColor3 = color or CREAM
	l.TextTransparency = 0
	l.TextStrokeTransparency = 0
	l.Visible = true
	if calm() then -- stands still above the source for a beat, then goes: no tween
		l.Position = UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + (drift or -F.rise) * 0.5)
		task.delay(0.6, function() if slot.token == my then l.Visible = false end end)
		return
	end
	l.Position = pos
	tw(l, { Position = UDim2.new(pos.X.Scale, pos.X.Offset, pos.Y.Scale, pos.Y.Offset + (drift or -F.rise)) }, F.dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(F.dur * 0.5, function()
		if slot.token == my then tw(l, { TextTransparency = 1, TextStrokeTransparency = 1 }, F.dur * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In) end
	end)
	task.delay(F.dur + 0.05, function() if slot.token == my then l.Visible = false end end)
end

-- ===== Chips x Mult readout: count up and bump =====
local function write(c, m, hot)
	local b = boxesBound
	if b and b.chipsLabel and b.chipsLabel.Parent then
		b.chipsLabel.Text = c
		b.multLabel.Text = m
	end
	pcall(function()
		local cap = require(script.Parent.Gameplay2).scoringLive(c, m, hot)
		count.caption = cap
	end)
end

local function bumpCaption(plan)
	local cap = count.caption
	if not (cap and cap.Parent and cap.Visible) then return end
	bumpToken = bumpToken + 1
	local my = bumpToken
	if not capBase then capBase = cap.TextSize end
	local base = capBase
	tw(cap, { TextSize = math.floor(base * plan.peak + 0.5) }, plan.up, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(plan.up, function()
		if bumpToken == my and cap.Parent then
			tw(cap, { TextSize = base }, plan.settle, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		end
	end)
	task.delay(plan.up + plan.settle + 0.05, function() if bumpToken == my then capBase = nil end end)
end

function M.cancel()
	count.token = count.token + 1
	count.finish = nil
end

-- the hand's real final numbers (already formatted): a count up in flight lands first, then these are written
function M.final(chipsText, multText)
	if count.finish then count.finish(); count.finish = nil end
	count.token = count.token + 1
	write(chipsText, multText, nil)
end

function M.boxes(kind, amount, oldC, oldM, newC, newM, dur)
	local fmt = boxesBound and boxesBound.fmt or tostring
	if count.finish then count.finish(); count.finish = nil end -- a count still running lands first
	count.token = count.token + 1
	local plan = Rules.bumpPlan(kind, amount, calm())
	local hot = (kind == "chips" and "chips") or ((kind == "mult" or kind == "xmult") and "mult") or nil
	if not plan or not hot or (oldC == newC and oldM == newM) then
		write(fmt(newC), fmt(newM), nil)
		return
	end
	local b = boxesBound
	local scaleObj = b and (hot == "chips" and b.chipsScale or b.multScale)
	if scaleObj and scaleObj.Parent then
		tw(scaleObj, { Scale = plan.peak }, plan.up, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(plan.up, function() if scaleObj.Parent then tw(scaleObj, { Scale = 1 }, plan.settle, Enum.EasingStyle.Back, Enum.EasingDirection.Out) end end)
	end
	if plan.flash and b and b.multLabel and b.multLabel.Parent then
		local was = b.multLabel:GetAttribute("SnapInk") or b.multLabel.TextColor3
		b.multLabel:SetAttribute("SnapInk", was)
		b.multLabel.TextColor3 = Color3.fromRGB(255, 244, 214)
		tw(b.multLabel, { TextColor3 = was }, 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	local fromV, toV = (hot == "chips") and oldC or oldM, (hot == "chips") and newC or newM
	local steps = Rules.countSteps(fromV, toV, 5)
	local total = dur or 0.15
	local t0, shown, my = os.clock(), 0, count.token
	local function put(v)
		if hot == "chips" then write(fmt(v), fmt(oldM), hot) else write(fmt(oldC), fmt(v), hot) end
	end
	local function land()
		write(fmt(newC), fmt(newM), nil)
	end
	count.finish = function() if my == count.token then land() end end
	shown = 1
	put(steps[1]) -- the first tick lands with the pop, the rest follow over the beat
	bumpCaption(plan)
	FxLoop.add(function(_, now)
		if my ~= count.token then return true end
		local f = math.min(1, (now - t0) / total)
		local idx = math.max(1, math.ceil(f * #steps))
		if idx ~= shown then shown = idx; put(steps[idx]) end
		if f >= 1 then land(); count.finish = nil; return true end
		return false
	end)
end

-- ===== pooled sparks (xmult burst, confetti, small bursts) =====
local function sparkFrame(i)
	local s = sparks[i]
	if s and s.f.Parent then return s end
	local f = Instance.new("Frame")
	f.Name = "ScoreSpark"
	f.Active = false
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.ZIndex = Z - 1
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(0, 0)
	f.Rotation = 0
	f.Visible = false
	f.Parent = rootOf()
	s = { f = f, on = false }
	sparks[i] = s
	return s
end

local function runSparks()
	if sparkLive then return end
	sparkLive = true
	FxLoop.add(function(dt)
		local any = false
		for i = 1, Rules.MAX_PARTS do
			local s = sparks[i]
			if s and s.on then
				s.age = s.age + dt
				if s.age >= s.life or not s.f.Parent then
					s.on = false
					s.f.Visible = false
				else
					s.vy = s.vy + s.g * dt
					s.x = s.x + s.vx * dt
					s.y = s.y + s.vy * dt
					s.f.Position = UDim2.fromOffset(s.x, s.y)
					s.f.Rotation = s.f.Rotation + s.spin * dt
					local left = 1 - s.age / s.life
					s.f.BackgroundTransparency = left > 0.4 and 0 or 1 - left / 0.4
					any = true
				end
			end
		end
		if not any then sparkLive = false; return true end
		return false
	end)
end

-- hide every spark now (a screen change must never leave a frozen one drawn)
function M.clearSparks()
	for i = 1, Rules.MAX_PARTS do
		local s = sparks[i]
		if s then
			s.on = false
			s.gen = (s.gen or 0) + 1
			if s.f then s.f.Visible = false end
		end
	end
end

local function emit(pos, n, colors, speed, gravity, life, size)
	if calm() or not rootOf() or not pos then return end
	n = math.min(n, Rules.MAX_PARTS)
	for i = 1, n do
		local s = sparkFrame(i)
		local a = (i / n) * math.pi * 2 + (i % 3) * 0.2
		local v = speed * (0.55 + 0.45 * ((i * 7) % 5) / 4)
		s.x, s.y = pos.X.Offset, pos.Y.Offset
		s.vx, s.vy = math.cos(a) * v, math.sin(a) * v - speed * 0.25
		s.g, s.age, s.life = gravity, 0, life * (0.8 + 0.2 * (i % 3) / 2)
		s.spin = ((i % 2 == 0) and 1 or -1) * 240
		s.on = true
		s.f.Size = UDim2.fromOffset(size, size * ((i % 2 == 0) and 1 or 1.6))
		s.f.BackgroundColor3 = colors[(i - 1) % #colors + 1]
		s.f.BackgroundTransparency = 0
		s.f.Position = UDim2.fromOffset(s.x, s.y)
		s.f.Visible = true
		s.gen = (s.gen or 0) + 1
		local my = s.gen
		task.delay(life + 0.5, function() -- hard timer: FxLoop pauses under a full screen page, which froze sparks in view
			if s.gen == my then s.on = false; s.f.Visible = false end
		end)
	end
	runSparks()
end

local function centreOf(frame)
	if not (frame and frame.Parent) then return nil end
	return UDim2.fromOffset(frame.AbsolutePosition.X + frame.AbsoluteSize.X / 2, frame.AbsolutePosition.Y + frame.AbsoluteSize.Y / 2)
end

function M.burst(origin, n, colors)
	emit(centreOf(origin), n or 10, colors or { GOLD }, 190, 260, 0.45, 6)
end

-- ===== xmult punch =====
function M.punch(amount, pos, color)
	local plan = Rules.punchPlan(amount, calm())
	if not plan or not rootOf() then return end
	if env.shake then env.shake(env.root, plan.shake, plan.shakeDur) end
	if pos then
		local slot = ring
		if not (slot and slot.f.Parent) then
			local f = Instance.new("Frame")
			f.Name = "ScoreRing"
			f.Active = false
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.BackgroundTransparency = 1
			f.ZIndex = Z - 2
			f.Visible = false
			f.Size = UDim2.fromOffset(0, 0)
			local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = f
			local st = Instance.new("UIStroke"); st.Thickness = 4; st.Parent = f
			f.Parent = rootOf()
			slot = { f = f, st = st, token = 0 }
			ring = slot
		end
		slot.token = slot.token + 1
		local my = slot.token
		slot.f.Position = pos
		slot.f.Size = UDim2.fromOffset(24, 24)
		slot.st.Color = color or GOLD
		slot.st.Transparency = 0.1
		slot.f.Visible = true
		tw(slot.f, { Size = UDim2.fromOffset(150, 150) }, plan.ring, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tw(slot.st, { Transparency = 1 }, plan.ring, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(plan.ring + 0.05, function() if slot.token == my then slot.f.Visible = false end end)
		emit(pos, plan.sparks, { color or GOLD, CREAM }, 210, 240, 0.4, 6)
	end
end

-- ===== the total lands =====
function M.slam(scoreNum, sc, plan, origin)
	if not plan or plan.calm or not scoreNum or not scoreNum.Parent then return end
	if sc then
		sc.Scale = plan.peak
		tw(sc, { Scale = 1 }, plan.settle, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	local st = scoreNum:FindFirstChild("SlamStroke")
	if not st then
		st = Instance.new("UIStroke")
		st.Name = "SlamStroke"
		st.Color = Color3.fromRGB(120, 70, 20)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		st.Enabled = false
		st.Parent = scoreNum
	end
	st.Thickness = plan.stroke
	st.Transparency = 0
	st.Enabled = true
	tw(st, { Thickness = 0, Transparency = 1 }, plan.settle * 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(plan.settle * 2 + 0.05, function() if st.Parent then st.Enabled = false end end)
	local ink = scoreNum:GetAttribute("SnapInk")
	if not ink then ink = scoreNum.TextColor3; scoreNum:SetAttribute("SnapInk", ink) end
	scoreNum.TextColor3 = ink:Lerp(Color3.fromRGB(255, 232, 140), plan.flash)
	tw(scoreNum, { TextColor3 = ink }, 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(0.4, function() if scoreNum.Parent then scoreNum:SetAttribute("SnapInk", nil) end end)
	if env.shake then env.shake(env.root, plan.shake, plan.shakeDur) end
	if plan.parts > 0 then emit(centreOf(origin) or centreOf(scoreNum), plan.parts, CONFETTI, 330, 520, 1.0, 7) end
end

return M
