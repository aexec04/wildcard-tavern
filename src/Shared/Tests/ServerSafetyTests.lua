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

table.insert(tests, { name = "Version guard: an older build never loads, trims or overwrites a profile written by a newer SCHEMA_VERSION, and migrate is never reached for one", fn = function()
	local SaveLock = require(script.Parent.Parent.Engine.SaveLock)
	local PlayerProfile = require(script.Parent.Parent.Engine.PlayerProfile)
	local guard = PlayerProfile.versionGuard
	local function now() return 1000 end
	local function nowait() end
	local future = PlayerProfile.SCHEMA_VERSION + 1
	expectEqual(guard({ version = future }), "newer")
	expectEqual(guard({ version = PlayerProfile.SCHEMA_VERSION }), nil)
	expectEqual(guard({ version = 0 }), nil)
	expectEqual(guard({}), nil, "a save with no version is an old one")
	expectEqual(guard(nil), nil)
	expectEqual(guard("junk"), nil)
	-- load: a newer profile is reported at once, never claimed, never written, no retries wasted
	local s = fakeStore({ version = future, stats = { runs = 3 }, futureThing = { a = 1 }, sessionLock = { jobId = "OLD", t = 10 } })
	local status = SaveLock.load(s, "k", "A", now, SaveLock.RETRY_DELAYS, nowait, guard)
	expectEqual(status, "newer")
	expectEqual(s.writes, 0)
	expectEqual(s.calls, 1)
	expectEqual(s.value.futureThing.a, 1)
	-- save: a profile that turned newer after we loaded is not overwritten (final save on leave included)
	expectEqual(SaveLock.save(s, "k", PlayerProfile.new(), "A", now, true, {}, nowait, guard), "newer")
	expectEqual(s.writes, 0)
	expectEqual(s.value.version, future)
	-- a current or older profile still loads and saves normally with the guard on
	local cur = fakeStore({ version = PlayerProfile.SCHEMA_VERSION, stats = { runs = 2 } })
	expectEqual(SaveLock.load(cur, "k", "A", now, {}, nowait, guard), "ok")
	expectEqual(SaveLock.save(cur, "k", PlayerProfile.new(), "A", now, false, {}, nowait, guard), "ok")
	-- migrate still drops fields it does not know (that is the contract of the older tests): the guard is what keeps a
	-- newer profile from ever reaching it, so nothing newer is trimmed
	local migrated = PlayerProfile.migrate({ version = PlayerProfile.SCHEMA_VERSION, futureThing = { a = 1 } })
	expectEqual(migrated.futureThing, nil)
	expectEqual(migrated.version, PlayerProfile.SCHEMA_VERSION)
	-- a known field of the wrong type is still repaired, not kept
	expectEqual(type(PlayerProfile.migrate({ tavernXp = "lots" }).tavernXp), "number")
end })

table.insert(tests, { name = "Load retries: about 20 s of backoff while another server holds the lease, a slow release still loads the real save, and a never released lease writes nothing", fn = function()
	local SaveLock = require(script.Parent.Parent.Engine.SaveLock)
	local FriendlyErrors = require(script.Parent.Parent.Engine.FriendlyErrors)
	local total = 0
	for _, d in ipairs(SaveLock.RETRY_DELAYS) do total = total + d end
	assert(total >= 18 and total <= 22, "the schedule totals about 20 s, got " .. total)
	assert(SaveLock.RETRY_DELAYS[#SaveLock.RETRY_DELAYS] <= 8, "no single wait is long")
	assert(FriendlyErrors.message("loading"):find("Loading your save", 1, true), "the loading line exists")
	expectEqual(FriendlyErrors.retryable("loading"), false)
	-- an injected clock the fake wait advances; the old server lets go of the lease at t = 1011 (a slow release)
	local clock = 1000
	local function now() return clock end
	local function wait(sec) clock = clock + sec end
	local function store(releaseAt)
		local f = { writes = 0, value = { stats = { runs = 5 }, sessionLock = { jobId = "OLD", t = 1000 } } }
		function f:UpdateAsync(_, fn)
			if releaseAt and clock >= releaseAt then self.value.sessionLock = nil end
			local new = fn(self.value)
			if new ~= nil then self.value = new self.writes = self.writes + 1 end
		end
		return f
	end
	local retries = {}
	local s = store(1011)
	local status, stored = SaveLock.load(s, "k", "NEW", now, SaveLock.RETRY_DELAYS, wait, nil, function(attempt) retries[#retries + 1] = attempt end)
	expectEqual(status, "ok", "the real save loads once the old server lets go")
	expectEqual(stored.stats.runs, 5, "and it is the real profile, not a blank one")
	expectEqual(s.value.sessionLock.jobId, "NEW")
	assert(#retries >= 1, "the loading callback ran before the wait")
	assert(clock - 1000 <= total, "it stopped waiting as soon as it loaded")
	-- the old server never lets go (a live lease): after the whole schedule it gives up with "locked", nothing written
	clock = 1000
	local held = store(nil)
	held.value.sessionLock.t = 1000
	status = SaveLock.load(held, "k", "NEW", now, SaveLock.RETRY_DELAYS, wait)
	expectEqual(status, "locked")
	expectEqual(held.writes, 0)
	expectEqual(held.value.stats.runs, 5)
	expectEqual(clock - 1000, total, "it waited the whole schedule")
	-- a throwing callback never breaks the load
	clock = 1000
	status = SaveLock.load(store(1003), "k", "NEW", now, SaveLock.RETRY_DELAYS, wait, nil, function() error("ui broke") end)
	expectEqual(status, "ok")
end })

table.insert(tests, { name = "Loading your save toast: inside the screen at every size, under the wordmark when wide, along the bottom edge (never over the wordmark) on phone widths", fn = function()
	local FE = require(script.Parent.Parent.Engine.FriendlyErrors)
	for _, sz in ipairs({ { 390, 844 }, { 360, 640 }, { 640, 360 }, { 844, 390 }, { 1280, 720 }, { 1506, 711 }, { 1920, 1080 } }) do
		local W, H = sz[1], sz[2]
		local r = FE.loadingRect(W, H)
		local tag = W .. "x" .. H
		assert(r.x >= 0 and r.x + r.w <= W and r.y >= 0 and r.y + r.h <= H, tag .. " inside the screen")
		assert(r.h >= 40, tag .. " tall enough to read")
		if W < 700 then
			assert(r.y >= H - 60, tag .. " along the bottom, far below the wordmark and the first rows")
		else
			assert(r.y >= math.floor(H * 0.18), tag .. " under the wordmark foot (15 percent of the height)")
		end
	end
end })

table.insert(tests, { name = "LoadingLayout: on a tall phone (390x844, 360x640) the tip takes most of the width (never a 110 px sliver) and still clears Skip", fn = function()
	local LL = require(script.Parent.Parent.Engine.LoadingLayout)
	for _, sz in ipairs({ { 390, 844 }, { 360, 640 } }) do
		local r = LL.rects(sz[1], sz[2])
		assert(r.tip.w >= sz[1] * 0.8, sz[1] .. " tip is wide enough for two lines")
		assert(r.tip.x >= 0 and r.tip.r <= sz[1], "tip on screen")
		assert(r.tip.b < r.skip.y or r.tip.r < r.skip.x, "tip clears Skip")
	end
end })

for _, t in ipairs(require(script.Parent.SecurityAuditTests)) do table.insert(tests, t) end

return tests
