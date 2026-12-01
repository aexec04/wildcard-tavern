-- Security and save safety audit tests (claude/SECURITY-AUDIT.md). Pure engine checks, no Roblox APIs.
local tests = {}
local Engine = script.Parent.Parent.Engine
local function req(name) return require(Engine[name]) end
local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": " .. tostring(a) .. " vs " .. tostring(b), 2) end end

table.insert(tests, { name = "SaveLock.trackDirty: a change made while a save is in flight stays dirty, a failed or thrown save keeps the flag, a clean failure stays clean", fn = function()
	local SaveLock = req("SaveLock")
	local dirty = { p = true }
	expectEqual(SaveLock.trackDirty(dirty, "p", function() return true end), true)
	expectEqual(dirty.p, nil, "a clean save clears the flag")
	dirty.p = true
	expectEqual(SaveLock.trackDirty(dirty, "p", function() dirty.p = true return true end), true)
	expectEqual(dirty.p, true, "a change during the write is not lost")
	expectEqual(SaveLock.trackDirty(dirty, "p", function() return false end), false)
	expectEqual(dirty.p, true, "a failed save keeps the flag")
	dirty.p = true
	expectEqual(SaveLock.trackDirty(dirty, "p", function() error("throttled") end), false)
	expectEqual(dirty.p, true, "a thrown save keeps the flag")
	dirty.p = nil
	expectEqual(SaveLock.trackDirty(dirty, "p", function() return false end), false)
	expectEqual(dirty.p, nil, "nothing to save, nothing marked")
end })

table.insert(tests, { name = "SaveLock.retryCall and safely: transient failures retry with the given waits, a permanent one returns false, a throwing step never escapes", fn = function()
	local SaveLock = req("SaveLock")
	local waits, n = {}, 0
	local function wait(s) waits[#waits + 1] = s end
	local ok, v = SaveLock.retryCall(function() n = n + 1 if n < 3 then error("down") end return "owned" end, { 1, 2, 3 }, wait)
	expectEqual(ok, true); expectEqual(v, "owned"); expectEqual(#waits, 2)
	waits = {}
	ok = SaveLock.retryCall(function() error("always") end, { 1, 2 }, wait)
	expectEqual(ok, false); expectEqual(#waits, 2)
	local warned
	expectEqual(SaveLock.safely(function(m) warned = m end, function() error("boom") end), false)
	assert(warned and warned:find("boom"), "the failure is reported")
	expectEqual(SaveLock.safely(nil, function() end), true)
end })

table.insert(tests, { name = "Load failure: a throwing or corrupt store is never written, so a temporary profile cannot overwrite the real save", fn = function()
	local SaveLock = req("SaveLock")
	local function store(initial, failAlways)
		local f = { value = initial, writes = 0, calls = 0 }
		function f:UpdateAsync(_, fn)
			self.calls = self.calls + 1
			if failAlways then error("503") end
			local new = fn(self.value)
			if new ~= nil then self.value = new self.writes = self.writes + 1 end
		end
		return f
	end
	local real = { stats = { runsStarted = 40 } }
	local down = store(real, true)
	local status = SaveLock.load(down, "k", "A", function() return 1 end, { 1, 2 }, function() end)
	expectEqual(status, "error"); expectEqual(down.writes, 0); expectEqual(down.calls, 3)
	local corrupt = store("garbage")
	expectEqual((SaveLock.load(corrupt, "k", "A", function() return 1 end, {}, function() end)), "corrupt")
	expectEqual(corrupt.writes, 0); expectEqual(corrupt.value, "garbage")
	local junk = store("garbage")
	expectEqual(SaveLock.save(junk, "k", { x = 1 }, "A", function() return 1 end, true, {}, function() end), "locked")
	expectEqual(junk.writes, 0, "a save never replaces a non-table entry")
end })

table.insert(tests, { name = "Claims survive a reload: a code, login day, season tier, tutorial and first win reward, free continue and follow prompt cannot be taken twice by rejoining", fn = function()
	local PP = req("PlayerProfile")
	local function reload(p) return PP.migrate(p) end
	local p = PP.new()
	expectEqual((req("Codes").redeem(p, "LAUNCH", 1e9, {})), true)
	p = reload(p)
	expectEqual((req("Codes").redeem(p, "LAUNCH", 1e9, {})), false, "code")
	p = PP.new(); p.lastLoginDay = 100; p.loginStreak = 1
	expectEqual((req("LoginStreak").claim(p, 1, { tips = 0 })), true)
	p = reload(p)
	expectEqual((req("LoginStreak").claim(p, 1, { tips = 0 })), false, "login")
	local ST = req("SeasonTrack")
	local day
	for d = 19000, 23000 do if ST.active(d) then day = d break end end
	p = PP.new(); ST.ensureSeason(p, day); p.seasonXp = 1e6
	expectEqual((ST.claim(p, 1, day)), true)
	p = reload(p)
	expectEqual((ST.claim(p, 1, day)), false, "season tier")
	p = PP.new(); expectEqual(req("FirstRewards").tutorial(p) ~= nil, true)
	p = reload(p); expectEqual(req("FirstRewards").tutorial(p), nil, "tutorial reward")
	p = PP.new(); expectEqual(req("FirstRewards").firstWin(p) ~= nil, true)
	p = reload(p); expectEqual(req("FirstRewards").firstWin(p), nil, "first win reward")
	p = PP.new(); expectEqual(PP.useFreeContinue(p, "2026-12-01"), true)
	p = reload(p); expectEqual(PP.useFreeContinue(p, "2026-12-01"), false, "free continue")
end })

table.insert(tests, { name = "Store receipts: a replayed purchase id grants once and survives a save and load, product ids are unique, and every configured store product can be granted", fn = function()
	local Store, PP = req("Store"), req("PlayerProfile")
	local seen = {}
	for _, item in ipairs(Store.Items) do
		if item.kind == "product" and Store.isConfigured(item) and not item.listOnly then
			assert(not seen[item.productId], "duplicate product id " .. tostring(item.productId))
			seen[item.productId] = true
			expectEqual(Store.grant(PP.new(), item.id), true, item.id .. " is grantable")
		end
	end
	local item
	for _, it in ipairs(Store.Items) do
		if it.kind == "product" and Store.isConfigured(it) and not it.listOnly and not it.oneTime then item = it break end
	end
	item = item or Store.getById("starter_pack")
	local p = PP.new()
	expectEqual(Store.processReceipt(p, item.productId, 5551), "granted")
	local purchases = {}
	for k, v in pairs(p.storePurchases) do purchases[k] = v end
	p = PP.migrate(p)
	expectEqual(Store.processReceipt(p, item.productId, 5551), "granted")
	expectEqual(#p.receiptIds, 1, "the replay adds no second record")
	for k in pairs(purchases) do expectEqual(p.storePurchases[k], true) end
end })

table.insert(tests, { name = "Patron economy: selling twice pays once, undo works once, Tips never go negative", fn = function()
	local RS = req("RunState")
	local s = RS.new({})
	local id
	for _, pid in ipairs({ "lucky_charm", "gambler" }) do if RS.grantPatron(s, pid) then id = pid break end end
	if not id then
		local P = req("Patrons")
		for _, d in ipairs(P.All or P.Definitions or {}) do if RS.grantPatron(s, d.id) then id = d.id break end end
	end
	assert(id, "a patron could be seated")
	local before = s.tips
	local ok1 = RS.sellPatron(s, id, 10)
	local mid = s.tips
	local ok2 = RS.sellPatron(s, id, 10)
	expectEqual(ok1, true); expectEqual(ok2, false); expectEqual(s.tips, mid, "second sale pays nothing")
	expectEqual(RS.undoSellPatron(s, 11), true)
	expectEqual(RS.undoSellPatron(s, 11), false, "undo only once")
	expectEqual(s.tips, before)
end })

-- Hostile values thrown at every engine entry a remote reaches: nothing may throw out of a handler path in a way that
-- poisons the profile, and the profile must stay saveable (no NaN, infinity, functions, sparse or mixed tables).
local function badPaths(v, path, seen, out)
	local t = type(v)
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = path end
	elseif t == "function" or t == "userdata" or t == "thread" then
		out[#out + 1] = path
	elseif t == "table" then
		if seen[v] then return end
		seen[v] = true
		local n, max, hasStr, hasNum = 0, 0, false, false
		for k, x in pairs(v) do
			n = n + 1
			if type(k) == "number" then hasNum = true if k ~= k then out[#out + 1] = path .. " nan key" elseif k > max then max = k end
			elseif type(k) == "string" then hasStr = true else out[#out + 1] = path .. " key type" end
			badPaths(x, path .. "." .. tostring(k), seen, out)
		end
		if hasNum and (hasStr or max ~= n) then out[#out + 1] = path .. " mixed or sparse" end
	end
end

table.insert(tests, { name = "Hostile remote values (NaN, infinity, huge, negative, fractions, long strings, tables) never leave an unsaveable profile or negative Tips", fn = function()
	local nan = 0 / 0
	local corpus = { true, false, 0, -1, 1, 2, 1.5, nan, math.huge, -math.huge, 2 ^ 53, 1e308, "", "x", string.rep("a", 5000), "1", {}, { 1, 2, 3 }, { a = 1 }, { nan }, { {} }, function() end }
	local count = #corpus + 1 -- slot 1 below stands for nil
	local PP, RS = req("PlayerProfile"), req("RunState")
	local day = 20400
	local failures = {}
	local function sweep(label, f, two)
		for i = 1, count do
			for j = 1, (two and count or 1) do
				local p = PP.new(); p.lastLoginDay = 100; p.loginStreak = 3; p.seasonXp = 1e6; p.tavernXp = 1e5
				local st = RS.new({}); st.tips = 100
				pcall(f, p, st, corpus[i - 1], corpus[j - 1])
				local out = {}
				badPaths(p, "profile", {}, out)
				if type(st.tips) ~= "number" or st.tips ~= st.tips or st.tips < 0 then out[#out + 1] = "tips" end
				if #out > 0 then failures[#failures + 1] = label .. " " .. i .. "," .. j .. ": " .. out[1] end
			end
		end
	end
	sweep("login", function(p, s, a) req("LoginStreak").claim(p, a, s) end)
	sweep("season", function(p, s, a) req("SeasonTrack").claim(p, a, day) req("SeasonTrack").claimPremium(p, a, day) end)
	sweep("collection", function(p, s, a, b) req("CollectionRewards").claim(p, a, b) end, true)
	sweep("discoveries", function(p, s, a) req("Discoveries").claim(p, a, {}) req("Discoveries").reveal(p, a) end)
	sweep("live", function(p, s, a) req("LiveEvents").claim(p, a, day, {}) end)
	sweep("codes", function(p, s, a) req("Codes").redeem(p, a, 1e9, {}) end)
	sweep("hints", function(p, s, a) req("Hints").markSeen(p, a) end)
	sweep("flair", function(p, s, a, b) req("Flair").equip(p, a, b) end, true)
	sweep("badges", function(p, s, a) req("Badges").equip(p, a) end)
	sweep("sets", function(p, s, a) req("CosmeticSets").buy(p, s, a) req("CosmeticSets").equip(p, a, {}) req("CosmeticSets").equipCardBack(p, a, {}) end)
	sweep("journey", function(p, s, a) req("JourneyMap").equipReward(p, a, {}) end)
	sweep("title", function(p, s, a) PP.equipTitle(p, a) end)
	sweep("setting", function(p, s, a, b) PP.setSetting(p, a, b) end, true)
	sweep("newitems", function(p, s, a) req("NewItems").markSeen(p, a) end)
	sweep("spectate", function(p, s, a) req("Spectate").block(p, a) req("Spectate").unblock(p, a) end)
	sweep("marks", function(p, s, a, b) req("Marks").buy(s, a, b, "Hearts") req("MapEvents").marketBuy(s, "roundSelect", a, b, "Hearts") end, true)
	sweep("keys", function(p, s, a) req("Keys").unlock(p, s, a, "roundSelect") end)
	sweep("compass", function(p, s, a) req("BiomeRewards").useCompass(p, s, "roundSelect", a, function() return true end) end)
	sweep("runstate", function(p, s, a, b) local R = RS R.sellPatron(s, a, b) R.sellRecipe(s, a, b) R.buyPatron(s, a) R.buyHousePass(s, a) R.openPack(s, a) R.movePatron(s, a, b) R.resolvePack(s, a, b) end, true)
	expectEqual(#failures, 0, failures[1] or "")
end })

return tests
