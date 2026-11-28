--[[
	Shared/Engine/ShopkeeperActs.lua
	Marlo the Peddler as a character at the Counter: who he is, what he says at each moment, which pose he takes and how that pose moves.
	Pure (tested); Client/ShopScene draws it.

	  Acts.NAME, Acts.PERSONALITY      a warm, slightly cheeky peddler who loves a good deal
	  Acts.MOMENTS                     every moment he reacts to (arrival, hover, buy, refusal, reroll, haggle, last offer, Next Round)
	  Acts.bank(moment)                the voice lines of a moment (3 or more each, kid safe, no dashes)
	  Acts.pick(moment, seed, last)    one line, never the same as `last` (so the same words never come twice in a row)
	  Acts.BUBBLE_SECONDS              2.5: how long the speech plate stays
	  Acts.poseFor(moment)             the pose he takes: wave, present, shrug, nod, thumbs, lean, wink ...
	  Acts.artFor(pose, ids, lookup)   the picture for a pose: its own painted piece when one exists (shop_keeper_<pose>), else the
	                                   wave picture for wave and wink, else the plain standing one (never nothing)
	  Acts.lookPose(cardX, keeperX, frameW)   lookLeft, lookCentre or lookRight toward the offer under the pointer
	  Acts.motion(pose, t, calm)       { rot degrees, scale, done } at t seconds into a pose; Calm mode gives the end state at once
	  Acts.look(pose)                  the steady head turn in degrees for a look pose
	  Acts.idleDelay(seed) / Acts.idlePose(seed, last)   the quiet idle: a nod or a glance every 4 to 7 seconds
	  Acts.pitchAllowed(now, lastPitch, lastIndex, index)  a hover pitch needs a new offer and 5 s since the last one
]]

local ShopLines = require(script.Parent.ShopkeeperLines)

local Acts = {}

Acts.NAME = "Marlo"
Acts.PERSONALITY = "A warm, slightly cheeky peddler who loves a good deal and a good story."
Acts.BUBBLE_SECONDS = 2.5
Acts.PITCH_GAP = 5
Acts.HOLD_SECONDS = 1.2 -- how long a pose with its own picture stays before he stands again

-- Moments the Counter reacts to. Older ones reuse the shared bank (ShopkeeperLines), the rest are new here.
Acts.MOMENTS = {
	"enter", "hover", "buy", "cantAfford", "reroll", "haggleOpen", "haggleWin", "haggleLose", "soldOut", "nextRound", "handOver",
}

Acts.EXTRA = {
	hover = { "Now that one is a bargain!", "Good eye, friend!", "Ooh, I would take that.", "Careful, it sells fast!", "A real crowd pleaser!" },
	haggleOpen = { "Ho ho, a bargain hunter!", "Drive a hard bargain, then!", "Lean in, let us talk coin.", "You have a twinkle in your eye!" },
	haggleWin = { "You win this one, friend!", "Ha! A fine deal for you!", "My cheeks hurt from smiling. Take it!", "Done and done, clever one!" },
	haggleLose = { "Not today, friend. Nice try!", "A deal is a deal, my friend.", "Close, but the wagon must eat!", "Better luck next time, haggler!" },
	nextRound = { "Good luck at the table!", "Play them well, friend!", "Deal a winning hand!", "Off you go, and shine!" },
}

local BANNED = { "balatro", "beer", "wine", "booze", "cocktail", "drunk", "ale ", "alcohol" }
Acts.BANNED = BANNED

function Acts.bank(moment)
	return Acts.EXTRA[moment] or ShopLines.ByEvent[moment] or ShopLines.ByEvent.enter
end

local function hash(text)
	local h = 11
	for i = 1, #text do
		h = (h * 33 + string.byte(text, i)) % 2147483647
	end
	return h
end

function Acts.pick(moment, seed, last)
	local lines = Acts.bank(moment)
	local i = (hash(tostring(seed or 0) .. "|" .. tostring(moment)) % #lines) + 1
	if lines[i] == last and #lines > 1 then i = (i % #lines) + 1 end
	return lines[i]
end

-- Poses ----------------------------------------------------------------------------------------------------------------------

Acts.POSES = { "idle", "wave", "present", "shrug", "nod", "thumbs", "lean", "wink", "lookLeft", "lookCentre", "lookRight" }
Acts.POSE_FOR = {
	enter = "wave", nextRound = "wave", hover = "nod", buy = "present", handOver = "present", cantAfford = "shrug",
	reroll = "nod", haggleOpen = "lean", haggleWin = "thumbs", haggleLose = "shrug", soldOut = "wink",
}
Acts.WAVE_FAMILY = { wave = true, wink = true }

function Acts.poseFor(moment)
	return Acts.POSE_FOR[moment] or "idle"
end

-- ids = { idle = id, wave = id }; lookup(key) -> an extra painted piece for the plain keeper (nil when not drawn yet).
function Acts.artFor(pose, ids, lookup)
	local own = pose ~= "idle" and lookup and lookup("shop_keeper_" .. pose) or nil
	if own then return own, true end
	if Acts.WAVE_FAMILY[pose] and ids and ids.wave then return ids.wave, false end
	return ids and ids.idle, false
end

function Acts.lookPose(cardX, keeperX, frameW)
	local d = (cardX or 0) - (keeperX or 0)
	local dead = (frameW or 1000) * 0.08
	if d < -dead then return "lookLeft" end
	if d > dead then return "lookRight" end
	return "lookCentre"
end

Acts.LOOK_DEG = { lookLeft = -2, lookCentre = 0, lookRight = 2.5 }
function Acts.look(pose)
	return Acts.LOOK_DEG[pose] or 0
end

-- Keyframes per pose: { seconds, rot, scale }, linear in between, ending at rest. Stepped by the client every frame (no tweens).
Acts.KEYS = {
	wave = { { 0, 0, 1 }, { 0.15, -2, 1.01 }, { 0.35, 2, 1.01 }, { 0.55, -2, 1.01 }, { 0.75, 2, 1.01 }, { 1.0, 0, 1 } },
	present = { { 0, 0, 1 }, { 0.15, 2.5, 1.04 }, { 0.5, 2.5, 1.04 }, { 0.8, 0, 1 } },
	shrug = { { 0, 0, 1 }, { 0.1, 0, 1.03 }, { 0.2, -1.5, 1.0 }, { 0.35, 1.5, 1.03 }, { 0.5, -1, 1.0 }, { 0.7, 0, 1 } },
	nod = { { 0, 0, 1 }, { 0.12, 1.5, 1.015 }, { 0.3, 0, 1 }, { 0.42, 1.2, 1.01 }, { 0.6, 0, 1 } },
	thumbs = { { 0, 0, 1 }, { 0.15, -1.5, 1.04 }, { 0.6, -1.5, 1.04 }, { 0.9, 0, 1 } },
	lean = { { 0, 0, 1 }, { 0.2, 3, 1.05 }, { 1.0, 3, 1.05 }, { 1.3, 0, 1 } },
	wink = { { 0, 0, 1 }, { 0.15, -1, 1.02 }, { 0.8, -1, 1.02 }, { 1.0, 0, 1 } },
}

function Acts.duration(pose)
	local k = Acts.KEYS[pose]
	return k and k[#k][1] or 0
end

function Acts.motion(pose, t, calm)
	local k = Acts.KEYS[pose]
	if not k or calm or t >= k[#k][1] then return { rot = 0, scale = 1, done = true } end
	for i = 2, #k do
		local a, b = k[i - 1], k[i]
		if t <= b[1] then
			local f = (t - a[1]) / math.max(b[1] - a[1], 1e-6)
			return { rot = a[2] + (b[2] - a[2]) * f, scale = a[3] + (b[3] - a[3]) * f, done = false }
		end
	end
	return { rot = 0, scale = 1, done = true }
end

-- Idle ---------------------------------------------------------------------------------------------------------------------------

Acts.IDLE_POSES = { "nod", "lookLeft", "lookRight", "nod", "lookCentre" }

function Acts.idleDelay(seed)
	return 4 + (hash("d" .. tostring(seed or 0)) % 3001) / 1000 -- 4.0 to 7.0 s
end

function Acts.idlePose(seed, last)
	local i = (hash("p" .. tostring(seed or 0)) % #Acts.IDLE_POSES) + 1
	if Acts.IDLE_POSES[i] == last then i = (i % #Acts.IDLE_POSES) + 1 end
	if Acts.IDLE_POSES[i] == last then i = (i % #Acts.IDLE_POSES) + 1 end
	return Acts.IDLE_POSES[i]
end

function Acts.pitchAllowed(now, lastPitch, lastIndex, index)
	if not index or index == lastIndex then return false end
	return (now or 0) - (lastPitch or -1e9) >= Acts.PITCH_GAP
end

-- Which slot (rect list { x, y, w, h }) the point is over: index and the slot's centre x, or nil.
function Acts.hoverSlot(slots, x, y)
	for i, s in ipairs(slots or {}) do
		if x >= s.x and x <= s.x + s.w and y >= s.y and y <= s.y + s.h then return i, s.x + s.w / 2 end
	end
	return nil
end

return Acts
