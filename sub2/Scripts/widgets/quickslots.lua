local hud = require("hud")
local config = require("config")

-- quickslot bar, shows when the equipped tool changes, fades after IdleSeconds
local quickslots = {}

local state = { name = "Quickslots" }
local lastTool, lastPawn
local timer = 0

-- stable id for equipped tool; false when empty handed
local function toolKey(pawn)
	local ok, tool = pcall(function()
		return pawn.NewTool
	end)
	if not ok or not hud.valid(tool) then
		return false
	end
	local okA, addr = pcall(function()
		return tool:GetAddress()
	end)
	if okA and addr ~= nil then
		return addr
	end
	local okN, name = pcall(function()
		return tool:GetFullName()
	end)
	return (okN and name) or true
end

function quickslots.enabled()
	return config.Widgets.Quickslots
end

function quickslots.tick(dt, ctx)
	local w = hud.get("Quickslots", "WBP_QuickSlotsBar_C", "WBP_TopHud_C")
	if not w then
		return
	end
	-- show once on bind so the bar doesnt just vanish on load
	if state.widget ~= w then
		timer = config.IdleSeconds
	end

	if ctx.pawn then
		local tool = toolKey(ctx.pawn)
		-- a new pawn (load, respawn) is a fresh baseline, not a switch
		if ctx.pawnPath == lastPawn and tool ~= lastTool then
			timer = config.IdleSeconds
		end
		lastTool, lastPawn = tool, ctx.pawnPath
	end

	if timer > 0 then
		timer = timer - dt
	end
	hud.fade(state, w, ctx.force or timer > 0, dt)
end

function quickslots.restore()
	hud.unfade(state)
	timer = 0
	lastTool, lastPawn = nil, nil
end

return quickslots
