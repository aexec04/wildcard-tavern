--[[
	test_balance_bands.lua
	Pins the Night 8 to 12 clear-rate bands (decent bot, seeds 1 to 300, endless on) and a Patron lift floor for the Patrons
	reworked in the Dec 1 balance pass. Slow (about 5 minutes at the default 300 seeds, 150 s per 100), so it is not part of run_tests_local. Usage:
		SIM_LUA=texlua texlua tools/test_balance_bands.lua [--quick] [--seeds N]
	Cleared rate = runs that cleared the Night / runs that reached it. Bands are wide on purpose (Night 10 to 12 hold 10 to 70 runs).
]]
local toolsDir = arg[0]:match("(.*)/test_balance_bands%.lua$") or "."
package.path = toolsDir .. "/sim/?.lua;" .. package.path
local EngineLoader = require("EngineLoader")
local Sim = require("Sim")
local Report = require("Report")
Sim.init(EngineLoader.load(toolsDir .. "/../src/Shared"))
local failed = 0
local function check(name, ok, detail)
	print(string.format("  [%s] %s%s", ok and "PASS" or "FAIL", name, detail and (" -- " .. detail) or ""))
	if not ok then failed = failed + 1 end
end
local function cfg(extra)
	local c = { bot = "decent", maxNight = 12, bank = 0, difficulty = "standard", deck = "standard", endless = true }
	for k, v in pairs(extra or {}) do c[k] = v end
	c.forceBossNight = c.bossNight
	return c
end
local reached, cleared = {}, {}
local SEEDS = tonumber(table.concat(arg, " "):match("%-%-seeds (%d+)")) or 300
for seed = 1, SEEDS do
	local byNight = {}
	for _, r in ipairs(Sim.runOne(cfg(), seed).rounds or {}) do
		local n = byNight[r.night] or { rounds = 0, ok = 0 }
		n.rounds, n.ok = n.rounds + 1, n.ok + (r.cleared and 1 or 0)
		byNight[r.night] = n
	end
	for night, n in pairs(byNight) do
		reached[night] = (reached[night] or 0) + 1
		if n.ok == n.rounds and n.rounds >= 3 then cleared[night] = (cleared[night] or 0) + 1 end
	end
end
local bands = { [8] = { 52, 75 }, [9] = { 33, 60 }, [10] = { 20, 60 }, [11] = { 0, 55 } }
for night = 1, 6 do bands[night] = night <= 3 and { 93, 100 } or night == 4 and { 90, 100 } or night == 5 and { 75, 92 } or { 62, 80 } end
for night, band in pairs(bands) do
	local pct = 100 * (cleared[night] or 0) / math.max(1, reached[night] or 0)
	check(string.format("Night %d clear rate %.1f%% in %d to %d", night, pct, band[1], band[2]), pct >= band[1] and pct <= band[2])
end
if not table.concat(arg, " "):find("--quick", 1, true) then
	-- lift floor: with the Patron seated from the start, mean rounds cleared must not fall under the plain run's (150 runs, seed 1001 on)
	local function meanRounds(extra)
		local recs = {}
		for i = 0, 149 do recs[#recs + 1] = Sim.runOne(cfg(extra), 1001 + i) end
		return Report.aggregate(recs).meanRounds
	end
	local control = meanRounds({ endless = false, maxNight = 10 })
	for _, id in ipairs({ "all_matching", "threes_company", "express_line", "discard_special", "the_apprentice" }) do
		local lift = meanRounds({ endless = false, maxNight = 10, forcePatron = id }) - control
		check(id .. " lift floor", lift >= 0.1, string.format("%+.2f rounds", lift))
	end
end
print(failed == 0 and "all balance bands hold" or (failed .. " FAILED"))
os.exit(failed == 0 and 0 or 1)
