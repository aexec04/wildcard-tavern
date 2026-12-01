-- Marlo at the Counter (Engine/ShopkeeperActs): every moment has voice lines and a pose, the line picker never repeats twice in a row,
-- the pose chooser always lands on a picture, and the stepped motion ends at rest (Calm mode: at once).
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Shopkeeper acts: every moment has 3+ short kid safe lines, no dashes, no repeat in a row", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	expectTrue(A.NAME == "Marlo" and #A.PERSONALITY > 10, "a name and a personality")
	expectTrue(A.BUBBLE_SECONDS == 2.5, "the plate stays 2.5 s")
	for _, moment in ipairs(A.MOMENTS) do
		local lines = A.bank(moment)
		expectTrue(#lines >= 3, moment .. " has 3+ lines")
		for _, line in ipairs(lines) do
			expectTrue(#line <= 60, "short: " .. line)
			expectTrue(not line:find("-", 1, true), "no dash: " .. line)
			expectTrue(not line:find("\226\128\148", 1, true), "no em dash: " .. line)
			local low = line:lower()
			for _, bad in ipairs(A.BANNED) do expectTrue(not low:find(bad, 1, true), "banned word in: " .. line) end
		end
		local last
		for seed = 1, 60 do
			local line = A.pick(moment, seed, last)
			expectTrue(line ~= last, moment .. " repeated " .. tostring(line))
			last = line
		end
		expectTrue(A.pick(moment, "s", nil) == A.pick(moment, "s", nil), "deterministic by seed")
	end
end })

table.insert(tests, { name = "Shopkeeper acts: pose chooser always returns a picture, own piece first, wave family on the wave art", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	local ids = { idle = "rbxassetid://1", wave = "rbxassetid://2" }
	for _, moment in ipairs(A.MOMENTS) do
		local pose = A.poseFor(moment)
		expectTrue(A.KEYS[pose] ~= nil or pose == "idle", moment .. " pose " .. pose .. " has motion")
		local id = A.artFor(pose, ids, nil)
		expectTrue(id == "rbxassetid://1" or id == "rbxassetid://2", moment .. " falls back to a real picture")
	end
	expectTrue(A.poseFor("enter") == "wave" and A.poseFor("nextRound") == "wave", "he waves on arrival and on Next Round")
	expectTrue(A.poseFor("cantAfford") == "shrug" and A.poseFor("buy") == "present", "shrug on a refusal, hold out on a buy")
	expectTrue(A.poseFor("haggleOpen") == "lean", "lean in on Haggle")
	expectTrue(A.poseFor("haggleWin") == "thumbs" and A.poseFor("haggleLose") == "shrug", "Marlo gives a thumbs up when a haggle wins, shrugs when it loses")
	expectTrue(A.KEYS.thumbs ~= nil, "the thumbs pose has motion")
	expectTrue(A.artFor("thumbs", ids, function(k) return k == "shop_keeper_thumbs" and "rbxassetid://7" or nil end) == "rbxassetid://7", "the painted thumbs picture is used for a haggle win")
	expectTrue(A.artFor("wave", ids, nil) == ids.wave and A.artFor("shrug", ids, nil) == ids.idle, "wave art for waves, plain art otherwise")
	local own = A.artFor("shrug", ids, function(k) return k == "shop_keeper_shrug" and "rbxassetid://9" or nil end)
	expectTrue(own == "rbxassetid://9", "a painted shrug wins when it exists")
	expectTrue(A.artFor("present", { idle = "x" }, nil) == "x", "no wave art: still the plain one")
end })

table.insert(tests, { name = "Shopkeeper acts: look poses, stepped motion ends at rest, Calm mode is the end state, idle every 4 to 7 s, pitch rate limit", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	expectTrue(A.lookPose(100, 400, 1000) == "lookLeft", "card left of him")
	expectTrue(A.lookPose(430, 400, 1000) == "lookCentre", "card near him")
	expectTrue(A.lookPose(800, 400, 1000) == "lookRight", "card right of him")
	for pose in pairs(A.KEYS) do
		local d = A.duration(pose)
		expectTrue(d > 0 and d <= 1.5, pose .. " is short")
		local m0 = A.motion(pose, 0, false)
		expectTrue(m0.rot == 0 and m0.scale == 1, pose .. " starts at rest")
		local mEnd = A.motion(pose, d + 0.01, false)
		expectTrue(mEnd.done and mEnd.rot == 0 and mEnd.scale == 1, pose .. " ends at rest")
		local mc = A.motion(pose, d / 2, true)
		expectTrue(mc.done and mc.rot == 0 and mc.scale == 1, pose .. " Calm mode: end state at once")
		local mid = A.motion(pose, d / 2, false)
		expectTrue(math.abs(mid.rot) <= 3.01 and mid.scale <= 1.06, pose .. " stays small")
	end
	local last
	for seed = 1, 80 do
		local dly = A.idleDelay(seed)
		expectTrue(dly >= 4 and dly <= 7, "idle gap 4 to 7 s")
		local p = A.idlePose(seed, last)
		expectTrue(p ~= last, "idle pose never repeats")
		last = p
	end
	expectTrue(A.pitchAllowed(10, 0, 1, 2) and not A.pitchAllowed(3, 0, 1, 2) and not A.pitchAllowed(10, 0, 2, 2) and not A.pitchAllowed(10, 0, 1, nil), "pitch needs a new offer and 5 s")
	local i, cx = A.hoverSlot({ { x = 0, y = 0, w = 100, h = 100 }, { x = 120, y = 0, w = 100, h = 100 } }, 150, 50)
	expectTrue(i == 2 and cx == 170, "hover slot and its centre")
	expectTrue(A.hoverSlot({ { x = 0, y = 0, w = 10, h = 10 } }, 50, 50) == nil, "no slot under the pointer")
end })

table.insert(tests, { name = "Shopkeeper acts: ShopScene wires poses with no TweenService motion for them, never over the buttons", fn = function()
	if not (io and io.open) then return end
	local f = io.open("src/Client/ShopScene.lua", "r")
	if not f then return end
	local src = f:read("a"); f:close()
	local a = src:find("Marlo as a character", 1, true)
	local b = src:find("	function self.say(event)", 1, true)
	expectTrue(a and b and b > a, "the pose block exists")
	local block = src:sub(a, b)
	expectTrue(not block:find("tween(", 1, true) and not block:find("TweenService", 1, true), "poses are stepped, never tweened")
	expectTrue(block:find("RunService", 1, true) ~= nil and block:find("calm()", 1, true) ~= nil, "Heartbeat stepped and Calm aware")
	expectTrue(src:find('require(Engine:WaitForChild("ShopkeeperActs"))', 1, true) ~= nil, "ShopScene reads the pure rules")
end })

return tests
