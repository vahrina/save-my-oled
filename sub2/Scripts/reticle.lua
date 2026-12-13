local hud = require("hud")
local config = require("config")

-- sonic resonator crosshair: hidden while idle, fades in while charging, fades out after fire
-- charge signal: Sonic_side_left / Sonic_side_right leave Collapsed
local reticle = {}

local fadeState = { name = "Reticle" }
local lastCharging

local function root()
	return hud.get("Reticle", "WBP_SonicResonatorReticle_C", "WBP_MainScreen_C")
end

local function side()
	return hud.get("ReticleSideL", "Image", { "WBP_SonicResonatorReticle", ".Sonic_side_left" })
end

local function isCharging()
	local s = side()
	if not s then
		return false
	end
	local vis = hud.getVisibility(s)
	-- idle = Collapsed (1); charging = SelfHitTestInvisible (4) / Visible (0)
	return vis ~= nil and vis ~= hud.Collapsed and vis ~= hud.Hidden
end

function reticle.enabled()
	return config.Widgets.Reticle
end

function reticle.tick(dt, ctx)
	local w = root()
	if not w then
		return
	end
	local charging = isCharging()
	if charging ~= lastCharging then
		hud.debug("reticle charge " .. tostring(charging))
		lastCharging = charging
	end
	-- peek still shows it; pda does too via ctx.force
	hud.fade(fadeState, w, ctx.force or charging, dt)
end

function reticle.restore()
	hud.unfade(fadeState)
	lastCharging = nil
end

return reticle
