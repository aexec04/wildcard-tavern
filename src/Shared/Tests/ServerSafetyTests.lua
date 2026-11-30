-- Server safety: per-remote rate limits for expensive remotes (Engine/RateLimit.LIMITS).
local tests = {}

local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": " .. tostring(a) .. " vs " .. tostring(b), 2) end end

table.insert(tests, { name = "RateLimit: expensive remotes get a small bucket, normal remotes keep the default burst", fn = function()
	local RateLimit = require(script.Parent.Parent.Engine.RateLimit)
	RateLimit.forget(990001)
	local allowed = 0
	for _ = 1, 100 do
		if RateLimit.allow(990001, "Rem.StorePurchase", 50) then allowed = allowed + 1 end
	end
	expectEqual(allowed, 3, "a purchase prompt spam is cut to the burst of 3")
	expectEqual(RateLimit.allow(990001, "Rem.StorePurchase", 52.1), true, "one token refills after 2 seconds")
	expectEqual(RateLimit.allow(990001, "Rem.StorePurchase", 52.1), false, "and only one")
	local normal = 0
	for _ = 1, 100 do
		if RateLimit.allow(990001, "Rem.PlayHand", 50) then normal = normal + 1 end
	end
	expectEqual(normal, RateLimit.BURST, "default remotes keep the normal burst")
	RateLimit.forget(990001)
end })

return tests
