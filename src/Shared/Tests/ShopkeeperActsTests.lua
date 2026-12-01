-- Marlo at the Counter (Engine/ShopkeeperActs): every moment has voice lines and a pose, the line picker never repeats twice in a row,
-- the pose chooser always lands on a picture, and the stepped motion ends at rest (Calm mode: at once).
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

table.insert(tests, { name = "Shopkeeper acts: every moment has 3+ short kid safe lines, no dashes, no repeat in a row", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	expectTrue(A.NAME == "Marlo" and #A.PERSONALITY > 10, "a name and a personality")
	expectTrue(A.BUBBLE_SECONDS == 2.5, "the plate stays 2.5 s")
	for _, moment in ipairs(A.MOMENTS) do
		local lines = A.bank(moment)
		expectTrue(#lines >= 3, moment .. " has 3+ lines")
		for _, line in ipairs(lines) do
			expectTrue(#line <= 60, "short: " .. line)
			expectTrue(not line:find("-", 1, true), "no dash: " .. line)
			expectTrue(not line:find("\226\128\148", 1, true), "no em dash: " .. line)
			local low = line:lower()
			for _, bad in ipairs(A.BANNED) do expectTrue(not low:find(bad, 1, true), "banned word in: " .. line) end
		end
		local last
		for seed = 1, 60 do
			local line = A.pick(moment, seed, last)
			expectTrue(line ~= last, moment .. " repeated " .. tostring(line))
			last = line
		end
		expectTrue(A.pick(moment, "s", nil) == A.pick(moment, "s", nil), "deterministic by seed")
	end
end })

table.insert(tests, { name = "Shopkeeper acts: pose chooser always returns a picture, own piece first, wave family on the wave art", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	local ids = { idle = "rbxassetid://1", wave = "rbxassetid://2" }
	for _, moment in ipairs(A.MOMENTS) do
		local pose = A.poseFor(moment)
		expectTrue(A.KEYS[pose] ~= nil or pose == "idle", moment .. " pose " .. pose .. " has motion")
		local id = A.artFor(pose, ids, nil)
		expectTrue(id == "rbxassetid://1" or id == "rbxassetid://2", moment .. " falls back to a real picture")
	end
	expectTrue(A.poseFor("enter") == "wave" and A.poseFor("nextRound") == "wave", "he waves on arrival and on Next Round")
	expectTrue(A.poseFor("cantAfford") == "shrug" and A.poseFor("buy") == "present", "shrug on a refusal, hold out on a buy")
	expectTrue(A.poseFor("haggleOpen") == "lean", "lean in on Haggle")
	expectTrue(A.poseFor("haggleWin") == "thumbs" and A.poseFor("haggleLose") == "shrug", "Marlo gives a thumbs up when a haggle wins, shrugs when it loses")
	expectTrue(A.KEYS.thumbs ~= nil, "the thumbs pose has motion")
	expectTrue(A.artFor("thumbs", ids, function(k) return k == "shop_keeper_thumbs" and "rbxassetid://7" or nil end) == "rbxassetid://7", "the painted thumbs picture is used for a haggle win")
	expectTrue(A.artFor("wave", ids, nil) == ids.wave and A.artFor("shrug", ids, nil) == ids.idle, "wave art for waves, plain art otherwise")
	local own = A.artFor("shrug", ids, function(k) return k == "shop_keeper_shrug" and "rbxassetid://9" or nil end)
	expectTrue(own == "rbxassetid://9", "a painted shrug wins when it exists")
	expectTrue(A.artFor("present", { idle = "x" }, nil) == "x", "no wave art: still the plain one")
end })

table.insert(tests, { name = "Shopkeeper acts: look poses, stepped motion ends at rest, Calm mode is the end state, idle every 4 to 7 s, pitch rate limit", fn = function()
	local A = require(ENGINE.ShopkeeperActs)
	expectTrue(A.lookPose(100, 400, 1000) == "lookLeft", "card left of him")
	expectTrue(A.lookPose(430, 400, 1000) == "lookCentre", "card near him")
	expectTrue(A.lookPose(800, 400, 1000) == "lookRight", "card right of him")
	for pose in pairs(A.KEYS) do
		local d = A.duration(pose)
		expectTrue(d > 0 and d <= 1.5, pose .. " is short")
		local m0 = A.motion(pose, 0, false)
		expectTrue(m0.rot == 0 and m0.scale == 1, pose .. " starts at rest")
		local mEnd = A.motion(pose, d + 0.01, false)
		expectTrue(mEnd.done and mEnd.rot == 0 and mEnd.scale == 1, pose .. " ends at rest")
		local mc = A.motion(pose, d / 2, true)
		expectTrue(mc.done and mc.rot == 0 and mc.scale == 1, pose .. " Calm mode: end state at once")
		local mid = A.motion(pose, d / 2, false)
		expectTrue(math.abs(mid.rot) <= 3.01 and mid.scale <= 1.06, pose .. " stays small")
	end
	local last
	for seed = 1, 80 do
		local dly = A.idleDelay(seed)
		expectTrue(dly >= 4 and dly <= 7, "idle gap 4 to 7 s")
		local p = A.idlePose(seed, last)
		expectTrue(p ~= last, "idle pose never repeats")
		last = p
	end
	expectTrue(A.pitchAllowed(10, 0, 1, 2) and not A.pitchAllowed(3, 0, 1, 2) and not A.pitchAllowed(10, 0, 2, 2) and not A.pitchAllowed(10, 0, 1, nil), "pitch needs a new offer and 5 s")
	local i, cx = A.hoverSlot({ { x = 0, y = 0, w = 100, h = 100 }, { x = 120, y = 0, w = 100, h = 100 } }, 150, 50)
	expectTrue(i == 2 and cx == 170, "hover slot and its centre")
	expectTrue(A.hoverSlot({ { x = 0, y = 0, w = 10, h = 10 } }, 50, 50) == nil, "no slot under the pointer")
end })

table.insert(tests, { name = "No shopkeeper: ThemeScenes.KEEPER_ENABLED is false and no screen is handed a keeper picture for any Card Set", fn = function()
	local TS = require(ENGINE.ThemeScenes)
	expectTrue(TS.KEEPER_ENABLED == false, "the single switch is off")
	local b, w = TS.defaultKeeperIds()
	expectTrue(b == nil and w == nil, "no default keeper")
	for _, id in ipairs(TS.ORDER) do
		local kb, kw = TS.shopKeeperIds(id)
		expectTrue(kb == nil and kw == nil, id .. " has no keeper")
	end
	expectTrue(TS.shopKeeperIds(nil) == nil, "no set means no keeper")
	local L = require(ENGINE.CardSetsSceneLayout)
	for _, id in ipairs(TS.ORDER) do
		local p = L.tilePreview(id)
		expectTrue(p.keeperBehind == nil and p.keeperWave == nil, id .. " Card Sets tile has no keeper")
	end
end })

table.insert(tests, { name = "No shopkeeper: the live Shop backdrop builds no keeper layer at 1920x1080, 1280x720, 844x390 and 390x844, counter props and cards stay", fn = function()
	if not (io and io.open and load) then return end
	local probe = io.open("src/Client/ShopBackdrop.lua", "r")
	if not probe then return end
	probe:close()
	local FakeGui = require(script.Parent.FakeGui)
	local SL = require(ENGINE.ShopSceneLayout)
	local stubs = { SmoothVignette = { build = function() end } }
	local env, st = FakeGui.env({ stubs = stubs })
	st.services.ReplicatedStorage = { WaitForChild = function()
		return { WaitForChild = function()
			return FakeGui.folder({ ShopSceneLayout = SL, ContentArt = require(ENGINE.ContentArt), GlowCurve = require(ENGINE.GlowCurve),
				ImageSpace = require(ENGINE.ImageSpace), ThemeScenes = require(ENGINE.ThemeScenes) })
		end }
	end }
	stubs.SoftGlow = FakeGui.load("src/Client/SoftGlow.lua", env)
	local ShopBackdrop = FakeGui.load("src/Client/ShopBackdrop.lua", env)
	local gui = FakeGui.new("ScreenGui")
	local shopFrame = FakeGui.new("Frame")
	shopFrame.Parent = gui
	for _, sz in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }) do
		shopFrame.AbsoluteSize = { X = sz[1], Y = sz[2] }
		local backdrop = ShopBackdrop.new({ shopFrame = shopFrame })
		backdrop.relayout({ offers = 2, packs = 2, room = true, noMarlo = backdrop.marlo == nil })
		local tag = sz[1] .. "x" .. sz[2]
		expectTrue(backdrop.marlo == nil and backdrop.marloId == nil and backdrop.keeperEnabled == false, tag .. ": no keeper object")
		for _, d in ipairs(backdrop.root:GetDescendants()) do
			local n = tostring(d.Name):lower()
			expectTrue(not n:find("marlo", 1, true) and not n:find("keeper", 1, true) and not n:find("peddler", 1, true), tag .. ": no keeper layer named " .. d.Name)
			if d.Image then expectTrue(not tostring(d.Image):find("keeper", 1, true), tag .. ": no keeper picture") end
		end
		expectTrue(backdrop.room ~= nil or backdrop.root:FindFirstChild("Wall") ~= nil, tag .. ": the room or wall still draws")
		backdrop.root:Destroy()
	end
end })

table.insert(tests, { name = "No shopkeeper: ShopScene has no portrait, pose, blink, hover pitch or speech tail; the message plate (ShopNote) carries the first-shop hint and haggle result", fn = function()
	if not (io and io.open) then return end
	local f = io.open("src/Client/ShopScene.lua", "r")
	if not f then return end
	local src = f:read("a"); f:close()
	for _, bad in ipairs({ "Peddler\"", "PeddlerBubble", "PeddlerName", "PeddlerEmoji", "BubbleTail", "stepKeeper", "setPose = function", "startMarlo", "Heartbeat", "Acts.pick", "Acts.poseFor", "Lines.pick", "nameTag" }) do
		expectTrue(not src:find(bad, 1, true), "ShopScene no longer has " .. bad)
	end
	expectTrue(src:find('bubble.Name = "ShopNote"', 1, true) ~= nil and src:find("function self.sayText", 1, true) ~= nil, "the plain message plate and sayText exist")
	expectTrue(src:find("TextSize = 16", 1, true) ~= nil, "the plate text is 16 px")
	local calmGuard = src:find("if calm() then\n\t\t\t\tbubble.Visible = false", 1, true)
	expectTrue(calmGuard ~= nil, "Calm mode: the plate disappears with no tween")
	local g = io.open("src/Client/Shop.lua", "r")
	local shop = g:read("a"); g:close()
	expectTrue(shop:find("shopScene.sayText(FB.BUBBLE, FB.BUBBLE_SECONDS)", 1, true) ~= nil, "the first-shop hint still reaches the plate")
	expectTrue(shop:find("say = function(text) if shopScene then shopScene.sayText(text) end end", 1, true) ~= nil, "the haggle line still reaches the plate")
	expectTrue(shop:find("warn = showWarning", 1, true) ~= nil, "refusals still show on the Counter warning")
	local h = io.open("src/Client/ShopBackdrop.lua", "r")
	local bd = h:read("a"); h:close()
	expectTrue(bd:find("KEEPER_ENABLED", 1, true) ~= nil, "the backdrop honours the keeper switch")
end })

table.insert(tests, { name = "No shopkeeper: the plate message texts are short, plain, with no dashes, and no player-facing text names Marlo", fn = function()
	local FB = require(ENGINE.FirstBuy)
	expectTrue(#FB.BUBBLE > 0 and #FB.BUBBLE <= 40, "first-shop hint fits two 16 px lines")
	local R = require(ENGINE.ShopRefusal)
	for k, text in pairs(R.REASONS) do
		expectTrue(not text:find("Marlo", 1, true), "refusal " .. k .. " does not name the keeper")
	end
	expectTrue(not R.haggle("nope"):find("Marlo", 1, true), "the haggle fallback does not name the keeper")
	local tips = require(ENGINE.LoadingTips)
	for _, t in ipairs(tips.TIPS or tips) do
		if type(t) == "string" then expectTrue(not t:find("Marlo", 1, true), "tip does not name the keeper: " .. t) end
	end
end })

return tests
