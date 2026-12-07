local hud = require("hud")
local config = require("config")

-- active biomod icons, only shown while a biomod cooldown is running
-- cooldowns are GE_<Name>_ActiveBiomodCooldown_C effects on the player ability system, removed when done
local biomod = {}

local SCAN_INTERVAL = 0.25

local state = { name = "Biomod" }
local cooling
local nextScan = 0

-- true / false, nil when the effects could not be read
local function scan(ctx)
	if not ctx.pawnPath then
		return nil
	end
	local asc = hud.get("ASC@" .. ctx.pawnPath, "UWEAbilitySystemComponent", ctx.pawnPath .. ".", { anyPath = true })
	if not asc then
		return nil
	end
	local found = false
	local ok = pcall(function()
		asc.ActiveGameplayEffects.GameplayEffects_Internal:ForEach(function(_, el)
			local def = el:get().Spec.Def
			if hud.valid(def) and def:GetFName():ToString():find("ActiveBiomodCooldown", 1, true) then
				found = true
				return true
			end
		end)
	end)
	if ok then
		return found
	end
	return nil
end

function biomod.enabled()
	return config.Widgets.Biomod
end

function biomod.tick(dt, ctx)
	local w = hud.get("Biomod", "WBP_ActiveBioAbilities_C", "WBP_HUDScreen_C")
	if not w then
		return
	end
	local now = os.clock()
	if now >= nextScan then
		nextScan = now + SCAN_INTERVAL
		local c = scan(ctx)
		if c ~= cooling then
			hud.debug("biomod cooldown " .. tostring(c))
		end
		cooling = c
	end
	-- unreadable effects show, never hide blind
	hud.fade(state, w, ctx.force or cooling ~= false, dt)
end

function biomod.restore()
	hud.unfade(state)
	cooling = nil
end

return biomod
