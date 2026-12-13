local UEHelpers = require("UEHelpers")
local config = require("config")
local hud = require("hud")

-- per tick snapshot of player + force / busy reasons
local ctx = {
	pawn = nil,
	pawnPath = nil,
	pc = nil,
	peek = false,
	pda = false,
	menu = false,
	force = false,
	-- true while a blocking UI is up (fabricator, builder, …): pause idle timers
	busy = false,
	-- piloting tadpole / seafrog (pawn swap breaks vital attribute binds)
	tadpole = false,
}

local peekKey
local peekBroken = false
local lastPda, lastPdaSource
local lastMenu, lastMenuSource

-- screens that mean the player is in a menu, not freelook gameplay
-- fabricator may not flip bShowMouseCursor every build; class check is backup
local MENU_CLASSES = {
	{ class = "WBP_PDAScreen_C", filter = "WBP_MainScreen_C" },
	{ class = "WBP_FabricatorScreen_C", filter = "Transient" },
	{ class = "WBP_BuilderScreen_C", filter = "Transient" },
	{ class = "WBP_ItemExchange_Screen_C", filter = "Transient" },
	{ class = "WBP_RefundBaseScreen_C", filter = "Transient" },
	{ class = "WBP_BioLabScreen_C", filter = "Transient" },
	{ class = "WBP_BioreactorScreen_C", filter = "Transient" },
}

local function readPeek()
	if peekBroken or not config.PeekKey or config.PeekKey == "" or not hud.valid(ctx.pc) then
		return false
	end
	peekKey = peekKey or { KeyName = FName(config.PeekKey) }
	local ok, down = pcall(function()
		return ctx.pc:IsInputKeyDown(peekKey)
	end)
	if not ok then
		peekBroken = true
		hud.log("peek key disabled, IsInputKeyDown failed: " .. tostring(down))
		return false
	end
	return down == true
end

local function readPda()
	local screen = hud.get("PDAScreen", "WBP_PDAScreen_C", "WBP_MainScreen_C", { interval = 3.0 })
	if screen then
		local ok, active = pcall(function()
			return screen:IsActivated()
		end)
		if ok and type(active) == "boolean" then
			return active, "IsActivated"
		end
	end
	local stat = hud.get("VitalTextHealth", "CommonTextBlock", { "WBP_RadialBar_Health.", ".Numeric_stat" })
	if stat then
		return hud.getVisibility(stat) == hud.SelfHitTestInvisible, "Numeric_stat"
	end
	return false, "none"
end

local function isActivated(w)
	local ok, active = pcall(function()
		return w:IsActivated()
	end)
	if ok and type(active) == "boolean" then
		return active
	end
	-- fallback: visible and not collapsed/hidden
	local vis = hud.getVisibility(w)
	return vis ~= nil and vis ~= hud.Collapsed and vis ~= hud.Hidden
end

local function readMenu()
	-- mouse cursor up = fabricator / inventory / most fullscreen UIs
	if hud.valid(ctx.pc) then
		local ok, show = pcall(function()
			return ctx.pc.bShowMouseCursor
		end)
		if ok and show == true then
			return true, "cursor"
		end
	end
	for i, def in ipairs(MENU_CLASSES) do
		local w = hud.get("Menu" .. i, def.class, def.filter, { interval = 2.0 })
		if w and isActivated(w) then
			return true, def.class
		end
	end
	return false, "none"
end

function ctx.update()
	ctx.pc = UEHelpers.GetPlayerController()
	if not hud.valid(ctx.pc) then
		ctx.pc = nil
	end
	ctx.pawn = UEHelpers.GetPlayer()
	if hud.valid(ctx.pawn) then
		ctx.pawnPath = ctx.pawn:GetFullName():match("^%S+%s+(.+)$")
	else
		ctx.pawn, ctx.pawnPath = nil, nil
	end

	local tadpole = false
	if ctx.pawnPath and (ctx.pawnPath:find("Tadpole", 1, true) or ctx.pawnPath:find("Seafrog", 1, true)) then
		tadpole = true
	elseif hud.get("TadpoleHUDLive", "WBP_TadpoleHUD_C", "Transient", { interval = 1.0 }) then
		tadpole = true
	end
	ctx.tadpole = tadpole

	local peek = readPeek()
	if peek ~= ctx.peek then
		hud.debug("peek " .. (peek and "down" or "up"))
	end
	ctx.peek = peek

	local pda, pdaSource = false, "off"
	if config.ShowWhilePda then
		pda, pdaSource = readPda()
	end
	if pda ~= lastPda or pdaSource ~= lastPdaSource then
		hud.debug("pda " .. (pda and "open" or "closed") .. " (" .. pdaSource .. ")")
		lastPda, lastPdaSource = pda, pdaSource
	end
	ctx.pda = pda

	local menu, menuSource = readMenu()
	if menu ~= lastMenu or menuSource ~= lastMenuSource then
		hud.debug("menu " .. (menu and "open" or "closed") .. " (" .. menuSource .. ")")
		lastMenu, lastMenuSource = menu, menuSource
	end
	ctx.menu = menu
	-- busy: pause idle / still clocks; not the same as force-show
	ctx.busy = menu or pda
	ctx.force = peek or pda
end

return ctx
