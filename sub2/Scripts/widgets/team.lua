local hud = require("hud")
local config = require("config")

-- multiplayer player list on the left (name, platform, signal), hidden for good
local team = {}

local state = { name = "Team" }

function team.enabled()
	return config.Widgets.Team
end

function team.tick()
	local w = hud.get("Team", "WBP_TeamWidget_C", "WBP_TopHud_C")
	if w then
		hud.apply(state, w, false, hud.Collapsed)
	end
end

function team.restore()
	hud.release(state)
end

return team
