--[[
	lint_frame_loops.lua
	Every per frame connection in src/Client and src/ReplicatedFirst (RenderStepped, Heartbeat, PreRender, PreSimulation,
	Stepped :Connect) must be a known one. New repeating effects register with Client/FxLoop (one shared Heartbeat that pauses
	under a full screen page); a new direct connection fails here until it is reviewed and added to ALLOWED below with its reason:
	it must disconnect when its screen is hidden or its motion ends, never idle per frame on a hidden or still screen.
	A line may opt out with "-- loop: <reason>" (a short one shot that disconnects itself).

	ALLOWED[file] = number of code lines (comments do not count) that open a connection. Raising a number is a review decision.

	Usage: lua tools/lint_frame_loops.lua   (also run by run_tests_local.lua)
	Returns the number of offenders when loaded with dofile.
]]

-- path (relative to the repo) = allowed connection count, with who stops it
local ALLOWED = {
	["src/ReplicatedFirst/LoadingScreenUI.lua"] = 1, -- loading bar; disconnected when the screen is released
	["src/Client/PreviewMode.lua"] = 1,            -- only while Card Set Preview runs
	["src/Client/CharacterStage.lua"] = 1,         -- 3D stage, returns at once while its viewport is hidden
	["src/Client/CharacterStage2D.lua"] = 1,       -- 2D stage sway, returns at once while hidden (second hit is a comment)
	["src/Client/ScoreLand.lua"] = 1,              -- score roll, disconnects when the roll ends
	["src/Client/BossFight.lua"] = 2,              -- portrait sway (stopIdle on hide) and the 0.25 s banner cover check
	["src/Client/MinigamePanel.lua"] = 2,          -- needle, disconnects with the minigame
	["src/Client/CompassWheel.lua"] = 1,           -- turns the wheel, disconnects when it settles
	["src/Client/BoardDrawer.lua"] = 1,            -- one 0.18 s slide, disconnects at the end
	["src/Client/ModalStage.lua"] = 1,             -- decor mouse ease, only while a modal is shown
	["src/Client/PerfReport.lua"] = 1,             -- Studio only, 1.5 s per tab open
	["src/Client/PlayMotion.lua"] = 2,             -- the hand parallax and depth pass (hand visible only) and the deal arc (ends on landing)
	["src/Client/MenuParallax.lua"] = 1,           -- menu parallax, start/stop with the menu
	["src/Client/Collection.lua"] = 1,             -- card float in the detail view, off when it closes
	["src/Client/PokerHandsReference.lua"] = 1,    -- panel parallax, only while the panel is open
	["src/Client/RoundRewardBanner.lua"] = 1,
	["src/Client/AmbientLife.lua"] = 1,            -- one 30 Hz Heartbeat for every scene
	["src/Client/BossScout.lua"] = 1,              -- press and hold
	["src/Client/FxLoop.lua"] = 1,                 -- THE shared loop
	["src/Client/BadgesPanel.lua"] = 1,            -- only while the panel is open
	["src/Client/Tooltip.lua"] = 1,                -- only while a tip shows
	["src/Client/RestartRun.lua"] = 1,             -- press and hold
	["src/Client/CollectionGallery.lua"] = 1,      -- lantern glow, returns at once while hidden
	["src/Client/BackdropStyles.lua"] = 1,         -- one loop for every animated backdrop, off when none is registered
	["src/Client/Announcer.lua"] = 1,              -- off when the queue is idle
	["src/Client/MapBeat.lua"] = 1,                -- the post Night walk, max 6 s
	["src/Client/TutorialWalkthrough.lua"] = 2,    -- tutorial only
	["src/Client/ShopHaggle.lua"] = 1,             -- haggle bar, only while it shows
	["src/Client/ConfettiFX.lua"] = 0,
}

local CODE_PATTERNS = { "RenderStepped:Connect", "Heartbeat:Connect", "PreRender", "PreSimulation", "PreAnimation", "RunService.Stepped" }

local function codeOf(line)
	local cut = line:find("%-%-")
	return cut and line:sub(1, cut - 1) or line
end

local files = {}
for _, dir in ipairs({ "src/Client", "src/ReplicatedFirst" }) do
	local p = io.popen("ls " .. dir .. "/*.lua 2>/dev/null")
	if p then
		for l in p:lines() do files[#files + 1] = l end
		p:close()
	end
end

local offenders = 0
for _, f in ipairs(files) do
	local n, first = 0, nil
	local ln = 0
	for line in io.lines(f) do
		ln = ln + 1
		local code = codeOf(line)
		if not line:find("-- loop:", 1, true) then
			for _, pat in ipairs(CODE_PATTERNS) do
				if code:find(pat, 1, true) then
					n = n + 1
					first = first or ln
					break
				end
			end
		end
	end
	local allowed = ALLOWED[f] or 0
	if n > allowed then
		offenders = offenders + 1
		print(string.format("[lint] %s:%d has %d per frame connection(s), %d reviewed; use Client/FxLoop.add, or review it and raise ALLOWED in tools/lint_frame_loops.lua", f, first or 0, n, allowed))
	end
end

if offenders == 0 then
	print("[lint] no new per frame loops outside FxLoop")
end
return offenders
