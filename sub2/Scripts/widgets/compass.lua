local hud = require("hud")
local config = require("config")

-- compass at the top, only while peeking or in the pda
-- fade Overlay_0 (strip + border + center mark); fading only the strip left the chrome up
local compass = {}

local fadeState = { name = "Compass" }
local visState = { name = "Compass" }

local function root()
	return hud.get("Compass", "WBP_Compass_C", "WBP_HUDScreen_C")
end

-- Overlay_0 holds SN2CompassStrip, Border_0 and Center
local function overlay(c)
	local ok, o = pcall(function()
		return c.Overlay_0
	end)
	if ok and hud.valid(o) then
		return o
	end
	ok, o = pcall(function()
		return c.SizeBox_0.Overlay_0
	end)
	if ok and hud.valid(o) then
		return o
	end
	return c
end

local function unlock(c)
	hud.apply(visState, c, true, hud.Hidden)
	local vis = hud.getVisibility(c)
	-- rebind / missed claim can leave root Hidden with state.hidden == false
	if vis == hud.Collapsed or vis == hud.Hidden then
		hud.setVisibility(c, hud.SelfHitTestInvisible)
		visState.widget = c
		visState.original = hud.SelfHitTestInvisible
		visState.hidden = false
	end
end

function compass.enabled()
	return config.Widgets.Compass
end

function compass.tick(dt, ctx)
	local c = root()
	if not c then
		return
	end
	local show = ctx.force
	if show then
		unlock(c)
	end
	hud.fade(fadeState, overlay(c), show, dt)
	-- backup: if something still draws, collapse the outer widget once fully faded
	if not show and (fadeState.alpha or 0) <= 0 then
		hud.apply(visState, c, false, hud.Hidden)
	end
end

function compass.restore()
	hud.release(visState)
	hud.unfade(fadeState)
end

return compass
