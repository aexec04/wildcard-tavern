-- Server safety: per-remote rate limits for expensive remotes (Engine/RateLimit.LIMITS).
local tests = {}

local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": " .. tostring(a) .. " vs " .. tostring(b), 2) end end

table.insert(tests, { name = "RateLimit: expensive remotes get a small bucket, normal remotes keep the default burst", fn = function()
	local RateLimit = require(script.Parent.Parent.Engine.RateLimit)
	RateLimit.forget(990001)
	local allowed = 0
	for _ = 1, 100 do
		if RateLimit.allow(990001, "Rem.StorePurchase", 50) then allowed = allowed + 1 end
	end
	expectEqual(allowed, 3, "a purchase prompt spam is cut to the burst of 3")
	expectEqual(RateLimit.allow(990001, "Rem.StorePurchase", 52.1), true, "one token refills after 2 seconds")
	expectEqual(RateLimit.allow(990001, "Rem.StorePurchase", 52.1), false, "and only one")
	local normal = 0
	for _ = 1, 100 do
		if RateLimit.allow(990001, "Rem.PlayHand", 50) then normal = normal + 1 end
	end
	expectEqual(normal, RateLimit.BURST, "default remotes keep the normal burst")
	RateLimit.forget(990001)
end })

-- A fake DataStore (UpdateAsync only) with an injected clock, shared by the save lease tests.
local function fakeStore(initial, failTimes)
	local f = { value = initial, calls = 0, writes = 0, failTimes = failTimes or 0 }
	function f:UpdateAsync(_, fn)
		self.calls = self.calls + 1
		if self.failTimes > 0 then
			self.failTimes = self.failTimes - 1
			error("request was throttled")
		end
		local new = fn(self.value)
		if new ~= nil then
			self.value = new
			self.writes = self.writes + 1
		end
	end
	return f
end

table.insert(tests, { name = "SaveLock heartbeat: an idle player's lease is renewed without touching the saved data, and a stolen lease is reported as lost", fn = function()
	local SaveLock = require(script.Parent.Parent.Engine.SaveLock)
	-- the delay is jittered and always well under the lease
	for _, r in ipairs({ 0, 0.25, 0.5, 0.99, 1 }) do
		local d = SaveLock.renewDelay(r)
		assert(d >= 60 and d <= 90, "renew delay stays 60 to 90 s, got " .. tostring(d))
		assert(d * 2 < SaveLock.LEASE, "at least two renewals fit in one lease")
	end
	expectEqual(SaveLock.renewDelay(0) < SaveLock.renewDelay(1), true, "the jitter moves the delay")
	expectEqual(SaveLock.renewDelay("x"), SaveLock.renewDelay(0.5), "a bad random value falls back to the middle")
	-- an idle player holding the lease at t=1000 renews at t=1200: the lease time moves, the data stays exactly as stored
	local clock = 1000
	local function now() return clock end
	local s = fakeStore({ stats = { runs = 7 }, extra = "kept", sessionLock = { jobId = "A", t = 1000 } })
	clock = 1200
	expectEqual(SaveLock.renew(s, "k", "A", now), "ok")
	expectEqual(s.value.sessionLock.t, 1200, "the lease time is refreshed")
	expectEqual(s.value.stats.runs, 7)
	expectEqual(s.value.extra, "kept")
	-- without renewal the lease is takeable at t=1301; with it, not until 1501
	local other = fakeStore({ sessionLock = { jobId = "A", t = 1200 } })
	expectEqual(SaveLock.canClaim(other.value, "B", 1301), false)
	expectEqual(SaveLock.canClaim(other.value, "B", 1501), true)
	-- another server took it: lost, nothing written, the stored data is untouched
	local stolen = fakeStore({ stats = { runs = 9 }, sessionLock = { jobId = "B", t = 1190 } })
	expectEqual(SaveLock.renew(stolen, "k", "A", now), "lost")
	expectEqual(stolen.writes, 0)
	expectEqual(stolen.value.stats.runs, 9)
	-- the stored lease was released and rewritten by someone else, or the entry is gone: also lost
	expectEqual(SaveLock.renew(fakeStore({ stats = {} }), "k", "A", now), "lost")
	expectEqual(SaveLock.renew(fakeStore(nil), "k", "A", now), "lost")
	-- a throwing DataStore is "error" (try again next tick), never lost
	local flaky = fakeStore({ sessionLock = { jobId = "A", t = 1000 } }, 1)
	expectEqual(SaveLock.renew(flaky, "k", "A", now), "error")
	expectEqual(SaveLock.renew(flaky, "k", "A", now), "ok")
	-- after the lease is lost a normal save by this server is refused ("locked") and writes nothing
	local refused = SaveLock.save(stolen, "k", { stats = { runs = 1 } }, "A", now, false, {}, function() end)
	expectEqual(refused, "locked")
	expectEqual(stolen.value.stats.runs, 9)
end })

return tests
