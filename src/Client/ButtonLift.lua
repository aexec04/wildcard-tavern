--[[
	Client/ButtonLift.lua
	The one hover, press and focus feel of every painted button (rules in Engine/ButtonLiftRules): the WHOLE button lifts together,
	painted frame and label, 1.06 and 3 px up over 0.08 s (Engine/GameSpeed), dips to 0.96 on press and returns on release.
	A silhouette glow shows with it: a second copy of the button's own painted picture (same image, slice and crop), warm gold,
	drawn just behind the frame and a little larger, so it reads as a glowing rim that follows the real shape (pointed ends and
	scrollwork included). There is no rectangle highlight. Calm mode (Reduce motion) applies everything instantly with no tween.

	attach(host, opts) -> handle   host = the button; opts.frame = the painted picture (an ImageLabel, or a function returning it:
	                               a painted frame is a SIBLING of its plate (TavernKit.painted) or a child (PlayPlates PlatePaint)).
	                               A second attach returns the same handle and re-reads the frame.
	handle.setHover(on) setPressed(on) setFocus(on)  state (the mouse, touch and selection events call these)
	handle.refresh()                                  re-read the frame (a new picture after a Card Set change)
	handle.scale (UIScale on the host)  handle.frameScale() (UIScale on a sibling frame)  handle.glow() (the glow ImageLabel or nil)

	The host's Size and Position at rest are never changed, so the layout slot is untouched. Touch: hover never sticks (cleared when
	the finger lifts). ZIndex is raised by 1 while lit and restored after.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ButtonLiftRules"))

local M = {}
local handles = setmetatable({}, { __mode = "k" })

local COPY = { "Image", "ScaleType", "SliceCenter", "SliceScale", "ImageRectOffset", "ImageRectSize" }

local function settings()
	local ok, CS = pcall(function() return require(script.Parent.ClientSettings) end)
	if not ok or type(CS) ~= "table" then return false, false end
	local okC, calm = pcall(CS.get, "reduceShake")
	local okF, speed = pcall(CS.get, "animSpeed")
	return okC and calm == true, okF and speed == "fast"
end

local function ease(inst, props, seconds)
	if seconds <= 0 then
		for k, v in pairs(props) do inst[k] = v end
		return
	end
	TweenService:Create(inst, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function scaleOn(inst, names)
	for _, n in ipairs(names) do
		local s = inst:FindFirstChild(n)
		if s and s:IsA("UIScale") then return s end
	end
	local s = Instance.new("UIScale")
	s.Name = names[1]
	s.Scale = 1
	s.Parent = inst
	return s
end

function M.attach(host, opts)
	opts = opts or {}
	local existing = handles[host]
	if existing then
		if opts.frame ~= nil then existing.setFrameSource(opts.frame) end
		existing.refresh()
		return existing
	end
	local self = { hover = false, pressed = false, focus = false }
	handles[host] = self
	host:SetAttribute("LiftHooked", true)
	-- reuse the button's own press scale when one exists (two UIScales on a button would fight)
	local scale = scaleOn(host, { "LiftScale", "FXScale", "PressScale" })
	self.scale = scale

	local source = opts.frame
	local bound, frameScale, glow, glowScale
	local conns = {}
	local baseZ, restPos, lifted, token = nil, nil, false, 0

	local function resolve()
		local f = source
		if type(f) == "function" then f = f() end
		if f and f.Parent and f:IsA("ImageLabel") then return f end
		return nil
	end
	local function syncGlow()
		if not (bound and glow) then return end
		for _, k in ipairs(COPY) do glow[k] = bound[k] end
		glow.ZIndex = bound.ZIndex - 1
	end
	local function bind()
		local f = resolve()
		if f == bound then return f end
		for _, c in ipairs(conns) do c:Disconnect() end
		conns = {}
		bound, frameScale, glow, glowScale = f, nil, nil, nil
		if not f then return nil end
		if f.Parent ~= host then frameScale = scaleOn(f, { "LiftScale" }) end -- a sibling frame scales with the button
		glow = f:FindFirstChild("SilhouetteGlow")
		if not glow then
			glow = Instance.new("ImageLabel")
			glow.Name = "SilhouetteGlow"
			glow.BackgroundTransparency = 1
			glow.BorderSizePixel = 0
			glow.Active = false
			glow.AnchorPoint = Vector2.new(0.5, 0.5)
			glow.Position = UDim2.fromScale(0.5, 0.5)
			glow.Size = UDim2.fromScale(1, 1)
			glow.ImageColor3 = Color3.fromRGB(Rules.GLOW_COLOR[1], Rules.GLOW_COLOR[2], Rules.GLOW_COLOR[3])
			glow.ImageTransparency = 1
			glow.Visible = false
			glow.Parent = f
		end
		glowScale = glow:FindFirstChild("GlowScale")
		if not glowScale then
			glowScale = Instance.new("UIScale")
			glowScale.Name = "GlowScale"
			glowScale.Scale = Rules.GLOW_SCALE
			glowScale.Parent = glow
		end
		syncGlow()
		for _, k in ipairs(COPY) do conns[#conns + 1] = f:GetPropertyChangedSignal(k):Connect(syncGlow) end
		conns[#conns + 1] = f:GetPropertyChangedSignal("ZIndex"):Connect(syncGlow)
		return f
	end

	local function apply(instant)
		local calm, fast = settings()
		local p = Rules.plan(self.hover, self.pressed, self.focus, calm, fast)
		local secs = instant and 0 or p.seconds
		bind()
		if p.raise == 1 and baseZ == nil then
			baseZ = host.ZIndex
			host.ZIndex = baseZ + 1
		elseif p.raise == 0 and baseZ ~= nil then
			host.ZIndex = baseZ
			baseZ = nil
		end
		ease(scale, { Scale = p.scale }, secs)
		if frameScale then ease(frameScale, { Scale = p.scale }, secs) end
		-- the rise: the host moves (a sibling frame follows its Position); the rest spot is read when the lift starts
		token = token + 1
		if p.lift ~= 0 then
			if not lifted then restPos = host.Position end
			lifted = true
			if restPos then ease(host, { Position = restPos - UDim2.fromOffset(0, p.lift) }, secs) end
		elseif lifted then
			lifted = false
			if restPos then ease(host, { Position = restPos }, secs) end
			local mine = token
			if secs <= 0 then restPos = nil else
				task.delay(secs + 0.02, function() if token == mine and not lifted then restPos = nil end end)
			end
		end
		if glow then
			if p.glow then
				glow.Visible = true
				ease(glow, { ImageTransparency = p.glowT }, secs)
			else
				ease(glow, { ImageTransparency = 1 }, secs)
				if secs <= 0 then glow.Visible = false else
					local g = glow
					task.delay(secs + 0.02, function() if not (self.hover or self.pressed or self.focus) then g.Visible = false end end)
				end
			end
		end
	end

	function self.setHover(on) self.hover = on == true; if not on then self.pressed = false end apply() end
	function self.setPressed(on) self.pressed = on == true; apply() end
	function self.setFocus(on) self.focus = on == true; apply() end
	function self.setFrameSource(f) source = f end
	function self.refresh() bind(); apply(true) end
	function self.frameScale() return frameScale end
	function self.glow() return glow end
	function self.state() return self.hover, self.pressed, self.focus end

	local function touchEnded()
		local ok, last = pcall(function() return UserInputService:GetLastInputType() end)
		return ok and last == Enum.UserInputType.Touch
	end
	host.MouseEnter:Connect(function() self.setHover(true) end)
	host.MouseLeave:Connect(function() self.setHover(false) end)
	host.MouseButton1Down:Connect(function() self.setPressed(true) end)
	host.MouseButton1Up:Connect(function()
		self.pressed = false
		if touchEnded() then self.hover = false end -- a finger leaves no hover behind
		apply()
	end)
	host.InputEnded:Connect(function(input)
		if input and input.UserInputType == Enum.UserInputType.Touch then
			self.hover, self.pressed = false, false
			apply()
		end
	end)
	if host.SelectionGained then host.SelectionGained:Connect(function() self.setFocus(true) end) end
	if host.SelectionLost then host.SelectionLost:Connect(function() self.setFocus(false) end) end
	host:GetPropertyChangedSignal("Visible"):Connect(function()
		if not host.Visible then self.hover, self.pressed, self.focus = false, false, false apply(true) end
	end)
	function self.destroy()
		for _, c in ipairs(conns) do c:Disconnect() end
		handles[host] = nil
		host:SetAttribute("LiftHooked", nil)
	end
	bind()
	return self
end

return M
