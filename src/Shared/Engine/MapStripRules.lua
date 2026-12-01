--[[
	MapStripRules.lua
	The small map strip on Round Select (Client/MapStrip) and the walk beat after a cleared Night, as plain data.
	Pure Lua. Names come from Engine/JourneyMap, event Nights from Engine/MapEvents. Kid safe, no em dashes.

	strip(state) -> { here, next, eventNight, total }
	  here   "Night 5 of 8: The Mountain Pass"
	  next   "Next stop: Shrine and Night Market on Night 7 (2 Nights away)", "Shrine and Night Market are here this Night",
	         or "No more stops on this road" once the last event Night is behind you
	beat(clearedNight) -> { from, to, region }: the short walk after a clear, the hero moves from the cleared Night to the next
]]

local JourneyMap = require(script.Parent.JourneyMap)
local MapEvents = require(script.Parent.MapEvents)

local MapStripRules = {}

MapStripRules.EVENT_NAME = "Shrine and Night Market"
MapStripRules.BEAT_SECONDS = 1.6 -- the walk; Calm mode and Reduce motion snap to the end

local function regionName(night)
	local def = JourneyMap.getNight(night)
	return def and def.name or "The Endless Road"
end
MapStripRules.regionName = regionName

function MapStripRules.nextEventNight(night)
	for _, n in ipairs(MapEvents.NIGHTS) do
		if n >= night then return n end
	end
	return nil
end

function MapStripRules.strip(state)
	local night = math.max(1, math.floor(tonumber(state and state.night) or 1))
	local cap = state and state.nightCap
	local total = (type(cap) == "number" and cap < 999) and cap or nil
	local here = total and string.format("Night %d of %d: %s", night, total, regionName(night)) or string.format("Night %d: %s", night, regionName(night))
	local ev = MapStripRules.nextEventNight(night)
	local nextLine
	if not ev then
		nextLine = "No more stops on this road"
	elseif ev == night then
		nextLine = MapStripRules.EVENT_NAME .. " are here this Night"
	else
		local away = ev - night
		nextLine = string.format("Next stop: %s on Night %d (%d Night%s away)", MapStripRules.EVENT_NAME, ev, away, away == 1 and "" or "s")
	end
	return { here = here, next = nextLine, eventNight = ev, total = total }
end

-- The popup wording, plain and kid friendly (Client/NightPopup): "Night 3 of 8", the place, ONE line about what is next.
function MapStripRules.friendly(state)
	local night = math.max(1, math.floor(tonumber(state and state.night) or 1))
	local s = MapStripRules.strip(state)
	local nightLine = s.total and string.format("Night %d of %d", night, s.total) or string.format("Night %d", night)
	local ev = s.eventNight
	local nextLine
	if not ev then
		nextLine = "No more stops ahead"
	elseif ev == night then
		nextLine = "The Night Market is open tonight"
	else
		local away = ev - night
		nextLine = string.format("Next: the Night Market, %d Night%s away", away, away == 1 and "" or "s")
	end
	return { nightLine = nightLine, night = night, total = s.total, place = regionName(night), nextLine = nextLine }
end

function MapStripRules.beat(clearedNight)
	local from = math.max(1, math.floor(tonumber(clearedNight) or 1))
	return { from = from, to = from + 1, region = regionName(from + 1) }
end

return MapStripRules
