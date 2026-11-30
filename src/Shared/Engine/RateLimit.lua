--[[
	RateLimit.lua
	A per-player, per-remote token bucket so a client cannot flood the server. Pure Lua; the caller passes the
	time (os.clock()). Normal play stays far below the limits; a spammer's extra calls are dropped silently.

	  RateLimit.allow(userId, name, now) -> true when the call may run.
	  RateLimit.forget(userId)           -> drop a player's buckets on leave.
]]

local RateLimit = {}

RateLimit.BURST = 30 -- calls available at once
RateLimit.PER_SECOND = 15 -- refill rate

-- Remotes that start a run, open a purchase prompt or touch the DataStore get a much smaller bucket than the 30 / 15 per
-- second default: a person can never need more than a few of these per second, and each one does real work on the server.
RateLimit.LIMITS = {
	["Rem.StorePurchase"] = { burst = 3, perSecond = 0.5 },
	["Rem.RequestContinue"] = { burst = 3, perSecond = 0.5 },
	["Rem.StartRun"] = { burst = 3, perSecond = 0.5 },
	["Rem.RestartRun"] = { burst = 3, perSecond = 0.5 },
	["Rem.AbandonRun"] = { burst = 3, perSecond = 0.5 },
	["Rem.StartTutorial"] = { burst = 3, perSecond = 0.5 },
	["Rem.StartDailyChallenge"] = { burst = 3, perSecond = 0.5 },
	["Rem.StartWeeklyChallenge"] = { burst = 3, perSecond = 0.5 },
	["Rem.StartSeedRun"] = { burst = 3, perSecond = 0.5 },
}

local buckets = {} -- [userId][name] = { tokens, last }

function RateLimit.allow(userId, name, now)
	local mine = buckets[userId]
	if not mine then
		mine = {}
		buckets[userId] = mine
	end
	local limit = RateLimit.LIMITS[name]
	local burst = limit and limit.burst or RateLimit.BURST
	local perSecond = limit and limit.perSecond or RateLimit.PER_SECOND
	local bucket = mine[name]
	if not bucket then
		bucket = { tokens = burst, last = now }
		mine[name] = bucket
	end
	local elapsed = math.max(0, now - bucket.last)
	bucket.last = now
	bucket.tokens = math.min(burst, bucket.tokens + elapsed * perSecond)
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens = bucket.tokens - 1
	return true
end

function RateLimit.forget(userId)
	buckets[userId] = nil
end

return RateLimit
