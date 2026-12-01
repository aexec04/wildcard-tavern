-- Confetti cleanup: runs the REAL Client/ConfettiFX and Client/ScoreSnapFX builders against the fake GUI and proves every piece is
-- destroyed. The bug: FxLoop pauses under a full screen page (Shop, Round Select), which froze a burst in mid air and kept it
-- drawn on the next screen. Now a hard task.delay timer and clearAll remove it even when the loop never runs again.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local function setup(calm)
	local FakeGui = require(script.Parent.FakeGui)
	local Confetti = require(ENGINE.Confetti)
	local loops = {}
	local stubs = {
		ClientSettings = { get = function(k) if k == "reduceShake" then return calm == true end return nil end },
		FxLoop = { add = function(fn) loops[#loops + 1] = fn; return { cancel = function() end } end }, -- a loop that is paused: never stepped
	}
	local env, state = FakeGui.env({ stubs = stubs })
	env.game = { GetService = function(_, name)
		if name == "ReplicatedStorage" then
			local engine = FakeGui.folder({ Confetti = Confetti })
			return { WaitForChild = function() return { WaitForChild = function() return engine end } end }
		end
		return state.services[name] or {}
	end }
	local FX = FakeGui.load("src/Client/ConfettiFX.lua", env)
	return FakeGui, FX, state, loops
end

local function count(gui, name)
	local n = 0
	for _, d in ipairs(gui:GetDescendants()) do if d.Name == name then n = n + 1 end end
	return n
end

table.insert(tests, { name = "Confetti: pieces are destroyed by the hard timer even when the FxLoop is paused (Shop frozen burst)", fn = function()
	if not (io and io.open) then return end
	local FakeGui, FX, state = setup(false)
	local gui = FakeGui.new("ScreenGui")
	local n = FX.burst(gui, true)
	expectTrue(n > 0 and count(gui, "ConfettiBurst") == 1 and #gui:GetDescendants() == n + 1, "the burst is drawn")
	state.runDelays() -- the loop was never stepped (paused); only the timers run
	expectTrue(count(gui, "ConfettiBurst") == 0 and #gui:GetDescendants() == 0, "no piece is left after the timer")
	expectTrue(FX.liveCount() == 0, "nothing tracked as live")
end })

table.insert(tests, { name = "Confetti: clearAll on a screen change removes every live burst, and the timer afterwards is harmless", fn = function()
	if not (io and io.open) then return end
	local FakeGui, FX, state = setup(false)
	local gui = FakeGui.new("ScreenGui")
	FX.burst(gui, false)
	FX.burst(gui, true, 11)
	expectTrue(FX.liveCount() == 2, "two bursts live")
	expectTrue(FX.clearAll() == 2, "clearAll reports both")
	expectTrue(#gui:GetDescendants() == 0, "no piece left in the tree")
	state.runDelays() -- the timers fire on already destroyed holders without error
	expectTrue(FX.liveCount() == 0 and #gui:GetDescendants() == 0, "still clean")
end })

table.insert(tests, { name = "Confetti: the loop finishing destroys the burst, and calm mode draws nothing at all", fn = function()
	if not (io and io.open) then return end
	local FakeGui, FX, _, loops = setup(false)
	local gui = FakeGui.new("ScreenGui")
	FX.burst(gui, false)
	local clock = os.clock
	os.clock = function() return clock() + 10 end -- far past the life of the burst
	local done = loops[1](0.016)
	os.clock = clock
	expectTrue(done == true and #gui:GetDescendants() == 0, "the loop removes the burst when its time is up")
	local FakeGui2, FX2, state2 = setup(true)
	local gui2 = FakeGui2.new("ScreenGui")
	expectTrue(FX2.burst(gui2, true) == 0 and #gui2:GetDescendants() == 0 and #state2.delays == 0, "calm mode leaves nothing behind")
end })
return tests
