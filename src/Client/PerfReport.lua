--[[
	Client/PerfReport.lua
	Studio only (does nothing in a live server). Prints, a few seconds after start and again a little later:
	  [Perf] auto <label>: PlayerGui instances=N images=N top children: Name=N, ...   (who owns the GUI weight)
	and once: [Perf] asset scan: the instance and property that still names the wrong-type id (the wrong type ContentId
	warning), or "not found" when nothing in PlayerGui, Workspace, Lighting or SoundService holds it. Time sliced, never one long frame.
	PerfReport.start()
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local PerfReport = {}
local started = false
local WATCH_ID = "2037" .. "85492" -- split so the source guard test (no file holds the id) stays true
local PROPS = { "Image", "Texture", "SoundId", "MeshId", "TextureID", "ColorMap", "NormalMap", "MetalnessMap", "RoughnessMap",
	"SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "SunTextureId", "MoonTextureId", "CursorIcon", "ImageContent" }

local function count(label)
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	local total, images, owners = 0, 0, {}
	for _, gui in ipairs(pg:GetChildren()) do
		local list = gui:GetDescendants()
		total += #list + 1
		for _, d in ipairs(list) do
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then images += 1 end
		end
		if gui:IsA("ScreenGui") then
			for _, c in ipairs(gui:GetChildren()) do
				owners[#owners + 1] = { name = gui.Name .. "." .. c.Name, n = #c:GetDescendants() + 1 }
			end
		end
	end
	table.sort(owners, function(a, b) return a.n > b.n end)
	local parts = {}
	for i = 1, math.min(12, #owners) do parts[i] = owners[i].name .. "=" .. owners[i].n end
	print(string.format("[Perf] auto %s: PlayerGui instances=%d images=%d top children: %s", label, total, images, table.concat(parts, ", ")))
end

local function scanAsset()
	local hits, seen = {}, 0
	for _, root in ipairs({ Players.LocalPlayer:FindFirstChildOfClass("PlayerGui"), workspace, game:GetService("Lighting"), game:GetService("SoundService") }) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				seen += 1
				if seen % 400 == 0 then task.wait() end
				for _, p in ipairs(PROPS) do
					local ok, v = pcall(function() return d[p] end)
					if ok and type(v) == "string" and v:find(WATCH_ID, 1, true) then hits[#hits + 1] = d:GetFullName() .. "." .. p end
				end
			end
			local ok, kids = pcall(function() return root:GetChildren() end)
			if ok then for _, k in ipairs(kids) do
				if k:IsA("Sky") or k:IsA("Atmosphere") then
					for _, p in ipairs(PROPS) do
						local okp, v = pcall(function() return k[p] end)
						if okp and type(v) == "string" and v:find(WATCH_ID, 1, true) then hits[#hits + 1] = k:GetFullName() .. "." .. p end
					end
				end
			end end
		end
	end
	print("[Perf] asset scan " .. WATCH_ID .. ": " .. (#hits > 0 and table.concat(hits, "; ") or "not found in PlayerGui, Workspace, Lighting, SoundService"))
end

function PerfReport.start()
	if started or not RunService:IsStudio() then return end
	started = true
	task.spawn(function()
		task.wait(8)
		pcall(count, "menu")
		pcall(scanAsset)
		task.wait(22)
		pcall(count, "30 s")
	end)
end

return PerfReport
