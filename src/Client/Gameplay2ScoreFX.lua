--[[
	Client/Gameplay2ScoreFX.lua
	Plays Engine/Gameplay2Score on the centre score of the Gameplay v2 table: a 0.25 s hold, then the number counts up in 12 quick steps
	with a tick and slams in (1.4x or more down to 1, Engine/ScoreSnap.finalPlan: thick gold edge, flash, a shake and a confetti burst that
	grow with the hand against the Target still to beat; Client/ScoreSnapFX draws them). A tap or click skips to the end value.
	Calm mode and Reduce motion: the end value is set at once, no tween, no burst. Fast speed halves the times.

	Gameplay2ScoreFX.play(scoreNum, burstParent, oldScore, newScore, setText)
	  scoreNum    the TextLabel that shows the number; setText(n) writes it (so the caller keeps its own format)
	  burstParent the Frame the gold dots live in (the centre score box)
]]

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local Rules = require(Engine:WaitForChild("Gameplay2Score"))
local SoundFX = require(Engine:WaitForChild("SoundFX"))
local PlayerProfile = require(Engine:WaitForChild("PlayerProfile"))
local ClientSettings = require(script.Parent.ClientSettings)
local Cue = require(script.Parent.Cue)
local Snap = require(script.Parent.ScoreSnapFX)

local M = {}
local running = 0 -- id of the sequence that owns the label; a newer one cancels the older

local function calm() return ClientSettings.get("reduceShake") == true end

local function celebrate(burstParent, scoreNum, oldScore, newScore, target) -- tiered flourish by hand total versus Target (Gameplay2TierFX)
	pcall(function() require(script.Parent.Gameplay2TierFX).show(burstParent, scoreNum, newScore - oldScore, target) end)
end

function M.cancel() running = running + 1 end -- a running count stops where it is (the caller then writes the final total)

function M.play(scoreNum, burstParent, oldScore, newScore, setText, target)
	local fast = PlayerProfile.scoringPaceDivisor(ClientSettings.get("animSpeed"), false, ClientSettings.get("fastScoring") == true) > 1
	local plan = Rules.plan(oldScore, newScore, { calm = calm(), fast = fast, target = target })
	running = running + 1
	local id = running
	if not plan then setText(newScore); return end
	if not plan.slam then setText(plan.final); celebrate(burstParent, scoreNum, oldScore, newScore, target); return end -- calm: the end value and one static label
	-- the total: a 0.25 s hold, a quick count up, then the slam (1.4 or more down to 1.0, a thick gold edge, a flash, a shake scaled to the hand
	-- against the Target still to beat: normal, big from 50 percent, huge from 100 percent with a confetti burst), Engine/ScoreSnap.finalPlan
	local snap = Snap.rules.finalPlan(newScore - oldScore, target and (target - oldScore) or nil, false, fast)
	local stepDur = math.min(plan.stepDur, snap.stepDur)
	local sc = scoreNum:FindFirstChild("SlamScale")
	if not sc then sc = Instance.new("UIScale"); sc.Name = "SlamScale"; sc.Parent = scoreNum end
	local skipped = false
	local conn
	conn = UserInputService.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard then skipped = true end
	end)
	task.spawn(function()
		local held = 0
		while held < snap.hold and id == running and not skipped do -- the hold, a tap ends it
			task.wait(0.05)
			held = held + 0.05
		end
		for i, v in ipairs(plan.steps) do
			if id ~= running or skipped then break end
			setText(v)
			Cue.play("score_tick", 1, SoundFX.TALLY_SPEED) -- flat pitch: the card ladder belongs to the scoring cards, not the total
			task.wait(stepDur)
		end
		conn:Disconnect()
		if id ~= running then return end
		setText(plan.final)
		celebrate(burstParent, scoreNum, oldScore, newScore, target)
		if skipped then sc.Scale = 1; return end
		Cue.play("score_total")
		pcall(Snap.slam, scoreNum, sc, snap, burstParent)
		if snap.parts == 0 then pcall(Snap.burst, burstParent, plan.burst, nil) end -- a huge hand has its confetti instead
	end)
end

return M
