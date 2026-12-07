local hud = require("hud")
local config = require("config")

-- base power / battery panel (generation, drain, storage)
-- shows when any of those numbers change, fades after PowerIdleSeconds
local basepower = {}

local TEXT_NAMES = { "PowerGenerationText", "PowerDrainText", "StorageCapacity_Numbers" }

local fadeState = { name = "BasePower" }
local lastSig, timer = nil, 0
local textCache = {}

local function root()
	return hud.get("BasePower", "WBP_HUD_BasePower_C", "WBP_TopHud_C")
end

-- hash of the three number texts; nil while any is missing so we dont hide blind
local function signature(w)
	local parts = {}
	for _, name in ipairs(TEXT_NAMES) do
		local t = textCache[name]
		if not hud.valid(t) or textCache._owner ~= w then
			t = hud.get("BasePower." .. name, "CommonTextBlock", { "WBP_HUD_BasePower.", "." .. name })
			textCache[name] = t
		end
		if not t then
			return nil
		end
		local s = hud.getText(t)
		if not s then
			return nil
		end
		parts[#parts + 1] = s
	end
	textCache._owner = w
	return table.concat(parts, "|")
end

function basepower.enabled()
	return config.Widgets.BasePower
end

function basepower.tick(dt, ctx)
	local w = root()
	if not w then
		return
	end
	-- first bind: show once so it doesnt just vanish on load into a base
	if fadeState.widget ~= w then
		timer = config.PowerIdleSeconds or config.IdleSeconds
	end

	local sig = signature(w)
	if sig ~= nil then
		if lastSig ~= nil and sig ~= lastSig then
			timer = config.PowerIdleSeconds or config.IdleSeconds
			hud.debug("base power changed: " .. sig)
		end
		lastSig = sig
	end

	if timer > 0 then
		timer = timer - dt
	end
	-- unknown values show, never hide blind
	hud.fade(fadeState, w, ctx.force or timer > 0 or sig == nil, dt)
end

function basepower.restore()
	hud.unfade(fadeState)
	timer, lastSig = 0, nil
end

return basepower
