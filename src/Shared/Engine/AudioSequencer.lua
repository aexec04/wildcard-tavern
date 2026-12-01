--[[
	Shared/Engine/AudioSequencer.lua
	ONE place that owns the order of the big sounds, pure and tested (Tests/AudioSequencerTests). Client/Sound.lua holds the one
	instance and does the playing; nothing here touches a Sound or a clock (time is passed in).

	The bug it fixes: a round win (win sting, Round Complete stinger, the 14 s round jingle) and the Shop (shop_enter sting, the shop
	music bed) started on top of each other. Now every win class sound is registered here; anything that must not talk over a win (the
	shop sting, a change of music bed, the Game Over and Night victory beds) is HELD until the win is over:

	  - the win plays out if it ends within WIN_HOLD (3 s, scaled by Fast Forward through Engine/GameSpeed),
	  - a longer one (the jingles) is faded out over WIN_FADE once it has had WIN_HOLD,
	  - then WIN_GAP of quiet, and the held sound starts.
	  - skipping the win (cancelWins) drops every win sound that has not started yet and fades the playing ones over WIN_SKIP_FADE,
	    so a quick skip never lets the win sound run on over the shop.
	Calm mode and Reduce motion hold exactly the same way: a sound fade is not motion, so they never overlap either.

	  AudioSequencer.isWinCue(cue)             true for the win class cues
	  AudioSequencer.new()                     a sequencer
	  s:noteWin(cue, now, length, fast)        a win class sound starts now and is audible for `length` s; returns its epoch
	  s:epochLive(epoch)                       false once cancelWins ran after that sound was planned (a delayed layer must not start)
	  s:plan(now, fast)                        { busy, fadeAt, fadeLen, startAt }: when held sounds may start and when the win fades
	  s:request(kind, payload, now, fast)      { hold=false } to start now, or { hold=true, at, fadeAt, fadeLen, token }; one pending
	                                           item per kind ("sting", "music"), the newest replaces the older (latest music wins)
	  s:due(now, fast)                         the held items that may start now (removed), as { kind, payload }
	  s:cancelWins(now, fast)                  skip: { fadeLen, startAt }; held items are released after the short fade
	  s:switchMusic(key)                       { stop = previous key or nil, play = key }: one music track at a time
	  s:playingMusic()                         the one track that plays, or nil
]]

local GameSpeed = require(script.Parent.GameSpeed)

local AudioSequencer = {}

-- cues that are a win, a clear or an end of run stinger (they own the room until they end)
AudioSequencer.WIN_CUES = {
	win = true, round_win = true, round_clear = true, round_clear_soft = true, night_clear = true, boss_defeat = true,
	lose = true, defeat = true, jingle_run = true, jingle_boss = true, jingle_round = true,
}

function AudioSequencer.isWinCue(cue)
	return AudioSequencer.WIN_CUES[cue] == true
end

-- how long a win class sound is audible: the cue's own estimate (`info`), or its layers' delay plus length, or its maxLength
function AudioSequencer.length(info, layers, cueTable)
	local len = info or 0
	if layers then
		for _, layer in ipairs(layers) do
			local c = cueTable and cueTable[layer.cue]
			len = math.max(len, (layer.delay or 0) + (layer.maxLength or (c and c.maxLength) or 1))
		end
	elseif cueTable and cueTable.maxLength then
		len = math.max(len, cueTable.maxLength)
	end
	return len
end

function AudioSequencer.new()
	local s = { wins = {}, pending = {}, epoch = 0, token = 0, music = nil, skipUntil = nil }

	local function seconds(name, fast)
		return GameSpeed.dur(GameSpeed.BASE[name], fast, false) -- audio fades are not motion: Calm mode keeps them
	end

	function s:noteWin(cue, now, length, fast)
		s.wins[#s.wins + 1] = { cue = cue, startedAt = now, endsAt = now + math.max(0, tonumber(length) or 0) }
		return s.epoch
	end

	function s:epochLive(epoch)
		return epoch == s.epoch
	end

	function s:plan(now, fast)
		local hold, fade, gap = seconds("winHoldMax", fast), seconds("winFade", fast), seconds("winGap", fast)
		local result = { busy = false, fadeAt = nil, fadeLen = 0, startAt = now }
		local keep, lastEff = {}, nil
		for _, w in ipairs(s.wins) do
			local eff = math.min(w.endsAt, w.startedAt + hold + fade) -- a long jingle is silent after its hold and fade
			if eff > now then
				keep[#keep + 1] = w
				lastEff = math.max(lastEff or eff, eff)
				if w.endsAt > w.startedAt + hold then -- it runs past the hold: it fades out from there
					local at = math.max(now, w.startedAt + hold)
					result.fadeAt = result.fadeAt and math.min(result.fadeAt, at) or at
					result.fadeLen = fade
				end
			end
		end
		s.wins = keep
		if lastEff then
			result.busy = true
			result.startAt = lastEff + gap
		end
		if s.skipUntil and s.skipUntil > result.startAt and s.skipUntil > now then
			result.busy, result.startAt = true, s.skipUntil
		end
		return result
	end

	function s:request(kind, payload, now, fast)
		local p = s:plan(now, fast)
		if not p.busy then
			s.pending[kind] = nil -- a newer request that can start at once replaces an older held one
			return { hold = false }
		end
		s.token = s.token + 1
		s.pending[kind] = { payload = payload, at = p.startAt, token = s.token }
		return { hold = true, at = p.startAt, fadeAt = p.fadeAt, fadeLen = p.fadeLen, token = s.token }
	end

	function s:due(now, fast)
		local out = {}
		local p = s:plan(now, fast)
		for _, kind in ipairs({ "sting", "music" }) do
			local item = s.pending[kind]
			if item then
				if p.busy and p.startAt > now then
					item.at = p.startAt -- another win began meanwhile: wait for that one too
				elseif item.at <= now then
					s.pending[kind] = nil
					out[#out + 1] = { kind = kind, payload = item.payload, token = item.token }
				end
			end
		end
		return out
	end

	function s:cancelWins(now, fast)
		s.epoch = s.epoch + 1
		s.wins = {}
		local fadeLen = seconds("winSkipFade", fast)
		s.skipUntil = now + fadeLen
		for _, item in pairs(s.pending) do item.at = now + fadeLen end
		return { fadeLen = fadeLen, startAt = now + fadeLen }
	end

	function s:switchMusic(key)
		local prev = s.music
		if prev == key then return { stop = nil, play = nil } end
		s.music = key
		return { stop = prev, play = key }
	end

	function s:playingMusic()
		return s.music
	end

	return s
end

return AudioSequencer
