--[[
	Shared/Engine/SkipPlate.lua
	What the Skip plate on Round Select says before you tap it: the Tag you would get and one kind line, both from the Tags registry.
	Pure and tested. Client/RoundSelect draws it.

	short(tag)        -> "Skip for <Tag name>" (one line: what the small button under Select says)
	text(tag)         -> rich text, "Skip for <Tag name>" over the Tag's short line (a plain "Skip" when there is no Tag yet)
	needsConfirm(tag) -> true only for a rare Tag (Tags.rare), so a common skip stays one tap
	confirmCopy(tag)  -> the ConfirmCopy.skip options for the dialog
	status(state)     -> allowed, reason   the current card always shows ONE of the two: the Skip plate (allowed) or this one short reason line
	HEIGHT            44 px plate, INK on FILL keeps SkipPlate.MIN_CONTRAST (7:1)
]]

local Tags = require(script.Parent.Tags)
local ConfirmCopy = require(script.Parent.ConfirmCopy)

local M = {}

M.HEIGHT = 44 -- the small "Skip for <Tag>" text button under Select: one 15 px line, a 44 px tap target
M.FILL = { 90, 60, 30 }
M.INK = { 250, 240, 220 }
M.MIN_CONTRAST = 7
M.NAME_SIZE, M.LINE_SIZE = 15, 12
M.MAX_LINE = 40

local function def(tag)
	if type(tag) ~= "table" then return nil end
	return Tags.getById(tag.id) or tag
end

local function escape(s)
	return (tostring(s or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

function M.line(tag)
	local d = def(tag)
	if not d then return "" end
	local s = d.short
	if type(s) ~= "string" or s == "" then s = tostring(d.description or "") end
	if #s > M.MAX_LINE then s = s:sub(1, M.MAX_LINE - 3) .. "..." end
	return s
end

function M.text(tag)
	local d = def(tag)
	if not d or not d.name then return "Skip" end
	local line = M.line(tag)
	local top = "Skip for " .. escape(d.name)
	if line == "" then return top end
	return top .. '\n<font size="' .. M.LINE_SIZE .. '">' .. escape(line) .. "</font>"
end

-- The one line the small Skip button shows: "Skip for <Tag name>" (a plain "Skip" when there is no Tag yet). Rich text safe.
function M.short(tag)
	local d = def(tag)
	if not d or not d.name then return "Skip" end
	return "Skip for " .. escape(d.name)
end

function M.needsConfirm(tag)
	local d = def(tag)
	return d ~= nil and d.rare == true
end

function M.confirmCopy(tag)
	local d = def(tag) or {}
	return ConfirmCopy.skip(d.name or "this Tag", M.line(tag))
end

M.REASON_BOSS = "Boss rounds cannot be skipped"
M.REASON_STARTED = "Already started, play it out"
M.REASON_CHOICE = "Make your choice first"
M.REASON_NO_TAG = "No Tag to take on this round"
M.REASON_OTHER = "Skipping is not open right now"

-- The server stays the judge (state.canSkipRound is RunState.canSkipRound, and the SkipRound handler re-checks it); this only decides what the card SAYS.
function M.status(state)
	if type(state) ~= "table" then return false, M.REASON_OTHER end
	if state.choice ~= nil then return false, M.REASON_CHOICE end -- the road or event choice is open: the server ignores a skip until it is answered
	if state.canSkipRound == true then return true, nil end -- the server said yes: show Skip (a plain "Skip" until the Tag arrives)
	local per = tonumber(state.roundsPerNight) or tonumber(type(state.config) == "table" and state.config.roundsPerNight or nil)
	if state.isBossRound == true or (per and tonumber(state.round) and state.round >= per) then return false, M.REASON_BOSS end
	if type(state.currentRoundSkipTag) ~= "table" then
		if (tonumber(state.roundScore) or 0) > 0 or state.roundActed == true then return false, M.REASON_STARTED end
		return false, M.REASON_NO_TAG
	end
	return false, M.REASON_STARTED
end

return M
