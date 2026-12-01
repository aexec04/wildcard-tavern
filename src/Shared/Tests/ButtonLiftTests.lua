-- Painted button lift (Engine/ButtonLiftRules, applied by Client/ButtonLift for every painted button): on hover the WHOLE button (painted frame
-- and label) scales 1.06 and rises 3 px in 0.08 s, the glow is a second copy of the frame's own picture (same image, slice, crop), never a plain
-- rectangle, Calm mode makes no tween, the hit rect (Size) never changes, touch leaves no hover behind. Built with the live Client/ButtonLift (FakeGui).
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local function near(a, b) return math.abs(a - b) < 1e-6 end

local ENGINE = script.Parent.Parent.Engine

-- a button with a SIBLING painted frame (TavernKit.painted) or a CHILD one (Client/PlayPlates), a label, and the live ButtonLift attached
local function build(opts)
	opts = opts or {}
	local FakeGui = require(script.Parent.FakeGui)
	local env, st = FakeGui.env({ stubs = { ClientSettings = { get = function(k)
		if k == "reduceShake" then return opts.calm == true end
		if k == "animSpeed" then return opts.fast and "fast" or "normal" end
	end } } })
	local tweens = {}
	st.services.TweenService = { Create = function(_, inst, info, goal)
		tweens[#tweens + 1] = { inst = inst, goal = goal, info = info }
		return { Play = function() end, Cancel = function() end, Completed = FakeGui.signal() }
	end }
	st.services.UserInputService = { GetLastInputType = function() return st.lastInput end }
	local folder = FakeGui.folder({ ButtonLiftRules = require(ENGINE.ButtonLiftRules) })
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
	local Lift = FakeGui.load("src/Client/ButtonLift.lua", env)
	local parent = FakeGui.new("Frame")
	local host = FakeGui.new("TextButton")
	host.Name = "PlayHand"
	host.Size = env.UDim2.fromOffset(200, 64)
	host.Position = env.UDim2.fromOffset(40, 120)
	host.ZIndex = 5
	host.Parent = parent
	local label = FakeGui.new("TextLabel")
	label.Name = "PlateLabel"
	label.Parent = host
	local frame = FakeGui.new("ImageLabel")
	frame.Name = "PlayHandPaint"
	frame.Image = "rbxassetid://123456"
	frame.ScaleType = "Enum.ScaleType.Slice"
	frame.SliceCenter = { left = 40, top = 30, right = 200, bottom = 90 }
	frame.SliceScale = 0.5
	frame.ImageRectOffset = { X = 10, Y = 20 }
	frame.ImageRectSize = { X = 300, Y = 90 }
	frame.ZIndex = host.ZIndex - 1
	frame.Parent = opts.child and host or parent
	local handle = Lift.attach(host, { frame = function() return frame end })
	return { host = host, frame = frame, label = label, handle = handle, tweens = tweens, st = st, parent = parent, env = env, Lift = Lift }
end

local function goalFor(tweens, inst, key)
	local found
	for _, t in ipairs(tweens) do if t.inst == inst and t.goal[key] ~= nil then found = t.goal[key] end end
	return found
end

table.insert(tests, { name = "Button lift: hover scales the host and its painted frame together to 1.06, rises 3 px in 0.08 s and raises the ZIndex by 1; leaving restores all of it", fn = function()
	if not (io and io.open) then return end
	for _, child in ipairs({ false, true }) do
		local b = build({ child = child })
		local rest, z = b.host.Position, b.host.ZIndex
		b.host.MouseEnter:Fire()
		local hs = goalFor(b.tweens, b.handle.scale, "Scale")
		expectTrue(hs ~= nil and near(hs, 1.06), "the host scale tweens to 1.06")
		local fs = b.handle.frameScale()
		if child then
			expectTrue(fs == nil, "a frame inside the button scales with the button's own UIScale")
		else
			local frs = goalFor(b.tweens, fs, "Scale")
			expectTrue(frs ~= nil and near(frs, hs), "a sibling frame's scale equals the label's scale: frame size ratio = label ratio")
		end
		local pos = goalFor(b.tweens, b.host, "Position")
		expectTrue(pos ~= nil and pos.Y.Offset == rest.Y.Offset - 3 and pos.X.Offset == rest.X.Offset, "the button rises 3 px")
		expectEqual(b.tweens[1].info[1], 0.08, "0.08 s")
		expectEqual(b.host.ZIndex, z + 1, "raised by 1 while hovered")
		b.host.MouseLeave:Fire()
		expectEqual(b.host.ZIndex, z, "ZIndex restored")
		expectTrue(near(goalFor(b.tweens, b.handle.scale, "Scale"), 1), "back to 1")
		local back = goalFor(b.tweens, b.host, "Position")
		expectTrue(back.Y.Offset == rest.Y.Offset, "back to the rest spot")
		b.host.MouseButton1Down:Fire()
		expectTrue(near(goalFor(b.tweens, b.handle.scale, "Scale"), 0.96), "press dips to 0.96")
		b.host.MouseButton1Up:Fire()
		expectTrue(near(goalFor(b.tweens, b.handle.scale, "Scale"), 1.0) or near(goalFor(b.tweens, b.handle.scale, "Scale"), 1.06), "release returns")
	end
	local fast = build({ fast = true })
	fast.host.MouseEnter:Fire()
	expectTrue(near(fast.tweens[1].info[1], 0.08 / 1.5), "Fast Forward shortens it through Engine/GameSpeed")
end })

table.insert(tests, { name = "Button lift: the glow is a copy of the painted frame (same image, slice and crop, warm gold, 0.35), never a plain Frame or UIStroke rectangle", fn = function()
	if not (io and io.open) then return end
	local b = build()
	local glow = b.handle.glow()
	expectTrue(glow ~= nil and glow.ClassName == "ImageLabel", "the glow is an ImageLabel")
	expectEqual(glow.Parent, b.frame, "it rides on the frame, so it follows the frame's shape and survives a Clone")
	expectEqual(glow.Visible, false, "hidden at rest")
	expectEqual(glow.ImageTransparency, 1, "invisible at rest")
	b.host.MouseEnter:Fire()
	expectEqual(glow.Visible, true, "shown on hover")
	expectTrue(near(goalFor(b.tweens, glow, "ImageTransparency"), 0.35), "ImageTransparency 0.35")
	expectEqual(glow.Image, b.frame.Image, "same image id")
	expectEqual(glow.ScaleType, b.frame.ScaleType, "same ScaleType")
	expectTrue(glow.SliceCenter == b.frame.SliceCenter and glow.SliceScale == b.frame.SliceScale, "same slice")
	expectTrue(glow.ImageRectOffset == b.frame.ImageRectOffset and glow.ImageRectSize == b.frame.ImageRectSize, "same crop")
	expectTrue(glow.ImageColor3.R > 0.9 and glow.ImageColor3.B < 0.6, "warm gold")
	expectTrue(glow:FindFirstChild("GlowScale") ~= nil and glow.GlowScale.Scale > 1, "slightly larger than the frame, so it shows as a rim")
	-- the frame changes (a slice recompute on resize): the glow follows
	b.frame.SliceScale = 0.7
	expectEqual(glow.SliceScale, 0.7, "the glow follows the frame's slice")
	for _, root in ipairs({ b.host, b.frame }) do
		for _, d in ipairs(root:GetDescendants()) do
			expectTrue(d.ClassName ~= "UIStroke" and d.ClassName ~= "Frame", "no plain rectangle or stroke highlight (" .. d.Name .. ")")
		end
	end
end })

table.insert(tests, { name = "Button lift: Calm mode makes no tween and shows the glow at once; the hit rect (Size) and rest position never change", fn = function()
	if not (io and io.open) then return end
	local b = build({ calm = true })
	local size, rest = b.host.Size, b.host.Position
	b.host.MouseEnter:Fire()
	expectEqual(#b.tweens, 0, "no tween in Calm mode")
	expectEqual(b.handle.glow().Visible, true, "the glow still shows")
	expectTrue(near(b.handle.glow().ImageTransparency, 0.35), "at its full strength at once")
	expectEqual(b.host.Size, size, "the hit rect is the original rect")
	b.host.MouseLeave:Fire()
	expectEqual(#b.tweens, 0, "still no tween")
	expectEqual(b.handle.glow().Visible, false, "the glow clears")
	expectEqual(b.host.Position, rest, "back at the rest spot")
	expectEqual(b.host.Size, size, "Size untouched")
	local m = build()
	local s2 = m.host.Size
	m.host.MouseEnter:Fire(); m.host.MouseButton1Down:Fire(); m.host.MouseButton1Up:Fire(); m.host.MouseLeave:Fire()
	expectEqual(m.host.Size, s2, "Size untouched by hover and press")
end })

table.insert(tests, { name = "Button lift: touch leaves no sticky hover; keyboard or gamepad focus lights the same silhouette glow", fn = function()
	if not (io and io.open) then return end
	local b = build({ calm = true })
	b.st.lastInput = "Enum.UserInputType.Touch"
	b.host.MouseEnter:Fire(); b.host.MouseButton1Down:Fire(); b.host.MouseButton1Up:Fire()
	local hover = b.handle.state()
	expectEqual(hover, false, "the finger lifted: no hover left")
	expectEqual(b.handle.glow().Visible, false, "no stuck glow")
	b.host.MouseEnter:Fire()
	b.host.InputEnded:Fire({ UserInputType = b.env.Enum.UserInputType.Touch })
	expectEqual(b.handle.glow().Visible, false, "the touch end clears the hover too")
	b.host.SelectionGained:Fire()
	expectEqual(b.handle.glow().Visible, true, "a focused button glows with the same silhouette")
	b.host.SelectionLost:Fire()
	expectEqual(b.handle.glow().Visible, false, "and clears")
end })

table.insert(tests, { name = "Button lift: every painted button gets it (TavernKit.painted, Play Hand and Discard plates), and no rectangle hover highlight is drawn", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
	local kit, plates, fx = read("src/Client/TavernKit.lua"), read("src/Client/PlayPlates.lua"), read("src/Client/ActionButtonFX.lua")
	expectTrue(kit:find("ButtonLift", 1, true) ~= nil and kit:find('"LiftHooked"', 1, true) ~= nil, "painted() attaches the lift, feel() yields to it")
	expectTrue(plates:find("ButtonLift", 1, true) ~= nil, "the Play Hand and Discard plates use it")
	expectTrue(plates:find('ensure(btn, "Frame", "PlateHover"', 1, true) == nil and plates:find('ensure(btn, "Frame", "PlateGold"', 1, true) == nil, "the white hover rectangle and the gold rectangle are gone")
	expectTrue(fx:find("entry.lift", 1, true) ~= nil, "ActionButtonFX leaves the scale to the lift")
	local R = require(ENGINE.ButtonLiftRules)
	local p = R.plan(true, false, false, false, false)
	expectTrue(near(p.scale, 1.06) and p.lift == 3 and p.glow and near(p.seconds, 0.08), "hover plan")
	p = R.plan(false, true, false, false, false)
	expectTrue(near(p.scale, 0.96) and p.lift == 0, "press plan")
	p = R.plan(true, false, false, true, false)
	expectEqual(p.seconds, 0, "Calm plan is instant")
	expectTrue(p.glow, "Calm still glows")
end })

return tests
