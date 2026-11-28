--[[
	Shared/Engine/SoundFX.lua
	The pure rules behind the sound pass (tested; applied by Client/Sound.lua and Client/ScorePopup.lua). Only reuses ids that already work:
	nothing here invents an asset id.

	SoundFX.semitone(n)                    PlaybackSpeed for n semitones (2 ^ (n / 12))
	SoundFX.ladderSpeed(n)                 the scoring tally ladder: the n-th tick of a hand (1 = the first) rises a half step per tick, capped at +12
	SoundFX.tick(kind, chipOrMultCount, lastMultCount)   { speed, volume } for a "chips", "mult" or "xmult" tick; an xmult tick sits an octave
	                                       over the last mult tick
	SoundFX.tallyPlan(breakdown, baseCount)  one sound plan per score entry: each SCORING CARD (its first entry, a retrigger counts again) is a ladder note
	                                       { role = "card", rung, sound = "chips", speed = ladderSpeed(rung), volume }; every other entry (Garnish, Special and Stamp
	                                       extras, held cards, Patrons) is a fixed pitch accent { role = "accent" or "patron", sound, speed, volume } that never moves the ladder
	SoundFX.ladderLength(plan)             how many ladder notes a tally plan holds (= scoring card triggers)
	SoundFX.TALLY_SPEED                    fixed PlaybackSpeed of the final total count up ticks (no rise)
	SoundFX.jitter(base, pct, roll, last)  base varied by up to plus or minus pct, never equal to `last` (roll is a number 0 to 1)
	SoundFX.JITTERED                       cues that get pitch (6 percent) and volume (8 percent) jitter
	SoundFX.minInterval(cue)               seconds between two plays of a cue (hover 0.08, the rest 0.05)
	SoundFX.newGate()                      gate:allow(cue, now) -> bool, one per-cue minimum interval
	SoundFX.duck(t, deep, hold, release)   music gain at t seconds after a big beat starts: 4 dB down over 0.2 s, held to 1.2 s, back up over 0.6 s
	SoundFX.dbToGain(db)
	SoundFX.Layers                         composite cues: name -> { { cue, delay, speed (or semitones), volume, maxLength } }
	SoundFX.layersFor(name)                the layers of a composite cue or nil
	SoundFX.handSting(handName)            "quiet" | "medium" | "loud" | "biggest", by hand type
	SoundFX.stingLayers(tier)              the layers of a hand-type sting
	SoundFX.coinCascade(count, gap)        { { delay, speed } } coins staggered 60 ms apart at slightly different pitch
	SoundFX.isBigBeat(kind)                true for the moments that duck the music
	SoundFX.EMPTY_OK                       cues allowed to stay silent (none needed now: boss_intro is layered)
]]

local SoundFX = {}

function SoundFX.semitone(n)
	return 2 ^ (n / 12)
end

SoundFX.LADDER_CAP = 12 -- semitones
function SoundFX.ladderSpeed(n)
	local steps = math.max(0, math.min(SoundFX.LADDER_CAP, (tonumber(n) or 1) - 1))
	return SoundFX.semitone(steps)
end

-- kind "chips" (and "tips") or "mult" climb on their own count; "xmult" sits an octave over the last mult tick. Volume rises a little with the rung.
function SoundFX.tick(kind, count, lastMultCount)
	if kind == "xmult" then
		local base = SoundFX.ladderSpeed(lastMultCount or 1)
		return { speed = math.min(base * 2, 2 ^ ((SoundFX.LADDER_CAP + 12) / 12)), volume = 0.45 }
	end
	local n = math.max(1, tonumber(count) or 1)
	return { speed = SoundFX.ladderSpeed(n), volume = math.min(0.6, 0.3 + 0.02 * (n - 1)) }
end

-- TALLY PLAN. Entries of the breakdown after the hand's own base entries. A card's trigger is a run of entries with the same source card,
-- in the order chips, mult, xmult, tips; the first entry of a run is the card's note on the ladder, the rest are accents. A second
-- run for the same card (a retrigger) is a new note. Patron and held card entries are never ladder notes.
local KIND_ORDER = { chips = 1, mult = 2, xmult = 3, tips = 4 }
SoundFX.ACCENTS = {
	-- a card's extra effect: the mult/xmult sound (never the chip sound the ladder uses), one fixed pitch per kind
	accent = { chips = { sound = "mult", speed = 1.0, volume = 0.35 }, mult = { sound = "mult", speed = 0.85, volume = 0.4 },
		xmult = { sound = "xmult", speed = 1.0, volume = 0.45 }, tips = { sound = "mult", speed = 1.4, volume = 0.3 } },
	-- a Patron trigger: its own bright accent on the xmult sound, an xmult Patron lower and louder
	patron = { chips = { sound = "xmult", speed = 1.2, volume = 0.4 }, mult = { sound = "xmult", speed = 1.2, volume = 0.4 },
		xmult = { sound = "xmult", speed = 0.9, volume = 0.5 }, tips = { sound = "xmult", speed = 1.2, volume = 0.35 } },
}
SoundFX.TALLY_SPEED = 0.8 -- the final total count up: a flat, lower tick, so it never reads as more ladder

function SoundFX.tallyPlan(breakdown, baseCount)
	local plan, rung = {}, 0
	local prevCard, prevOrder = nil, 0
	for i = (baseCount or 0) + 1, #(breakdown or {}) do
		local e = breakdown[i]
		local kind = KIND_ORDER[e.kind] and e.kind or "mult"
		local src = e.source or {}
		local entry
		if src.type == "card" then
			local order = KIND_ORDER[kind]
			if src.card ~= prevCard or order <= prevOrder then
				rung = rung + 1
				entry = { role = "card", rung = rung, sound = "chips", speed = SoundFX.ladderSpeed(rung), volume = math.min(0.6, 0.3 + 0.02 * (rung - 1)) }
			else
				local a = SoundFX.ACCENTS.accent[kind]
				entry = { role = "accent", sound = a.sound, speed = a.speed, volume = a.volume }
			end
			prevCard, prevOrder = src.card, order
		else
			prevCard, prevOrder = nil, 0
			local a = SoundFX.ACCENTS[src.type == "patron" and "patron" or "accent"][kind]
			entry = { role = src.type == "patron" and "patron" or "accent", sound = a.sound, speed = a.speed, volume = a.volume }
		end
		plan[i] = entry
	end
	return plan
end

function SoundFX.ladderLength(plan)
	local n = 0
	for _, e in pairs(plan or {}) do if e.role == "card" then n = n + 1 end end
	return n
end

function SoundFX.jitter(base, pct, roll, last)
	local v = base * (1 + (roll * 2 - 1) * pct)
	if last ~= nil and math.abs(v - last) < base * 0.002 then
		-- never the same exact value twice in a row: nudge to the other side of the base
		v = base * (1 + (v >= base and -1 or 1) * pct * 0.5)
	end
	return v
end

SoundFX.PITCH_JITTER, SoundFX.VOLUME_JITTER = 0.06, 0.08
SoundFX.JITTERED = { card_select = true, card_play = true, card_deal = true, button_click = true, hover = true, chip = true, coin = true }

SoundFX.INTERVALS = { hover = 0.08 }
SoundFX.DEFAULT_INTERVAL = 0.05
function SoundFX.minInterval(cue)
	return SoundFX.INTERVALS[cue] or SoundFX.DEFAULT_INTERVAL
end

-- PlaybackSpeed of the n-th score_tick in a run of ticks: 1.0 rising 0.03 per tick, capped at 1.3 (the 11th tick and later)
SoundFX.TICK_STEP, SoundFX.TICK_CAP = 0.03, 1.3
function SoundFX.tickSpeed(n)
	return math.min(SoundFX.TICK_CAP, 1 + SoundFX.TICK_STEP * math.max(0, (tonumber(n) or 1) - 1))
end

function SoundFX.newGate()
	local gate = { last = {} }
	function gate:allow(cue, now)
		local prev = self.last[cue]
		if prev ~= nil and now - prev < SoundFX.minInterval(cue) then return false end
		self.last[cue] = now
		return true
	end
	return gate
end

function SoundFX.dbToGain(db)
	return 10 ^ (db / 20)
end

SoundFX.DUCK_DB, SoundFX.DUCK_HOLD, SoundFX.DUCK_RELEASE = -4, 1.2, 0.6
SoundFX.DUCK_ATTACK = 0.2 -- the music dips over 0.2 s, never a pop
function SoundFX.duck(t, deep, hold, release, attack)
	deep = deep or SoundFX.dbToGain(SoundFX.DUCK_DB)
	hold = hold or SoundFX.DUCK_HOLD
	release = release or SoundFX.DUCK_RELEASE
	attack = attack or SoundFX.DUCK_ATTACK
	if t < 0 then return 1 end
	if t < attack then return 1 + (deep - 1) * (t / attack) end
	if t <= hold then return deep end
	if t >= hold + release then return 1 end
	local k = (t - hold) / release
	k = k * k * (3 - 2 * k) -- an eased return
	return deep + (1 - deep) * k
end

-- coins staggered 60 ms apart at slightly different pitch
function SoundFX.coinCascade(count, gap)
	local out = {}
	local speeds = { 1.0, 1.09, 0.95, 1.14 }
	for i = 1, count or 3 do
		out[i] = { delay = (i - 1) * (gap or 0.06), speed = speeds[(i - 1) % #speeds + 1] }
	end
	return out
end

-- Composite cues made only from sounds that already load. `semis` is a pitch in semitones, `speed` a plain PlaybackSpeed.
SoundFX.Layers = {
	card_flip = { { cue = "card_select", semis = 3, volume = 0.2 } },
	discard = { { cue = "card_deal", speed = 0.85 }, { cue = "scroll_close", delay = 0.04, volume = 0.18, speed = 1.3, maxLength = 0.3 } },
	hover = { { cue = "button_click", volume = 0.08, semis = 6, maxLength = 0.15 } },
	map_open = { { cue = "scroll_open" } },
	road_choose = { { cue = "page_turn" }, { cue = "chip", delay = 0.18, volume = 0.3, semis = 4 } },
	compass_turn = { { cue = "button_click", semis = -5, volume = 0.3, maxLength = 0.25, fade = 0.15 } },
	shop_enter = { { cue = "scroll_open", volume = 0.2 }, { cue = "chip", delay = 0.12, volume = 0.3, semis = 12 } },
	shop_buy = { { cue = "buy" }, { cue = "coin", delay = 0.08, volume = 0.3, speed = 1.0 }, { cue = "coin", delay = 0.14, volume = 0.25, speed = 1.09 }, { cue = "coin", delay = 0.2, volume = 0.2, speed = 0.95 } },
	shop_reroll = { { cue = "card_deal", speed = 1.0 }, { cue = "card_deal", delay = 0.09, speed = 1.18 } },
	shop_cant = { { cue = "lose", volume = 0.15, semis = 4, maxLength = 0.25 } },
	-- boss entrance: a low thud under a page sweep, both quiet (SFX 0.4 or less), existing ids only
	boss_intro = { { cue = "chip_big", volume = 0.35, speed = 0.5 }, { cue = "scroll_open", delay = 0.05, volume = 0.25, maxLength = 1.0 }, { cue = "boss_sting", delay = 0.1, volume = 0.4 } },
	boss_defeat = { { cue = "win" }, { cue = "chip_big", delay = 0.1, volume = 0.45, speed = 0.6 } },
	-- sound pass: a claimed reward is a buy chime with two coins; a cleared Night is the win sting under a low thud
	reward_claim = { { cue = "buy", volume = 0.8 }, { cue = "coin", delay = 0.1, volume = 0.3, speed = 1.09 }, { cue = "coin", delay = 0.17, volume = 0.25, speed = 1.0 } },
	night_clear = { { cue = "win", volume = 0.7 }, { cue = "chip_big", delay = 0.05, volume = 0.4, speed = 0.7 }, { cue = "night_sting", delay = 0.15 } },
	run_start = { { cue = "start_door" } },
	-- a beaten round target: a soft chime; a missed one: a gentle low note (never harsh)
	round_clear_soft = { { cue = "win", volume = 0.35, semis = 4, maxLength = 0.9 } },
	round_fail_soft = { { cue = "lose", volume = 0.2, semis = 2, maxLength = 0.7 } },
	-- card_play: the snap plus a soft cash rustle 40 ms later
	card_play = { { cue = "card_play", own = true }, { cue = "coin", delay = 0.04, volume = 0.12, speed = 1.4, maxLength = 0.25 } },
	-- a Legendary or True Wildcard moment: the win sting up 5 semitones, a low thud and a two note chime (chip tick +12 and +19, 90 ms apart)
	legendary_moment = { { cue = "win", semis = 5 }, { cue = "chip_big", volume = 0.5, speed = 0.55 },
		{ cue = "chip", delay = 0.0, semis = 12, volume = 0.45 }, { cue = "chip", delay = 0.09, semis = 19, volume = 0.45 } },
}

SoundFX.EMPTY_OK = { score_tick = true, score_total = true, patron_trigger = true, round_clear = true, defeat = true } -- the last five wait for ids (Backlog 6)

function SoundFX.layersFor(name)
	return SoundFX.Layers[name]
end

-- hand-type stings by tier: High Card and Pair quiet, Two Pair and Three of a Kind medium, Straight and Flush loud, the rest biggest
SoundFX.STING_TIERS = {
	["High Card"] = "quiet", ["Pair"] = "quiet",
	["Two Pair"] = "medium", ["Three of a Kind"] = "medium",
	["Straight"] = "loud", ["Flush"] = "loud",
	["Full House"] = "biggest", ["Four of a Kind"] = "biggest", ["Straight Flush"] = "biggest",
}
function SoundFX.handSting(handName)
	local name = tostring(handName or "")
	if SoundFX.STING_TIERS[name] then return SoundFX.STING_TIERS[name] end
	if name:find("Five") or name:find("Royal") or name:find("Flush") or name:find("Four") then return "biggest" end
	return "medium"
end

SoundFX.STING_LAYERS = {
	quiet = { { cue = "chip", volume = 0.2 } },
	medium = { { cue = "chip_big", volume = 0.35 } },
	loud = { { cue = "chip_big", volume = 0.5 }, { cue = "chip", delay = 0.07, volume = 0.35, semis = 7 } },
	biggest = { { cue = "chip_big", volume = 0.6, speed = 0.8 }, { cue = "chip", delay = 0.07, volume = 0.4, semis = 7 }, { cue = "chip", delay = 0.14, volume = 0.4, semis = 12 } },
}
function SoundFX.stingLayers(tier)
	return SoundFX.STING_LAYERS[tier] or SoundFX.STING_LAYERS.medium
end

SoundFX.BIG_BEATS = { legendary = true, wildcard = true, four_of_a_kind = true, boss_defeat = true, round_win = true, biggest = true }
function SoundFX.isBigBeat(kind)
	return SoundFX.BIG_BEATS[kind] == true
end

return SoundFX
