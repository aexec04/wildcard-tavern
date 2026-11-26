--[[
	Client/OverlayManager.lua
	BUGFIX (Ahmed's report: opening a different overlay -- e.g. clicking
	Collection while Journey, or Collection, or any other corner-button panel
	was already open -- left the new panel drawn directly on top of the
	old one, both still fully visible and overlapping, instead of the old
	one closing first). Every one of the always-reachable corner-button/
	deck-widget overlays (Collection, Card Sets, Journey, Settings,
	HowToPlay, PokerHandsReference, DailyLeaderboard, DeckTracker) now
	registers its own "close myself" function here, and calls
	closeAllExcept(itsOwnName) right before it opens itself -- so opening
	any one of them always closes whichever other one happened to be
	open, no matter which pair.

	Deliberately NOT used for nested confirmation dialogs (ConfirmDialog,
	and RunSetup/SeedRunDialog's own confirm steps) -- those are meant to
	layer ON TOP of whatever opened them (e.g. a "are you sure?" dialog
	shown over the Run Setup panel itself), so they never register here
	and never call closeAllExcept. Registering them would make opening a
	nested confirm immediately close its own parent panel -- the opposite
	of what a confirmation dialog is for.

	A standalone, dependency-free module (NOT threaded through deps from
	init.client.lua, unlike every other Client module's usual
	`return function(deps) ... end` shape) specifically so requiring it
	costs NOTHING against init.client.lua's own top-level-local budget --
	that file is already right up against Lua's 200-local ceiling (see
	ArtAssets.lua's and Collection.lua's own BUGFIX comments for the
	first two times that limit bit this exact file). Each overlay module
	requires this directly off its own `script.Parent` -- every overlay
	module is a sibling ModuleScript under the same parent Script
	init.client.lua runs as (same place ArtAssets.lua/DeckWidget.lua/etc.
	already live, per default.project.json mapping the whole src/Client
	folder onto that one Script) -- so init.client.lua itself never has
	to require or even know about this file.

	Roblox's require() caches a ModuleScript's result per-instance, so
	every overlay module that requires this gets back the exact same
	`closeFns` table below -- registrations from all of them really do
	end up in one shared place.

	Returns:
		{
			register = function(name, closeFn), -- closeFn takes no args
			closeAllExcept = function(exceptName),
		}
]]

local closeFns = {} -- name -> function() -- closes that overlay if it's open; safe to call even if already closed

local function register(name, closeFn)
	closeFns[name] = closeFn
end

local function closeAllExcept(exceptName)
	for name, closeFn in pairs(closeFns) do
		if name ~= exceptName then
			closeFn()
		end
	end
end

-- Close one registered overlay by name (PopupDismiss: Escape and a click on the dark area). False when nothing is registered under it.
local function close(name)
	local closeFn = closeFns[name]
	if not closeFn then
		return false
	end
	closeFn()
	return true
end

-- Openers (PanelTabs): the account panels also register how to open themselves, so a tab strip can switch
-- straight from one panel to another. open(name) closes every other overlay first, then runs that opener.
local openFns = {}

local function registerOpener(name, openFn)
	openFns[name] = openFn
end

local switchDepth = 0 -- above 0 while one page closes the others to open itself (VisualHelpers.popOut hides a full screen page at once)

local function open(name, arg)
	local openFn = openFns[name]
	if not openFn then return false end
	switchDepth = switchDepth + 1
	pcall(function() require(script.Parent.PerfReport).mark(name) end) -- Studio only: click to first paint and longest frame
	local ok, err = pcall(function()
		closeAllExcept(name)
		openFn(arg)
	end)
	switchDepth = switchDepth - 1
	if not ok then warn("[OverlayManager] open " .. tostring(name) .. " failed: " .. tostring(err)) end
	return true
end

return {
	switching = function() return switchDepth > 0 end,
	register = register,
	close = close,
	closeAllExcept = closeAllExcept,
	registerOpener = registerOpener,
	open = open,
}
