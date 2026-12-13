local hud = require("hud")
local config = require("config")

-- tool keybind prompts under HoverTargetInfo (e.g. "Toggle Lights (…)")
-- show on tool equip / peek / pda; fade after PromptIdle
local toolhints = {}

local state = { name = "ToolHints" }
local lastTool, lastPawn
local timer = 0

local function idleSeconds()
	return config.PromptIdle or config.Idle or 3
end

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

local function root()
	local box = hud.get("ToolHints", "HorizontalBox", { "WBP_HoverTargetInfo", ".ToolbarTexts" })
	if box then
		return box
	end
	local hover = hud.get("HoverTargetInfo", "WBP_HoverTargetInfo_C", "WBP_HUDScreen_C")
	if not hud.valid(hover) then
		return nil
	end
	local ok, child = pcall(function()
		return hover.ToolbarTexts or (hover.WidgetTree and hover.WidgetTree.ToolbarTexts)
	end)
	if ok and hud.valid(child) then
		return child
	end
end

function toolhints.enabled()
	return config.Widgets.ToolHints ~= false
end

function toolhints.tick(dt, ctx)
	local w = root()
	if not w then
		return
	end
	if state.widget ~= w then
		timer = idleSeconds()
	end

	if ctx.pawn then
		local tool = toolKey(ctx.pawn)
		if ctx.pawnPath == lastPawn and tool ~= lastTool then
			timer = idleSeconds()
		end
		lastTool, lastPawn = tool, ctx.pawnPath
	end

	-- pause while fabricator / menus eat the screen so timeout doesnt finish in the background
	if timer > 0 and not ctx.busy then
		timer = timer - dt
	end
	hud.fade(state, w, ctx.force or timer > 0, dt)
end

function toolhints.restore()
	hud.unfade(state)
	timer = 0
	lastTool, lastPawn = nil, nil
end

return toolhints
