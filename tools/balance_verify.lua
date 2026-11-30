--[[
	balance_verify.lua
	Balance and rules verification on the pure engine (no Roblox). Plays seeded runs Nights 1 to 12 with the
	existing bots in tools/sim (greedy = best hand, no discards; decent = also discards; builder = the smarter
	bot that chases draws) and reports clear rate per Night, Patrons owned, the money curve, which Patrons and
	Recipes show up in winning runs, and which Patrons or Boss rules look dead or decisive.

		texlua tools/balance_verify.lua collect BOT RUNS SEED OUT      one bot, Nights 1 to 12 (Endless past the win)
		texlua tools/balance_verify.lua bosses RUNS SEED OUT [PART OF] force each Boss rule on Night 5 (decent bot, runs that reach it)
		texlua tools/balance_verify.lua report FILE [FILE ...]          markdown tables from the files above

	Read only: it changes no engine number. Win means clearing the Boss Round of Night 8 (RunState.nightCap).
]]

local toolsDir = arg[0]:match("(.*)/balance_verify%.lua$") or "."
package.path = toolsDir .. "/sim/?.lua;" .. package.path
local EngineLoader = require("EngineLoader")
local Sim = require("Sim")
local E = EngineLoader.load(toolsDir .. "/../src/Shared")
Sim.init(E)

local MAX_NIGHT = 12
local SWEEP_NIGHT = 5 -- the Night the forced Boss Round is played on in the sweep (reached by about 3 in 4 decent runs)

-- ===== tiny serializer =====
local function ser(v, out)
	local t = type(v)
	if t == "table" then
		out[#out + 1] = "{"
		for k, x in pairs(v) do
			out[#out + 1] = "[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "]="
			ser(x, out)
			out[#out + 1] = ","
		end
		out[#out + 1] = "}"
	elseif t == "string" then
		out[#out + 1] = string.format("%q", v)
	else
		out[#out + 1] = tostring(v)
	end
end
local function save(path, data)
	local out = { "return " }
	ser(data, out)
	local f = assert(io.open(path, "w"))
	f:write(table.concat(out))
	f:close()
end
local function load(path)
	return assert(loadfile(path))()
end

-- ===== recording hooks (the engine and Sim stay untouched) =====
local function hook()
	for _, name in ipairs({ "useMenuRecipe", "useHouseRecipe", "useSecretRecipe" }) do
		local original = E.RunState[name]
		E.RunState[name] = function(state, id, ...)
			local ok = original(state, id, ...)
			local rec = state.simRecord
			if ok and rec then
				rec.recipes = rec.recipes or {}
				rec.recipes[id] = (rec.recipes[id] or 0) + 1
			end
			return ok
		end
	end
	-- which Patrons actually pay out: a hand counts for every seated Patron that scores, and as fired for each one that
	-- adds Chips, Mult, a Mult factor or Tips to a REAL hand (not the bot's look ahead, not the preview)
	local realState
	local playHand = E.RunState.playHand
	E.RunState.playHand = function(state, ...)
		realState = state
		local ok2, a, b, c = pcall(playHand, state, ...)
		realState = nil
		if not ok2 then error(a, 0) end
		return a, b, c
	end
	local calculate = E.Scoring.calculate
	E.Scoring.calculate = function(hand, patrons, ctx)
		local score, chips, mult, extra = calculate(hand, patrons, ctx)
		local rec = realState and realState.simRecord
		if rec and ctx and ctx.rng ~= E.Scoring.noLuck and extra and extra.breakdown then
			rec.seated = rec.seated or {}
			rec.fired = rec.fired or {}
			for _, p in ipairs(patrons) do rec.seated[p.id] = (rec.seated[p.id] or 0) + 1 end
			local seen = {}
			for _, e in ipairs(extra.breakdown) do
				local src = e.source
				if src and src.type == "patron" and not seen[src.patronId] and e.amount ~= 0 and not (e.kind == "xmult" and e.amount == 1) then
					seen[src.patronId] = true
					rec.fired[src.patronId] = (rec.fired[src.patronId] or 0) + 1
				end
			end
		end
		return score, chips, mult, extra
	end
	local shopVisit = Sim.shopVisit
	Sim.shopVisit = function(state, cfg, rng, rec)
		local before = state.tips
		local result = shopVisit(state, cfg, rng, rec)
		rec.shops = rec.shops or {}
		rec.shops[#rec.shops + 1] = { night = state.night, round = state.round, before = before, after = state.tips, owned = #state.ownedPatrons }
		return result
	end
end

local function slim(r)
	return {
		won = r.won, rounds = r.rounds, shops = r.shops, patronsBought = r.patronsBought, finalPatrons = r.finalPatrons,
		bosses = r.bosses, recipes = r.recipes, deathNight = r.deathNight, deathBoss = r.deathBoss, deathOnBoss = r.deathOnBoss,
		recipesUsed = r.recipesUsed, softLocks = r.softLocks, seated = r.seated, fired = r.fired,
	}
end

local cmd = arg[1]

if cmd == "collect" then
	hook()
	local bot, runs, seed, out = arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5]
	local cfg = { bot = bot, maxNight = MAX_NIGHT, endless = true, bank = 0, difficulty = "standard", deck = "standard" }
	local data = { bot = bot, runs = {} }
	for k = 0, runs - 1 do
		local r = Sim.runOne(cfg, seed + k)
		data.runs[#data.runs + 1] = slim(r)
	end
	save(out, data)
	print("collected " .. runs .. " " .. bot .. " runs -> " .. out)

elseif cmd == "bosses" then
	hook()
	local runs, seed, out = tonumber(arg[2]), tonumber(arg[3]), arg[4]
	local part, of = tonumber(arg[5]) or 1, tonumber(arg[6]) or 1
	local data = { bosses = {} }
	local ids = { "(natural)" }
	for _, def in ipairs(E.BossRounds.Definitions) do ids[#ids + 1] = def.id end
	for i, id in ipairs(ids) do
		if (i - 1) % of == part - 1 then
			local cfg = { bot = "decent", maxNight = SWEEP_NIGHT, bank = 0, difficulty = "standard", deck = "standard" }
			if id ~= "(natural)" then
				cfg.forceBoss, cfg.forceBossNight = id, SWEEP_NIGHT
			end
			local row = { faced = 0, cleared = 0, wrong = 0, pct = 0 }
			for k = 0, runs - 1 do
				local r = Sim.runOne(cfg, seed + k)
				for _, b in ipairs(r.bosses) do
					if b.night == SWEEP_NIGHT then
						if id ~= "(natural)" and b.id ~= id then
							row.wrong = row.wrong + 1
						end
						row.faced = row.faced + 1
						if b.cleared then row.cleared = row.cleared + 1 end
						break
					end
				end
				for _, rd in ipairs(r.rounds or {}) do
					if rd.night == SWEEP_NIGHT and rd.boss then row.pct = row.pct + rd.pct end
				end
			end
			data.bosses[id] = row
		end
	end
	save(out, data)
	print("bosses part " .. part .. "/" .. of .. " -> " .. out)

elseif cmd == "report" then
	local bots = {}
	local bossRows = {}
	for i = 2, #arg do
		local d = load(arg[i])
		if d.bot then
			local merged
			for _, b in ipairs(bots) do if b.bot == d.bot then merged = b end end
			if merged then
				for _, r in ipairs(d.runs) do merged.runs[#merged.runs + 1] = r end -- several files of one bot join (seed chunks run in parallel)
			else
				bots[#bots + 1] = d
			end
		end
		if d.bosses then
			for id, row in pairs(d.bosses) do
				local have = bossRows[id]
				if have then -- files with different seeds add up
					for k, v in pairs(row) do have[k] = (have[k] or 0) + v end
				else
					bossRows[id] = row
				end
			end
		end
	end
	local order = { random = 0, greedy = 1, decent = 2, builder = 3 }
	table.sort(bots, function(a, b) return (order[a.bot] or 9) < (order[b.bot] or 9) end)
	local out = {}
	local function add(s) out[#out + 1] = s end
	local function pct(a, b) return b > 0 and string.format("%.0f%%", a / b * 100) or "n/a" end

	add("# Balance verification (read only, no numbers changed)")
	add("")
	add("Win = clear the Boss Round of Night 8. Runs continue in Endless to Night " .. MAX_NIGHT .. ". Standard difficulty, Classic deck, stake 1. Bots: random (a legal hand, no discards: the weakest new player), greedy (best hand, no discards), decent (adds discards), builder (chases draws).")
	add("")

	-- 1. per Night clear table
	add("## Clear rate per Night (share of all runs that cleared every round of that Night)")
	add("")
	local head = "| Night |"
	local sep = "|---|"
	for _, b in ipairs(bots) do head = head .. " " .. b.bot .. " |"; sep = sep .. "---|" end
	add(head .. " Target (new player) |")
	add(sep .. "---|")
	local TARGET = { [1] = "about 80%", [2] = "about 55%", [3] = "about 35%" }
	local nightStats = {}
	for bi, b in ipairs(bots) do
		local per = {}
		for n = 1, MAX_NIGHT do per[n] = { reached = 0, cleared = 0, shopOwned = 0, shopN = 0, before = 0, after = 0, boss = 0, bossClr = 0 } end
		for _, r in ipairs(b.runs) do
			local byNight = {}
			for _, rd in ipairs(r.rounds or {}) do
				local p = byNight[rd.night] or { all = true }
				byNight[rd.night] = p
				p.all = p.all and rd.cleared
				if rd.boss then per[rd.night].boss = per[rd.night].boss + 1; if rd.cleared then per[rd.night].bossClr = per[rd.night].bossClr + 1 end end
			end
			for n, p in pairs(byNight) do
				per[n].reached = per[n].reached + 1
				if p.all then per[n].cleared = per[n].cleared + 1 end
			end
			-- last shop of the Night = Patrons at the boss
			local lastShop = {}
			for _, s in ipairs(r.shops or {}) do lastShop[s.night] = s end
			for n, s in pairs(lastShop) do per[n].shopOwned = per[n].shopOwned + s.owned; per[n].shopN = per[n].shopN + 1 end
			for _, s in ipairs(r.shops or {}) do
				per[s.night].before = per[s.night].before + s.before
				per[s.night].after = per[s.night].after + s.after
				per[s.night].cnt = (per[s.night].cnt or 0) + 1
			end
		end
		nightStats[bi] = per
	end
	for n = 1, MAX_NIGHT do
		local line = "| " .. n .. " |"
		for bi, b in ipairs(bots) do
			line = line .. " " .. pct(nightStats[bi][n].cleared, #b.runs) .. " |"
		end
		add(line .. " " .. (TARGET[n] or "falling to hard") .. " |")
	end
	add("")
	add("Share of runs that reached each Night and then cleared it (conditional clear rate), per bot:")
	add("")
	add(head:gsub("Night", "Night") .. " |")
	add(sep .. "---|")
	for n = 1, MAX_NIGHT do
		local line = "| " .. n .. " |"
		for bi in ipairs(bots) do line = line .. " " .. pct(nightStats[bi][n].cleared, nightStats[bi][n].reached) .. " (" .. nightStats[bi][n].reached .. ") |" end
		add(line .. " |")
	end
	add("")
	for bi, b in ipairs(bots) do
		local wins = 0
		for _, r in ipairs(b.runs) do if r.won then wins = wins + 1 end end
		add(string.format("- %s: %d runs, win rate (Night 8 boss) %s.", b.bot, #b.runs, pct(wins, #b.runs)))
	end
	add("")

	-- spikes: Night to Night drop in conditional clear rate bigger than 25 points
	add("## Difficulty spikes (conditional clear rate drops more than 20 points from the Night before)")
	add("")
	local anySpike = false
	for bi, b in ipairs(bots) do
		for n = 2, MAX_NIGHT do
			local a, c = nightStats[bi][n - 1], nightStats[bi][n]
			if a.reached >= 20 and c.reached >= 20 then
				local ra, rc = a.cleared / a.reached, c.cleared / c.reached
				if ra - rc > 0.20 then
					anySpike = true
					add(string.format("- %s: Night %d to %d, %.0f%% to %.0f%%.", b.bot, n - 1, n, ra * 100, rc * 100))
				end
			end
		end
	end
	if not anySpike then add("- none") end
	add("")

	-- deaths: where runs end (Night, Boss Round or not)
	add("## Where runs end (share of all runs, by Night; boss = died in the Boss Round)")
	add("")
	local dh = "| Night |"
	local ds = "|---|"
	for _, b in ipairs(bots) do dh = dh .. " " .. b.bot .. " boss | " .. b.bot .. " other |"; ds = ds .. "---|---|" end
	add(dh)
	add(ds)
	for n = 1, MAX_NIGHT do
		local line = "| " .. n .. " |"
		for _, b in ipairs(bots) do
			local boss, other = 0, 0
			for _, r in ipairs(b.runs) do
				if r.deathNight == n then if r.deathOnBoss then boss = boss + 1 else other = other + 1 end end
			end
			line = line .. " " .. pct(boss, #b.runs) .. " | " .. pct(other, #b.runs) .. " |"
		end
		add(line)
	end
	add("")

	-- 2. Patrons owned and money
	for bi, b in ipairs(bots) do
		add("## " .. b.bot .. ": Patrons owned and money by Night")
		add("")
		add("| Night | Patrons owned (after last shop) | Tips on shop arrival (avg per visit) | Tips after shopping | Boss Round cleared |")
		add("|---|---|---|---|---|")
		for n = 1, MAX_NIGHT do
			local s = nightStats[bi][n]
			if s.shopN > 0 then
				add(string.format("| %d | %.2f | %.1f | %.1f | %s |", n, s.shopOwned / s.shopN, s.before / math.max(1, s.cnt or 1), s.after / math.max(1, s.cnt or 1), pct(s.bossClr, s.boss)))
			end
		end
		add("")
	end

	-- 3. Patron table (all bots pooled, plus per bot win rate)
	local patronIds = {}
	for _, def in ipairs(E.Patrons.Definitions) do patronIds[#patronIds + 1] = def.id end
	local pooled = {}
	local totalRuns, totalWins = 0, 0
	for _, b in ipairs(bots) do
		for _, r in ipairs(b.runs) do
			totalRuns = totalRuns + 1
			if r.won then totalWins = totalWins + 1 end
			for _, id in ipairs(patronIds) do
				local e = pooled[id] or { with = 0, withWin = 0 }
				pooled[id] = e
				if r.patronsBought[id] then e.with = e.with + 1; if r.won then e.withWin = e.withWin + 1 end end
			end
		end
	end
	add("## Patrons: appearance in runs and winning runs (all bots pooled, " .. totalRuns .. " runs, " .. totalWins .. " wins)")
	add("")
	add("Bought = runs where the bot bought it. Share of wins = how many winning runs held it. Lift = win rate when bought minus win rate when not.")
	add("")
	add("| Patron | Bought | Win rate when bought | Share of winning runs | Lift (points) | Flag |")
	add("|---|---|---|---|---|---|")
	local rows = {}
	for _, id in ipairs(patronIds) do
		local e = pooled[id]
		local without = totalRuns - e.with
		local wr = e.with > 0 and e.withWin / e.with or 0
		local wo = without > 0 and (totalWins - e.withWin) / without or 0
		local lift = (wr - wo) * 100
		local flag = ""
		if e.with == 0 then
			flag = "NEVER BOUGHT"
		elseif e.with >= 40 and lift < 0 and lift > -3 then
			flag = "dead (no lift)"
		elseif e.with >= 40 and lift <= -3 then
			flag = "NEGATIVE lift"
		elseif e.with >= 25 and lift >= 25 then
			flag = "decisive"
		elseif e.with >= 25 and wr >= 0.85 and totalWins / totalRuns < 0.6 then
			flag = "always wins"
		end
		rows[#rows + 1] = { id = id, e = e, wr = wr, lift = lift, flag = flag, share = totalWins > 0 and e.withWin / totalWins or 0 }
	end
	table.sort(rows, function(a, b) if a.e.with ~= b.e.with then return a.e.with > b.e.with end return a.id < b.id end)
	for _, r in ipairs(rows) do
		add(string.format("| %s | %d | %s | %.0f%% | %+.1f | %s |", r.id, r.e.with, r.e.with > 0 and string.format("%.0f%%", r.wr * 100) or "n/a", r.share * 100, r.lift, r.flag))
	end
	add("")

	-- 3b. Patron fire rate: dead (never pays while seated) or always on
	local fire = {}
	for _, b in ipairs(bots) do
		for _, r in ipairs(b.runs) do
			for id, n in pairs(r.seated or {}) do
				local e = fire[id] or { seated = 0, fired = 0 }
				fire[id] = e
				e.seated = e.seated + n
				e.fired = e.fired + ((r.fired or {})[id] or 0)
			end
		end
	end
	add("## Patron fire rate: share of real scored hands where the seated Patron paid out (runs that recorded it)")
	add("")
	add("| Patron | Hands seated | Fired | Fire rate | Flag |")
	add("|---|---|---|---|---|")
	local frows = {}
	for _, id in ipairs(patronIds) do
		local e = fire[id] or { seated = 0, fired = 0 }
		local rate = e.seated > 0 and e.fired / e.seated or 0
		local flag = ""
		local def = E.Patrons.getById(id)
		if e.seated == 0 then flag = "NEVER SEATED"
		elseif e.seated >= 100 and e.fired == 0 and def and def.onRoundWin then flag = "pays at round end (not a scoring Patron)"
		elseif e.seated >= 100 and e.fired == 0 and id == "nest_egg" then flag = "pays at round end (interest cap)"
		elseif e.seated >= 100 and e.fired == 0 then flag = "DEAD (never pays)"
		elseif e.seated >= 100 and rate < 0.10 then flag = "rarely pays"
		elseif e.seated >= 100 and rate > 0.97 then flag = "always on" end
		frows[#frows + 1] = { id = id, e = e, rate = rate, flag = flag }
	end
	table.sort(frows, function(a, b) if a.rate ~= b.rate then return a.rate < b.rate end return a.id < b.id end)
	for _, r in ipairs(frows) do
		add(string.format("| %s | %d | %d | %.0f%% | %s |", r.id, r.e.seated, r.e.fired, r.rate * 100, r.flag))
	end
	add("")

	-- 4. Recipes
	local recipes = {}
	for _, b in ipairs(bots) do
		for _, r in ipairs(b.runs) do
			for id, n in pairs(r.recipes or {}) do
				local e = recipes[id] or { runs = 0, uses = 0, winRuns = 0 }
				recipes[id] = e
				e.runs = e.runs + 1; e.uses = e.uses + n
				if r.won then e.winRuns = e.winRuns + 1 end
			end
		end
	end
	local recList = {}
	for id, e in pairs(recipes) do recList[#recList + 1] = { id = id, e = e } end
	table.sort(recList, function(a, b) if a.e.runs ~= b.e.runs then return a.e.runs > b.e.runs end return a.id < b.id end)
	add("## Recipes used (all bots pooled)")
	add("")
	add("| Recipe | Runs using it | Total uses | Win rate when used | Share of winning runs |")
	add("|---|---|---|---|---|")
	for _, r in ipairs(recList) do
		add(string.format("| %s | %d | %d | %s | %s |", r.id, r.e.runs, r.e.uses, pct(r.e.winRuns, r.e.runs), pct(r.e.winRuns, totalWins)))
	end
	add("")

	-- 5. natural boss encounters
	local bossNat = {}
	for _, b in ipairs(bots) do
		for _, r in ipairs(b.runs) do
			for _, x in ipairs(r.bosses or {}) do
				local e = bossNat[x.id] or { faced = 0, cleared = 0 }
				bossNat[x.id] = e
				e.faced = e.faced + 1
				if x.cleared then e.cleared = e.cleared + 1 end
			end
		end
	end
	add("## Boss rules met in the runs above (natural draws, all bots pooled)")
	add("")
	add("| Boss | Faced | Cleared |")
	add("|---|---|---|")
	local bl = {}
	for id, e in pairs(bossNat) do bl[#bl + 1] = { id = id, e = e } end
	table.sort(bl, function(a, b) return a.e.cleared / a.e.faced < b.e.cleared / b.e.faced end)
	for _, x in ipairs(bl) do add(string.format("| %s | %d | %s |", x.id, x.e.faced, pct(x.e.cleared, x.e.faced))) end
	add("")

	-- 6. forced boss sweep
	if next(bossRows) then
		local base = bossRows["(natural)"]
		local baseRate = base and base.faced > 0 and base.cleared / base.faced or nil
		add("## Boss rule sweep: each rule forced on Night 5 (decent bot, natural runs that reach the Boss Round)")
		add("")
		if baseRate then add(string.format("Baseline (natural boss mix): %s of %d.", pct(base.cleared, base.faced), base.faced)) add("") end
		add("| Boss | Faced | Cleared | Avg score over target | Flag |")
		add("|---|---|---|---|---|")
		local list = {}
		for id, row in pairs(bossRows) do if id ~= "(natural)" then list[#list + 1] = { id = id, row = row } end end
		table.sort(list, function(a, b) local ra, rb = a.row.cleared / math.max(1, a.row.faced), b.row.cleared / math.max(1, b.row.faced) if ra ~= rb then return ra < rb end return a.id < b.id end)
		for _, x in ipairs(list) do
			local r = x.row
			local rate = r.cleared / math.max(1, r.faced)
			local flag = ""
			if r.wrong > 0 then flag = "FORCE MISMATCH " .. r.wrong
			elseif r.faced >= 30 and rate >= 0.999 then flag = "never decisive (dead?)"
			elseif r.faced >= 30 and rate <= 0.15 then flag = "near impossible (broken?)"
			elseif r.faced >= 30 and baseRate and rate <= baseRate - 0.35 then flag = "spike" end
			add(string.format("| %s | %d | %s | %.0f%% | %s |", x.id, r.faced, pct(r.cleared, r.faced), r.pct / math.max(1, r.faced) * 100, flag))
		end
		add("")
	end
	print(table.concat(out, "\n"))
else
	print("usage: collect BOT RUNS SEED OUT | bosses RUNS SEED OUT [PART OF] | report FILE...")
end
