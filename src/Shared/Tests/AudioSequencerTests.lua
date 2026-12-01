--[[
	Shared/Tests/AudioSequencerTests.lua
	Tests for Engine/AudioSequencer (the one owner of the order of the win sound, the Shop sting and the music beds): a win then the
	Shop never overlaps, a fast skip cancels the win sound, one music track at a time, Fast Forward scales the timings, Calm mode still
	never overlaps. Pure, no Roblox. Registered by one line in EngineTests.lua.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function ok(c, msg) if not c then error(msg or "expected true", 2) end end
local function near(a, b, msg) if math.abs(a - b) > 1e-9 then error((msg or "expected near") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

-- a tiny player: a win sound is audible from `start` until the earlier of its end and its fade; the shop starts when released
local function simulate(seq, G, winLen, shopAskedAt, fast)
	seq:noteWin("round_clear", 0, winLen, fast)
	local d = seq:request("sting", "shop_enter", shopAskedAt, fast)
	local m = seq:request("music", "shop", shopAskedAt, fast)
	return d, m
end

table.insert(tests, { name = "AudioSequencer: a win then the Shop never overlaps (short win, long jingle, shop asked mid win)", fn = function()
	local A, G = require(Engine.AudioSequencer), require(Engine.GameSpeed)
	for _, winLen in ipairs({ 1.8, 2.9, 14, 31 }) do
		for _, askedAt in ipairs({ 0.1, 1.0, 1.7, 2.5 }) do
			for _, fast in ipairs({ false, true }) do
				local seq = A.new()
				local d, m = simulate(seq, G, winLen, askedAt, fast)
				local holdMax = G.dur(G.BASE.winHoldMax, fast, false)
				-- when does the win sound actually stop being audible?
				local audibleUntil = math.min(winLen, holdMax + G.dur(G.BASE.winFade, fast, false))
				if askedAt < audibleUntil then
					ok(d.hold and m.hold, "asked during the win: held (win " .. winLen .. ", asked " .. askedAt .. ")")
					ok(d.at >= audibleUntil, "the shop sting starts after the win is silent: " .. d.at .. " vs " .. audibleUntil)
					ok(m.at >= audibleUntil, "the shop music starts after the win is silent")
					if winLen > holdMax then ok(d.fadeAt ~= nil and d.fadeLen > 0, "a long win fades out first") else ok(d.fadeAt == nil, "a short win plays out, no fade") end
				end
			end
		end
	end
	-- asked after the win is over: starts at once
	local seq = A.new()
	seq:noteWin("win", 0, 1.8, false)
	ok(seq:request("music", "shop", 5, false).hold == false, "no win playing: no hold")
end })

table.insert(tests, { name = "AudioSequencer: held items start in order once the win is over, the newest music wins, nothing starts early", fn = function()
	local A = require(Engine.AudioSequencer)
	local seq = A.new()
	seq:noteWin("round_clear", 0, 1.8, false)
	local d = seq:request("sting", "shop_enter", 0.5, false)
	seq:request("music", "shop", 0.5, false)
	seq:request("music", "gameplay", 0.9, false) -- changed its mind: only the newest music request is kept
	ok(#seq:due(1.0, false) == 0, "nothing starts while the win plays")
	local out = seq:due(d.at + 0.001, false)
	ok(#out == 2 and out[1].kind == "sting" and out[2].kind == "music" and out[2].payload == "gameplay", "sting, then the newest music")
	ok(#seq:due(d.at + 5, false) == 0, "each held item starts once")
	-- a second win begins before the first release: the held items wait for it too
	local s2 = A.new()
	s2:noteWin("win", 0, 1.8, false)
	local h = s2:request("music", "shop", 0.2, false)
	s2:noteWin("jingle_round", 1.0, 14, false)
	ok(#s2:due(h.at + 0.01, false) == 0, "a second win delays the held music")
end })

table.insert(tests, { name = "AudioSequencer: skipping the win screen quickly cancels the pending win sound and releases the Shop after a short fade", fn = function()
	local A, G = require(Engine.AudioSequencer), require(Engine.GameSpeed)
	local seq = A.new()
	local epoch = seq:noteWin("round_clear", 0, 1.8, false)
	seq:noteWin("jingle_round", 0, 14, false)
	ok(seq:epochLive(epoch), "the win layer is live before the skip")
	seq:request("sting", "shop_enter", 0.3, false)
	seq:request("music", "shop", 0.3, false)
	local r = seq:cancelWins(0.4, false)
	ok(not seq:epochLive(epoch), "a layer that has not started yet is dropped after the skip")
	near(r.fadeLen, G.BASE.winSkipFade, "the playing win sound fades out fast")
	ok(#seq:due(0.4, false) == 0, "not before the fast fade is done")
	local out = seq:due(0.4 + r.fadeLen + 0.001, false)
	ok(#out == 2, "the shop sting and music start right after the fast fade, not after the 14 s jingle")
	ok(seq:plan(1.0, false).busy == false, "nothing is left of the cancelled win")
	-- a win that starts after the skip is live again
	local e2 = seq:noteWin("win", 2, 1.8, false)
	ok(seq:epochLive(e2), "a later win plays normally")
	-- Fast Forward skips faster
	local f = A.new()
	near(f:cancelWins(0, true).fadeLen, G.BASE.winSkipFade / G.FAST_FACTOR, "Fast Forward scales the skip fade")
end })

table.insert(tests, { name = "AudioSequencer: Fast Forward scales hold, fade and gap by the one factor; Calm mode holds the same (no overlap, no motion)", fn = function()
	local A, G = require(Engine.AudioSequencer), require(Engine.GameSpeed)
	local n, f = A.new(), A.new()
	n:noteWin("jingle_round", 0, 14, false)
	f:noteWin("jingle_round", 0, 14, true)
	local pn, pf = n:plan(0.1, false), f:plan(0.1, true)
	near(pn.fadeAt, G.BASE.winHoldMax, "normal hold")
	near(pf.fadeAt, G.BASE.winHoldMax / G.FAST_FACTOR, "fast hold")
	near(pn.startAt, G.BASE.winHoldMax + G.BASE.winFade + G.BASE.winGap, "normal start")
	near(pf.startAt, (G.BASE.winHoldMax + G.BASE.winFade + G.BASE.winGap) / G.FAST_FACTOR, "fast start")
	-- Calm mode (Reduce motion) is not a parameter: the held start is the same, the sound simply never overlaps
	for _, k in ipairs({ "winHoldMax", "winFade", "winGap", "winSkipFade" }) do ok(G.BASE[k] and G.BASE[k] > 0, k .. " is a GameSpeed timing") end
	local c = A.new()
	c:noteWin("win", 0, 1.8, false)
	local h = c:request("sting", "shop_enter", 0.5, false)
	ok(h.hold and h.at >= 1.8, "Calm mode still waits for the win to end")
end })

table.insert(tests, { name = "AudioSequencer: one music track at a time across win, shop, next round, Game Over and Night victory", fn = function()
	local A = require(Engine.AudioSequencer)
	local seq = A.new()
	local playing = {} -- the fake pool: a track is a looping Sound
	local function apply(key)
		local r = seq:switchMusic(key)
		if r.stop then playing[r.stop] = nil end
		if r.play then playing[r.play] = true end
		local n = 0
		for _ in pairs(playing) do n = n + 1 end
		ok(n <= 1, "never two music tracks at once (" .. tostring(key) .. ")")
	end
	apply("gameplay")
	-- round win -> shop -> next round -> boss win -> night victory -> game over
	local clock = 0
	local function screen(key, winCue, winLen)
		if winCue then seq:noteWin(winCue, clock, winLen, false) end
		local m = seq:request("music", key, clock + 0.2, false)
		if m.hold then
			ok(#seq:due(clock + 0.2, false) == 0, "held while the win plays")
			clock = m.at + 0.01
			for _, item in ipairs(seq:due(clock, false)) do apply(item.payload) end
		else
			apply(key)
		end
		ok(seq:playingMusic() == key, "the bed is " .. key)
		clock = clock + 6
	end
	screen("shop", "round_clear", 1.8)
	screen("gameplay", nil)
	screen("boss", nil)
	screen("shop", "boss_defeat", 2.0)
	screen("runover", "jingle_run", 20)
	ok(seq:switchMusic("runover").play == nil, "asking for the track that plays changes nothing")
end })

table.insert(tests, { name = "AudioSequencer: Sound.lua routes the shop sting and every bed change through the one sequencer, skip calls cancelWin, no second music Sound", fn = function()
	local f = io and io.open and io.open("src/Client/Sound.lua", "r")
	if not f then return end -- the Studio run has no io library
	local src = f:read("a"); f:close()
	ok(src:find("AudioSequencer.new()", 1, true) and src:find('holdForWin("music"', 1, true) and src:find('holdForWin("sting"', 1, true), "bed and sting are held through the sequencer")
	ok(src:find("winEpoch and not sequencer:epochLive", 1, true), "a delayed win layer checks the skip epoch")
	local _, n = src:gsub('Instance%.new%("Sound"%)%s*\n%s*backgroundMusic%.Name', "")
	local _, m = src:gsub('backgroundMusic%.Name = ', "")
	ok(m == 1, "one background music Sound")
	for _, file in ipairs({ "RoundRewardBanner", "RunBeats" }) do
		local g = io.open("src/Client/" .. file .. ".lua", "r"); local t = g:read("a"); g:close()
		ok(t:find("Cue).cancelWin()", 1, true), file .. " cancels the win sound on skip")
	end
end })

return tests
