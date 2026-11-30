--[[
	Shared/Engine/PopupRules.lua
	Pure rules for "a popup blocks every click behind it" (tested; applied by Client/PopupShield.lua).

	  PopupRules.isPopupName(name)   a full-screen popup root: any "...Backdrop" plus the named extras
	  PopupRules.shouldShield(name)  popup roots that get Active = true (DeckTrackerBackdrop is skipped:
	                                 the deck pile toggles it)
	  PopupRules.MENU_AMBIENT_MAX_Z  highest ZIndex any Menu decoration uses (Notice Board pins and hit areas)
	  PopupRules.MENU_SCROLL_MIN_Z   lowest ZIndex of the Menu scroll popups, catcher and All actions list
	  PopupRules.MENU_POPUPS         the Menu scroll layers (Studio-checkable list)
	  PopupRules.STUDIO_CHECK        every popup to click through in Studio (rows that overlap the Notice Board)
]]

local PopupRules = {}

PopupRules.MENU_AMBIENT_MAX_Z = 44
PopupRules.MENU_SCROLL_MIN_Z = 48

PopupRules.EXTRA = { SpectateOverlay = true, ModalStage = true }
PopupRules.SKIP = { DeckTrackerBackdrop = true }

-- True when any visible top-level frame name is a shielded popup: the Menu Notice Board must then be hidden.
function PopupRules.hidesBoard(visibleNames)
	for _, name in ipairs(visibleNames or {}) do
		if PopupRules.shouldShield(name) then return true end
	end
	return false
end

-- Menu pieces (besides the Notice Board) that must not show through an open panel: the hotspot frames.
function PopupRules.hidesWithPanel(name)
	return type(name) == "string" and name:sub(1, 8) == "Hotspot_"
end

-- The Menu scroll layers, from Client/MenuHotspots.lua.
PopupRules.MENU_POPUPS = { "FanCatcher", "Scroll_<hotspot>", "AllActions" }

PopupRules.STUDIO_CHECK = {
	"Quest Scroll rows (Daily Challenge, Weekly Challenge, Seed Run, Daily Quests, Leaderboards)",
	"All actions list", "Seed Run dialog", "Run Setup", "Daily Quests", "Leaderboards", "Settings",
	"Collection", "Card Sets", "Stats", "Season", "Flair", "Badges", "News", "Store", "Peddler (Shop)",
	"Round Select", "Choice", "Road", "Win Card", "Run Summary", "Confirm dialogs",
}

function PopupRules.isPopupName(name)
	if type(name) ~= "string" then return false end
	return name:sub(-8) == "Backdrop" or PopupRules.EXTRA[name] == true
end

function PopupRules.shouldShield(name)
	return PopupRules.isPopupName(name) and not PopupRules.SKIP[name]
end

-- The Active value popIn restores on a backdrop. A shielded popup root is always meant to sink clicks, even when a watchdog switched
-- Active off before its first popIn (that first popIn used to remember "false" and the backdrop never sank clicks again).
function PopupRules.restoreActive(name, className, currentActive)
	if currentActive == true then return true end
	local sinksClass = className == "Frame" or className == "ImageLabel" or className == "ScrollingFrame"
	return sinksClass and PopupRules.shouldShield(name) or false
end

-- Popups that make a sound: every shielded popup root plus the Menu scroll layers (not the Fan catcher, which only catches clicks).
function PopupRules.makesSound(name)
	if type(name) ~= "string" then return false end
	return PopupRules.shouldShield(name) or name:sub(1, 7) == "Scroll_" or name == "AllActions"
end

-- One gate for every popup: gate(isOpen, now) returns the cue to play ("scroll_open" or "scroll_close") or nil. A change of state
-- inside `minGap` seconds of the last sound is silent, so rapid toggles never stack and an open and a close never both play at once.
PopupRules.CUE_GAP = 0.15
function PopupRules.newCueGate(minGap)
	local last = -math.huge
	return function(isOpen, now)
		if now - last < (minGap or PopupRules.CUE_GAP) then return nil end
		last = now
		return isOpen and "scroll_open" or "scroll_close"
	end
end

return PopupRules
