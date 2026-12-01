--[[
	SaveLock.lua
	A lease stored inside the saved profile so two servers never overwrite each other's progress, plus the
	retry schedule for loading. Pure Lua, no Roblox APIs (the server passes game.JobId and os.time()).

	  * A server claims a profile on load (UpdateAsync writes `sessionLock = { jobId, t }`).
	  * Every save is also an UpdateAsync that refuses to write when another LIVE lock is on the stored copy.
	  * A lock older than LEASE seconds is stale (the server crashed) and may be taken over.
	  * The final save on leave writes `sessionLock = nil` so the next server can claim at once.
]]

local SaveLock = {}

SaveLock.LEASE = 300 -- seconds; autosave runs every 120s, so a live server always renews well inside this
-- Seconds to wait before attempts 2 to 7 of a load: 21 s in all, so a server hop where the old server is slow to release
-- the lease (or a slow DataStore) still ends with the real save loaded instead of an unsaved session.
SaveLock.RETRY_DELAYS = { 1, 2, 3, 4, 5, 6 }
SaveLock.RENEW_EVERY = 75 -- seconds between lease renewals while a player is in the server (well under LEASE)
SaveLock.RENEW_JITTER = 15 -- +/- seconds, so every player on a server does not renew in the same second
SaveLock.SAVE_RETRY_DELAYS = { 1, 2 } -- seconds to wait before attempts 2 and 3 of the final save on leave or shutdown

-- May this server read-and-claim the stored profile? `stored` is whatever the DataStore returned (nil for a new player).
function SaveLock.canClaim(stored, jobId, now)
	if type(stored) ~= "table" then
		return true
	end
	local lock = stored.sessionLock
	if type(lock) ~= "table" then
		return true
	end
	if lock.jobId == jobId then
		return true
	end
	if type(lock.t) ~= "number" or now - lock.t > SaveLock.LEASE then
		return true
	end
	return false
end

-- A shallow copy of `profile` ready to write, holding the lock (or no lock when `release` is true).
function SaveLock.stamp(profile, jobId, now, release)
	local out = {}
	for k, v in pairs(profile) do
		out[k] = v
	end
	if release then
		out.sessionLock = nil
	else
		out.sessionLock = { jobId = jobId, t = now }
	end
	return out
end

SaveLock.MIN_SAVE_GAP = 15 -- seconds; a timer or event save sooner than this after the last good one is skipped (the profile stays dirty)

-- Pure helper for the throttle: may a non-final save run now? `force` (store receipts) and `release` (leaving) always may.
function SaveLock.mayWrite(lastSaveAt, now, release, force)
	if release == true or force == true or type(lastSaveAt) ~= "number" then
		return true
	end
	return now - lastSaveAt >= SaveLock.MIN_SAVE_GAP or now < lastSaveAt
end

-- Claims the stored profile through `store:UpdateAsync` (anything with that method, so a fake works in tests).
-- Returns status, stored: "ok" (stored may be nil for a new player), "locked" (a live server holds it),
-- "corrupt" (an entry exists but is not a table: never overwritten) or "error" (every attempt threw).
-- `delays` are the waits before each retry, `wait` the sleep function.
-- `guard` (optional) is called with the stored table and may return a reason string (for example "newer": written by a
-- newer build); the load then returns that reason, claims nothing and writes nothing.
-- `onRetry(attempt, status)` (optional) is called before each wait, so the server can show "Loading your save".
function SaveLock.load(store, key, jobId, now, delays, wait, guard, onRetry)
	local status, stored = "locked", nil
	for attempt = 1, #delays + 1 do
		local claimed, corrupt, old0, blocked = false, false, nil, nil
		local ok = pcall(function()
			store:UpdateAsync(key, function(old)
				old0, corrupt = old, old ~= nil and type(old) ~= "table"
				if corrupt then
					return nil -- keep whatever is there; a blank profile must not replace it
				end
				local why = guard and guard(old)
				if why then
					blocked = why
					return nil
				end
				if SaveLock.canClaim(old, jobId, now()) then
					claimed = true
					local out = {}
					if type(old) == "table" then
						for k, v in pairs(old) do out[k] = v end
					end
					out.sessionLock = { jobId = jobId, t = now() }
					return out
				end
				return nil
			end)
		end)
		if ok and claimed then
			return "ok", old0
		elseif ok and corrupt then
			return "corrupt", nil
		elseif ok and blocked then
			return blocked, nil
		end
		status = ok and "locked" or "error"
		if attempt <= #delays then
			if onRetry then
				pcall(onRetry, attempt, status)
			end
			wait(delays[attempt])
		end
	end
	return status, stored
end

-- Seconds to wait before the next lease renewal; `rand` is a number in [0, 1) (math.random() on the server). 60 to 90.
function SaveLock.renewDelay(rand)
	rand = type(rand) == "number" and math.max(0, math.min(1, rand)) or 0.5
	return SaveLock.RENEW_EVERY - SaveLock.RENEW_JITTER + 2 * SaveLock.RENEW_JITTER * rand
end

-- Refreshes the lease time on the STORED copy without writing the in-memory profile (an idle player has nothing new to
-- save, and a renewal must never overwrite what another writer stored). Returns "ok", "lost" (the stored lease is not
-- ours any more: another server claimed or wrote the profile, so this server must stop saving) or "error" (the call threw;
-- try again next tick).
function SaveLock.renew(store, key, jobId, now)
	local held = false
	local ok = pcall(function()
		store:UpdateAsync(key, function(old)
			local lock = type(old) == "table" and old.sessionLock or nil
			if type(lock) ~= "table" or lock.jobId ~= jobId then
				return nil
			end
			held = true
			local out = {}
			for k, v in pairs(old) do out[k] = v end
			out.sessionLock = { jobId = jobId, t = now() }
			return out
		end)
	end)
	if not ok then
		return "error"
	end
	return held and "ok" or "lost"
end

-- Writes `profile` (stamped with the lease, or released). Returns "ok", "locked" (another live server owns it:
-- nothing written) or "error" (every attempt threw, caller keeps the profile dirty).
-- `guard` as in load: a stored profile the guard rejects ("newer") is never overwritten and "newer" is returned.
function SaveLock.save(store, key, profile, jobId, now, release, delays, wait, guard)
	local written, ok, blocked = false, false, nil
	for attempt = 1, #delays + 1 do
		ok = pcall(function()
			store:UpdateAsync(key, function(old)
				if type(old) ~= "nil" and type(old) ~= "table" then
					return nil
				end
				local why = guard and guard(old)
				if why then
					blocked = why
					return nil
				end
				if not SaveLock.canClaim(old, jobId, now()) then
					return nil
				end
				written = true
				return SaveLock.stamp(profile, jobId, now(), release == true)
			end)
		end)
		if ok or attempt > #delays then
			break
		end
		wait(delays[attempt])
	end
	if ok and written then
		return "ok"
	end
	if ok and blocked then
		return blocked
	end
	return ok and "locked" or "error"
end

-- Runs `doSave` (returns true when the write landed) around a dirty flag. The flag is cleared BEFORE the write, so anything
-- that changes the profile while the write is in flight sets it again and is saved next time (clearing it after the write
-- used to lose that change). A failed or thrown save puts the flag back if it was set. Returns true only when saved.
function SaveLock.trackDirty(dirty, key, doSave)
	local was = dirty[key]
	dirty[key] = nil
	local ok, saved = pcall(doSave)
	if ok and saved == true then
		return true
	end
	if was then
		dirty[key] = true
	end
	return false
end

-- Calls `fn` (inside pcall) until it succeeds, waiting delays[i] between attempts. Returns true, value or false, lastError.
function SaveLock.retryCall(fn, delays, wait)
	local ok, value
	for attempt = 1, #delays + 1 do
		ok, value = pcall(fn)
		if ok then
			return true, value
		end
		if attempt <= #delays then
			wait(delays[attempt])
		end
	end
	return false, value
end

-- pcall that reports instead of throwing: one bad save must not stop a loop or skip the cleanup after it.
function SaveLock.safely(warnFn, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and warnFn then
		pcall(warnFn, tostring(err))
	end
	return ok
end

return SaveLock
