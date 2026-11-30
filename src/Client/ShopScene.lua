--[[
	Client/ShopScene.lua
	The Peddler's Wagon dressing for the Counter (Shop overlay). Look only: no rules, prices or remotes.
	  * warm vignette strips and a wooden counter strip across the lower third (behind the offers, ZIndex 5);
	  * a hanging rail with ropes that sway slightly;
	  * Marlo the Peddler: painted slot "shop_peddler" (ContentArt category "shop") with a hooded emoji fallback,
	    idle bob, blink every 4 to 7 seconds and a parchment speech bubble (2 lines max) fed by ShopkeeperLines;
	  * at most 12 ambient objects (dust motes and a candle glow), all off in calm mode;
	  * reactions: onBuy (coin arc to Marlo and a nod), onReroll (rail shake), onCantAfford (Marlo line, no red flashing).
	Loops only run while the shop frame is visible. Everything is destroyed with the frame.

	ShopScene.new({ shopFrame, getState }) -> { say, sayText, onBuy, onReroll, onCantAfford, railShake }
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
	local Lines = require(Engine:WaitForChild("ShopkeeperLines"))
	local HandoverRules = require(Engine:WaitForChild("ShopHandover"))
	local Acts = require(Engine:WaitForChild("ShopkeeperActs"))
	local self = {}
	local rng = Random.new()
	local lineCount = 0
	local lastLine = nil
	local visits = 0
	local seenBefore = false

	local function calm()
		return ClientSettings.get("reduceShake") == true
	end

	local scene = Instance.new("Frame")
	scene.Name = "PeddlerScene"
	scene.Size = UDim2.fromScale(1, 1)
	scene.BackgroundTransparency = 1
	scene.Active = false
	scene.ZIndex = 5
	scene.ClipsDescendants = true
	scene.Parent = shopFrame

	-- Warm vignette: one smooth gradient frame per edge (the painted backdrop brings its own).
	local painted = deps.backdrop ~= nil and deps.backdrop.marlo ~= nil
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

	-- Marlo: portrait slot at the right of the counter, above the footer.
	local peddler = Instance.new("Frame")
	peddler.Name = "Peddler"
	peddler.AnchorPoint = Vector2.new(1, 1)
	peddler.Position = UDim2.new(1, -16, 1, -62)
	peddler.Size = UDim2.fromOffset(112, 128)
	peddler.BackgroundColor3 = Color3.fromRGB(58, 38, 22)
	peddler.BackgroundTransparency = 0.2
	peddler.Active = false
	peddler.ZIndex = 7
	peddler.Parent = shopFrame
	do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = peddler
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(222, 182, 104)
		s.Thickness = 2
		s.Parent = peddler
	end
	local emoji = Instance.new("TextLabel")
	emoji.Name = "PeddlerEmoji"
	emoji.Size = UDim2.new(1, 0, 1, -22)
	emoji.BackgroundTransparency = 1
	emoji.Text = "\u{1F9D9}" -- hooded figure fallback until shop_peddler art exists
	emoji.TextSize = 64
	emoji.TextColor3 = Color3.fromRGB(250, 235, 200)
	emoji.TextTransparency = 0
	emoji.TextStrokeTransparency = 1
	emoji.ZIndex = 7
	emoji.Parent = peddler
	pcall(function()
		require(script.Parent.ArtIcon).apply(peddler, "shop", "shop_peddler", emoji, { cornerRadius = 10 })
	end)
	local nameTag = Instance.new("TextLabel")
	nameTag.Name = "PeddlerName"
	nameTag.AnchorPoint = Vector2.new(0, 1)
	nameTag.Position = UDim2.fromScale(0, 1)
	nameTag.Size = UDim2.new(1, 0, 0, 22)
	nameTag.BackgroundTransparency = 1
	nameTag.Text = "Marlo"
	nameTag.Font = Enum.Font.GothamBold
	nameTag.TextSize = 15
	nameTag.TextColor3 = Color3.fromRGB(250, 235, 200)
	nameTag.TextTransparency = 0
	nameTag.TextStrokeTransparency = 0.8
	nameTag.ZIndex = 8
	nameTag.Parent = peddler
	-- A blink overlay (dark lid strip) over the emoji eyes row; harmless over painted art.
	local lid = Instance.new("Frame")
	lid.Name = "Blink"
	lid.Position = UDim2.fromScale(0.3, 0.3)
	lid.Size = UDim2.fromScale(0.4, 0)
	lid.BackgroundColor3 = Color3.fromRGB(58, 38, 22)
	lid.BorderSizePixel = 0
	lid.Active = false
	lid.ZIndex = 8
	lid.Visible = false
	lid.Parent = peddler

	-- Painted Marlo behind the painted counter: the old flat dressing (counter strip, rail, portrait, glow) is not drawn.
	local marlo = deps.backdrop and deps.backdrop.marlo or nil
	if painted then
		counter.Visible = false
		rail.Visible = false
		peddler.Visible = false
	end

	-- Speech bubble (parchment, 2 lines max).
	local bubble = Instance.new("TextLabel")
	bubble.Name = "PeddlerBubble"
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
	-- Whoever sets Visible (for example the pack panel restoring hidden Counter pieces) cannot show a spent bubble:
	-- no text or a faded text means the bare stroke would show as an empty outlined box.
	local function hideIfSpent()
		if bubble.Visible and (bubble.Text == "" or bubble.TextTransparency >= 1) then
			bubble.Visible = false
		end
		-- the painted plate under the bubble can never outlive it
		local paint = bubble.Parent and bubble.Parent:FindFirstChild("PeddlerBubblePaint")
		if paint and paint:IsA("GuiObject") and paint.Visible and not bubble.Visible then
			paint.Visible = false
		end
	end
	bubble:GetPropertyChangedSignal("Visible"):Connect(hideIfSpent)
	local function seedFor(event)
		local st = getState() or {}
		return tostring(st.seed or st.runSeed or 0) .. "|" .. tostring(st.night or 0) .. "|" .. tostring(lineCount) .. event
	end

	-- Marlo says a line for an event (rate limited to one bubble at a time).
	local function show(text, seconds)
		bubbleToken += 1
		local token = bubbleToken
		-- the pack screen covers Marlo, and his plate sat on its "Click an item" line: he says nothing while it is open
		local pack = shopFrame:FindFirstChild("PackPanel")
		if pack and pack:IsA("GuiObject") and pack.Visible then text = "" end
		bubble.Text = text or ""
		bubble.Visible = (text or "") ~= "" -- an empty bubble would show as a bare outline
		bubble.BackgroundTransparency = 0.05
		bubble.TextTransparency = 0
		local edge = bubble:FindFirstChildOfClass("UIStroke")
		if edge then edge.Transparency = 0 end
		if not calm() then
			peddler.Rotation = 0
			tween(peddler, { Rotation = 3 }, 0.1)
			task.delay(0.12, function()
				tween(peddler, { Rotation = 0 }, 0.15)
			end)
		end
		task.delay(seconds or Acts.BUBBLE_SECONDS, function()
			if token ~= bubbleToken or not bubble.Parent then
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

	-- Counter v2: park the speech plate near Marlo's shoulder (rect from Engine/ShopSceneLayout.rects).
	function self.placeBubble(r)
		if not painted or not r.bubble then return end
		bubble.AnchorPoint = Vector2.new(0, 0)
		bubble.Position = UDim2.fromOffset(r.bubble.x, r.bubble.y)
		bubble.Size = UDim2.fromOffset(r.bubble.w, r.bubble.h)
		-- the painted parchment plate with a small tail pointing left at Marlo (flat plate stays if the picture fails)
		if not bubble:FindFirstChild("BubbleTail") then
			for i, d in ipairs({ { 18, Color3.fromRGB(110, 76, 40), 0 }, { 12, PARCHMENT, -1 } }) do
				local t = Instance.new("Frame")
				t.Name = i == 1 and "BubbleTail" or "BubbleTailFill"
				t.AnchorPoint = Vector2.new(0.5, 0.5)
				t.Size = UDim2.fromOffset(d[1], d[1])
				t.Position = UDim2.new(0, d[3], 0.5, 0)
				t.Rotation = 45
				t.BackgroundColor3 = d[2]
				t.BorderSizePixel = 0
				t.Active = false
				t.ZIndex = bubble.ZIndex - 1 -- under the painted plate: only the outer half shows
				t.Parent = bubble
			end
			local ShopPaint = require(script.Parent.ShopPaint)
			ShopPaint.plate(bubble, "bubble")
			local pad = bubble:FindFirstChildOfClass("UIPadding")
			if pad then pad.PaddingLeft = UDim.new(0, 16); pad.PaddingRight = UDim.new(0, 16) end
		end
	end

	-- Marlo's small reactions: rotation only, never flashing or red; skipped in calm mode.
	local function marloMove(angles, step)
		if not marlo or calm() then return end
		task.spawn(function()
			for _, angle in ipairs(angles) do
				if not marlo.Parent then return end
				tween(marlo, { Rotation = angle }, step)
				task.wait(step)
			end
		end)
	end

	-- Marlo as a character (Engine/ShopkeeperActs): poses are picture swaps plus a stepped rotation and scale on his painted piece,
	-- advanced every frame (never a tween), so Calm mode and Reduce motion get the end state at once (a held picture, no motion).
	local RunService = game:GetService("RunService")
	local poseName, poseT, poseHold = "idle", 0, 0
	local lookPose, lookDeg = "lookCentre", 0
	local lastIdle, idleCount, nextIdle, glance = nil, 0, 5, 0
	local steady = 0
	local stepConn
	local function currentIds()
		local b = deps.backdrop
		return { idle = b and b.marloId, wave = b and b.marloWaveId }
	end
	local function extraArt(key)
		local okA, id = pcall(function() return require(Engine:WaitForChild("ContentArt")).getImageId("shop_scene", key) end)
		local b = deps.backdrop
		-- extra pieces are drawn for the plain keeper only: a Card Set with its own keeper keeps its own two pictures
		if okA and id and b and b.marloId and b.defaultKeeperId and b.marloId == b.defaultKeeperId then return id end
		return nil
	end
	local function scaleObj()
		if not marlo then return nil end
		local sc = marlo:FindFirstChildOfClass("UIScale")
		if not sc then sc = Instance.new("UIScale"); sc.Parent = marlo end
		return sc
	end
	function self.setPose(pose)
		if not marlo or not marlo.Parent then return end
		poseName, poseT = pose, 0
		local id, own = Acts.artFor(pose, currentIds(), extraArt)
		if id and pose ~= "idle" and (own or Acts.WAVE_FAMILY[pose]) then
			marlo.Image = id
			poseHold = own and Acts.HOLD_SECONDS or Acts.duration(pose)
		else
			poseHold = 0
		end
		marlo:SetAttribute("Pose", pose)
	end
	local function stepKeeper(dt)
		if not marlo or not marlo.Parent then return end
		steady += dt
		poseT += dt
		local m = Acts.motion(poseName, poseT, calm())
		local sc = scaleObj()
		local breathe = calm() and 1 or (1 + 0.005 * (1 + math.sin(steady * math.pi / 2)))
		-- the head turn eases toward the look pose at a fixed rate each frame
		lookDeg = lookDeg + (Acts.look(lookPose) - lookDeg) * math.min(1, dt * 8)
		if calm() then lookDeg = Acts.look(lookPose) end
		if sc then sc.Scale = breathe * m.scale end
		marlo.Rotation = m.rot + lookDeg
		if poseHold > 0 and poseT >= poseHold then
			poseHold = 0
			local ids = currentIds()
			if ids.idle then marlo.Image = ids.idle end
			marlo:SetAttribute("Pose", "idle")
		end
		if m.done and poseName ~= "idle" and poseHold <= 0 then poseName = "idle"; marlo:SetAttribute("Pose", "idle") end
	end
	function self.stepKeeperNow(dt) stepKeeper(dt) end -- tests and calm snapshots
	function self.look(pose) lookPose = pose end
	-- A moment: his line (when asked) and his pose together.
	function self.react(moment, speak)
		if speak then self.say(moment) end
		self.setPose(Acts.poseFor(moment))
	end

	function self.say(event)
		lineCount += 1
		lastLine = Acts.pick(event, seedFor(event), lastLine)
		show(lastLine)
	end

	-- A fixed line (the haggle result), same bubble.
	function self.sayText(text, seconds)
		show(text, seconds)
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

	-- A small coin flies from where the player clicked to Marlo, who nods.
	function self.onBuy(event)
		self.noteSale()
		Cue.play("shop_buy")
		self.say(event or "buy")
		if calm() then
			return
		end
		local ok = pcall(function()
			local mouse = UserInputService:GetMouseLocation()
			local coin = Instance.new("TextLabel")
			coin.Name = "ShopCoin"
			coin.AnchorPoint = Vector2.new(0.5, 0.5)
			coin.Size = UDim2.fromOffset(26, 26)
			coin.BackgroundTransparency = 1
			coin.Text = "\u{1FA99}"
			coin.TextSize = 22
			coin.TextTransparency = 0
			coin.TextStrokeTransparency = 1
			coin.ZIndex = 10
			local origin = shopFrame.AbsolutePosition
			coin.Position = UDim2.fromOffset(mouse.X - origin.X, mouse.Y - origin.Y - 36)
			coin.Parent = shopFrame
			local anchor = painted and marlo or peddler
			local target = anchor.AbsolutePosition - origin
			if painted then target = target + anchor.AbsoluteSize / 2 - Vector2.new(56, 40) end
			tween(coin, { Position = UDim2.fromOffset(target.X + 56, target.Y + 40) }, 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(coin, { Rotation = 360 }, 0.45)
			task.delay(0.5, function()
				coin:Destroy()
			end)
		end)
		if ok and painted then
			if event == "buyPatron" then self.flyToken() end
		elseif ok then
			tween(peddler, { Position = UDim2.new(1, -16, 1, -56) }, 0.1)
			task.delay(0.12, function()
				tween(peddler, { Position = UDim2.new(1, -16, 1, -62) }, 0.15, Enum.EasingStyle.Back)
			end)
		end
	end

	-- Marlo hands over what you bought: the bought card (a copy of its shelf slot, found under the pointer) slides 0.35 s toward its owner
	-- (Engine/ShopHandover) while he reaches out and says "Here you go". Calm mode and Fast speed: no copy, no motion, only the line.
	-- rows = { patronRow, packRow } (the two card rows); kind = "patron" or "pack".
	function self.handOver(kind, rows)
		self.say(HandoverRules.EVENT)
		self.setPose("present")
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

	function self.onReroll()
		Cue.play("shop_reroll")
		self.say("reroll")
		self.setPose(Acts.poseFor("reroll"))
		self.railShake()
	end

	-- Never red flashing: Marlo answers and the rail ropes give a small wobble.
	function self.onCantAfford()
		Cue.play("shop_cant")
		self.say("cantAfford")
		self.setPose("shrug")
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

	-- Ambient loops (only while visible): rope sway, Marlo bob and blink, dust motes, candle glow.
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

	-- Marlo is stepped every frame while the shop is open (breath, poses, head turn); one wave on arrival.
	local function startMarlo()
		if not marlo then return end
		if stepConn then stepConn:Disconnect() end
		local sc = scaleObj()
		if sc then sc.Scale = 1 end
		steady, poseT = 0, 0
		stepConn = RunService.Heartbeat:Connect(function(dt) stepKeeper(dt) end)
		self.setPose("wave")
	end
	local function stopMarlo()
		if stepConn then stepConn:Disconnect() stepConn = nil end
		poseName, poseHold = "idle", 0
		if marlo then
			marlo.Rotation = 0
			local ids = currentIds()
			if ids.idle then marlo.Image = ids.idle end
		end
	end

	-- Hover and idle: the offer under the pointer gets a look and one short pitch; the quiet gap holds a nod or a glance.
	local rowCache, rowStamp = {}, -10
	local lastHoverIdx, lastPitch, lastCount, saleStamp = nil, -100, nil, -100
	local function offerSlots()
		local now = os.clock()
		if now - rowStamp > 1 then
			rowStamp = now
			rowCache = {}
			for _, d in ipairs(shopFrame:GetDescendants()) do
				if d.Name == "CardRow" and d:IsA("GuiObject") then rowCache[#rowCache + 1] = d end
			end
		end
		local out = {}
		local origin = shopFrame.AbsolutePosition
		for _, row in ipairs(rowCache) do
			if row.Parent and row.Visible then
				for _, slot in ipairs(row:GetChildren()) do
					if slot:IsA("GuiObject") and slot.Name:sub(1, 5) == "Card_" and slot.AbsoluteSize.X > 0 then
						out[#out + 1] = { x = slot.AbsolutePosition.X - origin.X, y = slot.AbsolutePosition.Y - origin.Y, w = slot.AbsoluteSize.X, h = slot.AbsoluteSize.Y }
					end
				end
			end
		end
		return out
	end
	local function watchOffers(dt)
		local pack = shopFrame:FindFirstChild("PackPanel")
		if pack and pack:IsA("GuiObject") and pack.Visible then return end
		local slots = offerSlots()
		-- the last offer sold: the shelf was not empty a moment ago and now is
		if lastCount and lastCount > 0 and #slots == 0 and os.clock() - saleStamp < 4 then
			saleStamp = -100
			self.react("soldOut", true)
		end
		lastCount = #slots
		local mouse = UserInputService:GetMouseLocation()
		local origin = shopFrame.AbsolutePosition
		local idx, cx = Acts.hoverSlot(slots, mouse.X - origin.X, mouse.Y - origin.Y)
		if idx and marlo then
			local k = marlo.AbsolutePosition.X + marlo.AbsoluteSize.X / 2 - origin.X
			lookPose = Acts.lookPose(cx, k, shopFrame.AbsoluteSize.X)
		elseif glance > 0 then
			glance -= dt
		else
			lookPose = "lookCentre"
		end
		if Acts.pitchAllowed(os.clock(), lastPitch, lastHoverIdx, idx) then
			lastPitch = os.clock()
			self.react("hover", true)
		end
		lastHoverIdx = idx
		if idx == nil then lastHoverIdx = nil end
		nextIdle -= dt
		if nextIdle <= 0 and poseName == "idle" then
			idleCount += 1
			nextIdle = Acts.idleDelay(seedFor("idle") .. idleCount)
			lastIdle = Acts.idlePose(seedFor("idle") .. idleCount, lastIdle)
			if lastIdle == "nod" then self.setPose("nod") else lookPose = lastIdle; glance = 1.2 end
		end
	end
	function self.noteSale() saleStamp = os.clock() end

	local running = false
	local function loop()
		if running then
			return
		end
		running = true
		task.spawn(function()
			local t = 0
			local nextBlink = rng:NextNumber(4, 7)
			local nextMote = 0
			while shopFrame.Parent and shopFrame.Visible do
				local dt = task.wait(0.1)
				t += dt
				if not calm() then
					for i, rope in ipairs(ropes) do
						rope.Rotation = math.sin(t * 1.3 + i) * 2
					end
					peddler.Position = UDim2.new(1, -16, 1, -62 + math.floor(math.sin(t * 1.6) * 2 + 0.5))
					glow.BackgroundTransparency = 0.86 + math.sin(t * 5.3) * 0.03 + math.sin(t * 2.1) * 0.02
					nextMote -= dt
					if nextMote <= 0 then
						nextMote = rng:NextNumber(0.7, 1.4)
						spawnMote()
					end
				end
				watchOffers(dt)
				nextBlink -= dt
				if nextBlink <= 0 then
					nextBlink = rng:NextNumber(4, 7)
					lid.Size = UDim2.fromScale(0.4, 0.06)
					lid.Visible = true
					task.delay(0.12, function()
						lid.Visible = false
					end)
				end
			end
			running = false
		end)
	end

	local function hookNext(b)
		if b.Name == "NextRound" and b:IsA("GuiButton") then
			b.MouseButton1Click:Connect(function() self.react("nextRound", true) end)
		end
	end
	for _, c in ipairs(shopFrame:GetChildren()) do hookNext(c) end
	shopFrame.ChildAdded:Connect(hookNext)

	shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if shopFrame.Visible then
			visits += 1
			Cue.play("shop_enter")
			local st = getState() or {}
			local event = "enter"
			if not seenBefore then
				seenBefore = true
				event = "enterFirstTime"
			elseif (st.tips or 0) <= 2 then
				event = "lowTips"
			elseif (st.tips or 0) >= 20 then
				event = "richTips"
			end
			-- a flavor line ("Big spender today!") never overlaps the Round Complete plate: it becomes the small ink line under its Total
			local merged = false
			if event == "richTips" then
				local okA, Announcer = pcall(function() return require(script.Parent.Announcer) end)
				if okA then
					merged = Announcer.addFlavor(Lines.pick(event, seedFor(event)), function(text)
						require(script.Parent.RoundRewardBanner).setFlavor(text)
					end)
				end
			end
			if not merged then self.say(event) end
			loop()
			startMarlo()
		else
			stopMarlo()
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
		startMarlo()
	end

	return self
end

return ShopScene
