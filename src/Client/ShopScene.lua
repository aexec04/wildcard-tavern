--[[
	Client/ShopScene.lua
	The Peddler's Wagon dressing for the Counter (Shop overlay). Look only: no rules, prices or remotes.
	  * warm vignette strips and a wooden counter strip across the lower third (behind the offers, ZIndex 5);
	  * a hanging rail with ropes that sway slightly;
	  * NO shopkeeper: the painted innkeeper (Marlo) was taken out of the Shop (ThemeScenes.KEEPER_ENABLED = false). Nothing here draws a
	    character, poses, blinks or banter. The one message plate (ShopNote, a plain parchment plate, no tail, no character) carries the
	    lines a player needs: the first-shop hint and the haggle result (sayText);
	  * at most 12 ambient objects (dust motes and a candle glow), all off in calm mode;
	  * reactions: onBuy (a Patron token flies to the sidebar), onReroll (rail shake), onCantAfford (rope wobble, no red flashing).
	Loops only run while the shop frame is visible. Everything is destroyed with the frame.

	ShopScene.new({ shopFrame, getState }) -> { sayText, onBuy, onReroll, onCantAfford, railShake, handOver, placeBubble }
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ShopScene = {}

local Engine = game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine")
local MAX_AMBIENT = 12

local INK = Color3.fromRGB(60, 40, 22)
local PARCHMENT = Color3.fromRGB(235, 215, 170)

local function ClientSettingsFast()
	return require(script.Parent.ClientSettings).get("animSpeed") == "fast"
end

local function tween(obj, props, t, style, dir)
	if obj and obj.Parent then
		TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props):Play()
	end
end

function ShopScene.new(deps)
	local shopFrame = deps.shopFrame
	local getState = deps.getState
	local ClientSettings = require(script.Parent.ClientSettings)
	local Cue = require(script.Parent.Cue)
	local HandoverRules = require(Engine:WaitForChild("ShopHandover"))
	local Acts = require(Engine:WaitForChild("ShopkeeperActs")) -- only BUBBLE_SECONDS (how long a note stays) is read
	local self = {}
	local rng = Random.new()
	local visits = 0
	local seenBefore = false

	local function calm()
		return ClientSettings.get("reduceShake") == true
	end

	local scene = Instance.new("Frame")
	scene.Name = "ShopScenery"
	scene.Size = UDim2.fromScale(1, 1)
	scene.BackgroundTransparency = 1
	scene.Active = false
	scene.ZIndex = 5
	scene.ClipsDescendants = true
	scene.Parent = shopFrame

	-- Warm vignette: one smooth gradient frame per edge (the painted backdrop brings its own).
	local painted = deps.backdrop ~= nil
	if not deps.backdrop then
		local edge = { strength = 0.5, extent = 0.08 }
		require(script.Parent.SmoothVignette).build(scene, {
			name = "Vignette", zIndex = 5, color = Color3.fromRGB(30, 18, 8), top = edge, left = edge, right = edge,
		})
	end

	-- Counter strip across the lower third: dark plank with a lighter lip on top.
	local counter = Instance.new("Frame")
	counter.Name = "CounterStrip"
	counter.AnchorPoint = Vector2.new(0, 1)
	counter.Position = UDim2.new(0, 0, 1, -58)
	counter.Size = UDim2.new(1, 0, 0, 56)
	counter.BackgroundColor3 = Color3.fromRGB(86, 56, 30)
	counter.BackgroundTransparency = 0.25
	counter.BorderSizePixel = 0
	counter.Active = false
	counter.ZIndex = 5
	counter.Parent = scene
	pcall(function() -- painted counter strip once shop_counter has a resolved Image id (flat plank colour until then)
		local ContentArt = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("ContentArt"))
		local id = ContentArt.getImageId("shop", "shop_counter")
		if id then
			local img = Instance.new("ImageLabel")
			img.Name = "CounterArt"
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.Image = id
			img.ScaleType = Enum.ScaleType.Crop
			img.Active = false
			img.ZIndex = 5
			img.Parent = counter
		end
	end)
	local lip = Instance.new("Frame")
	lip.Name = "CounterLip"
	lip.Size = UDim2.new(1, 0, 0, 5)
	lip.BackgroundColor3 = Color3.fromRGB(176, 128, 70)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.ZIndex = 5
	lip.Parent = counter

	-- Hanging rail near the top of the offer area, with ropes that sway.
	local rail = Instance.new("Frame")
	rail.Name = "Rail"
	rail.Position = UDim2.new(0, 24, 0, 78)
	rail.Size = UDim2.new(1, -48, 0, 6)
	rail.BackgroundColor3 = Color3.fromRGB(120, 80, 42)
	rail.BorderSizePixel = 0
	rail.Active = false
	rail.ZIndex = 5
	rail.Parent = scene
	local ropes = {}
	for i = 1, 5 do
		local rope = Instance.new("Frame")
		rope.Name = "Rope" .. i
		rope.AnchorPoint = Vector2.new(0.5, 0)
		rope.Position = UDim2.new((i - 0.5) / 5, 0, 1, 0)
		rope.Size = UDim2.fromOffset(3, 22)
		rope.BackgroundColor3 = Color3.fromRGB(190, 160, 110)
		rope.BorderSizePixel = 0
		rope.Active = false
		rope.ZIndex = 5
		rope.Parent = rail
		ropes[#ropes + 1] = rope
	end


	-- The painted backdrop brings its own counter and rail: the flat dressing is not drawn.
	if painted then
		counter.Visible = false
		rail.Visible = false
	end

	-- The message plate: plain parchment, no tail, no character. Text only appears through sayText.
	local bubble = Instance.new("TextLabel")
	bubble.Name = "ShopNote"
	bubble.AnchorPoint = Vector2.new(1, 1)
	bubble.Position = UDim2.new(1, -16, 1, -194)
	bubble.Size = UDim2.fromOffset(200, 54)
	bubble.BackgroundColor3 = PARCHMENT
	bubble.BackgroundTransparency = 1
	bubble.Font = Enum.Font.GothamBold
	bubble.TextSize = 16
	bubble.TextColor3 = INK
	bubble.TextWrapped = true
	bubble.MaxVisibleGraphemes = -1
	bubble.TextTransparency = 1
	bubble.TextStrokeTransparency = 1
	bubble.Text = ""
	bubble.Active = false
	bubble.ZIndex = 9
	bubble.Visible = false
	bubble.Parent = shopFrame
	do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = bubble
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(110, 76, 40)
		s.Thickness = 1.5
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = bubble
		local p = Instance.new("UIPadding")
		p.PaddingLeft = UDim.new(0, 8)
		p.PaddingRight = UDim.new(0, 8)
		p.Parent = bubble
	end

	local bubbleToken = 0
	-- Whoever sets Visible (for example the pack panel restoring hidden Counter pieces) cannot show a spent note:
	-- no text or a faded text means the bare stroke would show as an empty outlined box.
	local function hideIfSpent()
		if bubble.Visible and (bubble.Text == "" or bubble.TextTransparency >= 1) then
			bubble.Visible = false
		end
		-- the painted plate under the note can never outlive it
		local paint = bubble.Parent and bubble.Parent:FindFirstChild("ShopNotePaint")
		if paint and paint:IsA("GuiObject") and paint.Visible and not bubble.Visible then
			paint.Visible = false
		end
	end
	bubble:GetPropertyChangedSignal("Visible"):Connect(hideIfSpent)

	-- Show a note (the first-shop hint, the haggle result). One note at a time. Calm mode: it fades with no tween (set at once).
	local function show(text, seconds)
		bubbleToken += 1
		local token = bubbleToken
		-- the pack screen has its own hint line: the note stays away while it is open
		local pack = shopFrame:FindFirstChild("PackPanel")
		if pack and pack:IsA("GuiObject") and pack.Visible then text = "" end
		bubble.Text = text or ""
		bubble.Visible = (text or "") ~= "" -- an empty note would show as a bare outline
		bubble.BackgroundTransparency = 0.05
		bubble.TextTransparency = 0
		local edge = bubble:FindFirstChildOfClass("UIStroke")
		if edge then edge.Transparency = 0 end
		task.delay(seconds or Acts.BUBBLE_SECONDS, function()
			if token ~= bubbleToken or not bubble.Parent then
				return
			end
			if calm() then
				bubble.Visible = false
				return
			end
			tween(bubble, { BackgroundTransparency = 1, TextTransparency = 1 }, 0.35)
			if edge then tween(edge, { Transparency = 1 }, 0.35) end -- the outline fades with the plate (it stayed on as an empty box)
			task.delay(0.4, function()
				if token == bubbleToken and bubble.Parent then
					bubble.Visible = false
				end
			end)
		end)
	end

	-- Counter v2: park the note under the tabs, above the offers (rect from Engine/ShopSceneLayout.rects).
	function self.placeBubble(r)
		if not painted or not r.bubble then return end
		bubble.AnchorPoint = Vector2.new(0, 0)
		bubble.Position = UDim2.fromOffset(r.bubble.x, r.bubble.y)
		bubble.Size = UDim2.fromOffset(r.bubble.w, r.bubble.h)
		-- the painted parchment plate (flat plate stays if the picture fails); no tail: nobody is speaking
		if not bubble:GetAttribute("NotePlate") then
			bubble:SetAttribute("NotePlate", true)
			local ShopPaint = require(script.Parent.ShopPaint)
			ShopPaint.plate(bubble, "bubble")
			local pad = bubble:FindFirstChildOfClass("UIPadding")
			if pad then pad.PaddingLeft = UDim.new(0, 16); pad.PaddingRight = UDim.new(0, 16) end
		end
	end

	-- A fixed line (the first-shop hint, the haggle result).
	function self.sayText(text, seconds)
		show(text, seconds)
	end

	-- The bought card (a copy of its shelf slot, found under the pointer) slides 0.35 s toward its owner (Engine/ShopHandover).
	-- Calm mode and Fast speed: no copy, no motion.
	-- rows = { patronRow, packRow } (the two card rows); kind = "patron" or "pack".
	function self.handOver(kind, rows)
		if calm() or ClientSettingsFast() then return end
		pcall(function()
			local origin = shopFrame.AbsolutePosition
			local mouse = UserInputService:GetMouseLocation()
			local slots, byRect = {}, {}
			for _, row in ipairs(rows or {}) do
				if row and row.Parent then
					for _, slot in ipairs(row:GetChildren()) do
						if slot:IsA("Frame") and slot.Name ~= "SoldSpot" and slot.AbsoluteSize.X > 0 then
							local rc = { x = slot.AbsolutePosition.X - origin.X, y = slot.AbsolutePosition.Y - origin.Y, w = slot.AbsoluteSize.X, h = slot.AbsoluteSize.Y }
							slots[#slots + 1] = rc
							byRect[rc] = slot
						end
					end
				end
			end
			local from = HandoverRules.pick(slots, mouse.X - origin.X, mouse.Y - origin.Y)
			local slot = from and byRect[from]
			local plan = slot and HandoverRules.plan(kind, false, false, from, { w = shopFrame.AbsoluteSize.X, h = shopFrame.AbsoluteSize.Y })
			if not plan then return end
			local holder = Instance.new("Frame")
			holder.Name = "HandOverCard"
			holder.BackgroundTransparency = 1
			holder.Size = UDim2.fromScale(1, 1)
			holder.Active = false
			holder.ZIndex = 12
			holder.Parent = shopFrame
			local copy = slot:Clone()
			copy.AnchorPoint = Vector2.new(0.5, 0.5) -- the copy shrinks about its middle: a UIScale scales every part of the card
			copy.Position = UDim2.fromOffset(plan.from.x + plan.from.w / 2, plan.from.y + plan.from.h / 2)
			copy.Size = UDim2.fromOffset(plan.from.w, plan.from.h)
			copy.Active = false
			copy.Parent = holder
			local shrink = Instance.new("UIScale")
			shrink.Parent = copy
			tween(copy, { Position = UDim2.fromOffset(plan.to.x + plan.to.w / 2, plan.to.y + plan.to.h / 2) }, plan.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(shrink, { Scale = plan.to.w / plan.from.w }, plan.duration, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(plan.duration + 0.02, function() holder:Destroy() end)
		end)
	end

	-- A small gold Patron token flies from the click toward the sidebar Patron slots on the left (look only; skipped on
	-- Fast speed and in calm mode).
	function self.flyToken()
		if not painted or calm() or ClientSettingsFast() then return end
		pcall(function()
			local mouse = UserInputService:GetMouseLocation()
			local origin = shopFrame.AbsolutePosition
			local token = Instance.new("Frame")
			token.Name = "PatronToken"
			token.AnchorPoint = Vector2.new(0.5, 0.5)
			token.Size = UDim2.fromOffset(28, 28)
			token.BackgroundColor3 = Color3.fromRGB(246, 208, 96)
			token.BorderSizePixel = 0
			token.Active = false
			token.ZIndex = 10
			token.Position = UDim2.fromOffset(mouse.X - origin.X, mouse.Y - origin.Y - 36)
			token.Parent = shopFrame
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = token
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromRGB(150, 100, 30)
			s.Thickness = 2
			s.Parent = token
			tween(token, { Position = UDim2.fromOffset(-math.floor(origin.X * 0.5), 160), BackgroundTransparency = 0.6 }, 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.6, function() token:Destroy() end)
		end)
	end

	function self.railShake()
		if calm() or not rail.Parent then
			return
		end
		task.spawn(function()
			for _, angle in ipairs({ -1.2, 1.2, -0.8, 0.8, 0 }) do
				if not rail.Parent then
					return
				end
				tween(scene, { Rotation = angle }, 0.05)
				task.wait(0.05)
			end
		end)
	end

	-- Purchases: the sale cue and (for a Patron) a token to the sidebar. No coin to a keeper, no line.
	function self.onBuy(event)
		Cue.play("shop_buy")
		if event == "buyPatron" then self.flyToken() end
	end

	function self.onReroll()
		Cue.play("shop_reroll")
		self.railShake()
	end

	-- Never red flashing: the rail ropes give a small wobble (Calm mode: none).
	function self.onCantAfford()
		Cue.play("shop_cant")
		if not calm() then
			for _, rope in ipairs(ropes) do
				rope.Rotation = 0
				tween(rope, { Rotation = 4 }, 0.08)
				task.delay(0.1, function()
					tween(rope, { Rotation = 0 }, 0.2, Enum.EasingStyle.Back)
				end)
			end
		end
	end

	-- Ambient loops (only while visible): rope sway, dust motes, candle glow.
	local glow = Instance.new("Frame")
	glow.Name = "CandleGlow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.new(0.5, 0, 1, -66)
	glow.Size = UDim2.fromOffset(360, 36)
	glow.BackgroundColor3 = Color3.fromRGB(255, 190, 90)
	glow.BackgroundTransparency = 0.88
	glow.BorderSizePixel = 0
	glow.Active = false
	glow.ZIndex = 5
	glow.Parent = scene
	do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = glow
	end

	local motes = {}
	local function spawnMote()
		if #motes >= MAX_AMBIENT - 1 then
			return
		end
		local mote = Instance.new("Frame")
		mote.Name = "DustMote"
		local size = rng:NextInteger(3, 5)
		mote.Size = UDim2.fromOffset(size, size)
		mote.Position = UDim2.new(rng:NextNumber(0.05, 0.95), 0, rng:NextNumber(0.4, 0.8), 0)
		mote.BackgroundColor3 = Color3.fromRGB(255, 230, 170)
		mote.BackgroundTransparency = 0.7
		mote.BorderSizePixel = 0
		mote.Active = false
		mote.ZIndex = 5
		mote.Parent = scene
		do
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = mote
		end
		motes[#motes + 1] = mote
		local life = rng:NextNumber(5, 8)
		tween(mote, { Position = mote.Position + UDim2.new(0.03, 0, -0.12, 0), BackgroundTransparency = 1 }, life, Enum.EasingStyle.Sine)
		task.delay(life, function()
			local i = table.find(motes, mote)
			if i then
				table.remove(motes, i)
			end
			mote:Destroy()
		end)
	end

	local running = false
	local function loop()
		if running then
			return
		end
		running = true
		task.spawn(function()
			local t = 0
			local nextMote = 0
			while shopFrame.Parent and shopFrame.Visible do
				local dt = task.wait(0.1)
				t += dt
				if not calm() then
					for i, rope in ipairs(ropes) do
						rope.Rotation = math.sin(t * 1.3 + i) * 2
					end
					glow.BackgroundTransparency = 0.86 + math.sin(t * 5.3) * 0.03 + math.sin(t * 2.1) * 0.02
					nextMote -= dt
					if nextMote <= 0 then
						nextMote = rng:NextNumber(0.7, 1.4)
						spawnMote()
					end
				end
			end
			running = false
		end)
	end

	shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if shopFrame.Visible then
			visits += 1
			seenBefore = true
			Cue.play("shop_enter")
			loop()
		else
			bubbleToken += 1
			bubble.Visible = false
			for _, mote in ipairs(motes) do
				mote:Destroy()
			end
			motes = {}
		end
	end)
	if shopFrame.Visible then
		loop()
	end

	return self
end

return ShopScene
