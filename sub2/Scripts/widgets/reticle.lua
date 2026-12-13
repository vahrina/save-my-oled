local hud = require("hud")
local config = require("config")

-- center crosshair for ANY equipped tool (NewTool):
--   WBP_SonicResonatorReticle / Reticle_Center (resonator widget, created on first equip)
--   WBP_HoverTargetInfo.InteractionIcon (generic center mark)
--   WBP_ProximityTextPopup.ReticleOverlay Circle/CircleStroke
-- resonator: always visible while held (incl. charging), no look fade
-- empty hands / other tools: hidden while looking; show after standing still for StillSeconds
local reticle = {}

local fadeState = { name = "Reticle" }
local stillTimer = 0
local lastPitch, lastYaw
local wasArmed = false
local boundLog = false
local toolLog = false
local LOOK_EPS = 2.5 -- degrees; ignore swim/camera bob

-- seconds of no look before crosshair appears
local function stillSeconds()
	return config.ReticleStill or 2
end

local function fadeInSeconds()
	return config.ReticleFadeIn or 0.45
end

local function fadeOutSeconds()
	return config.ReticleFadeOut or config.FadeOut or 0.5
end

local function num(v)
	if type(v) == "number" then
		return v
	end
	if v ~= nil then
		local ok, x = pcall(function()
			return v.get and v:get() or tonumber(tostring(v))
		end)
		if ok and type(x) == "number" then
			return x
		end
	end
end

local function toolInfo(ctx)
	if not hud.valid(ctx.pawn) then
		return nil, nil
	end
	local ok, tool = pcall(function()
		return ctx.pawn.NewTool
	end)
	if not ok or not hud.valid(tool) then
		return nil, nil
	end
	local name
	pcall(function()
		name = tool:GetFullName()
	end)
	return tool, name
end

local function hasTool(ctx)
	return toolInfo(ctx) ~= nil
end

local function isResonator(toolName)
	if not toolName then
		return false
	end
	return toolName:find("SonicResonator", 1, true) ~= nil
end

local function sonicRoot()
	local w = hud.get("Reticle", "WBP_SonicResonatorReticle_C", "WBP_MainScreen_C")
	if w then
		return w
	end
	w = hud.get("ReticleAny", "WBP_SonicResonatorReticle_C", "Transient")
	if w then
		return w
	end
	local all = FindAllOf("WBP_SonicResonatorReticle_C")
	if not all then
		return nil
	end
	for _, o in pairs(all) do
		if hud.valid(o) then
			local name = o:GetFullName() or ""
			if name:find("Transient", 1, true) then
				return o
			end
		end
	end
end

local function sonicCenter(w)
	local c = hud.get("ReticleCenter", "Image", { "WBP_SonicResonatorReticle", ".Reticle_Center" })
	if c then
		return c
	end
	if not hud.valid(w) then
		return nil
	end
	local ok, child = pcall(function()
		return w.Reticle_Center or (w.WidgetTree and w.WidgetTree.Reticle_Center)
	end)
	if ok and hud.valid(child) then
		return child
	end
end

-- pointing-finger / use prompt lives on HoverTargetInfo (InteractionIcon brush)
local function hoverTarget()
	return hud.get("HoverTarget", "WBP_HoverTargetInfo_C", "WBP_HUDScreen_C")
end

-- generic center mark used while any tool is out
local function interactionIcon()
	return hud.get("ReticleInteract", "Image", { "WBP_HoverTargetInfo", ".InteractionIcon" })
end

local function proximityReticle()
	local overlay = hud.get("ReticleProximity", "Overlay", { "WBP_ProximityTextPopup", ".ReticleOverlay" })
	if overlay then
		return overlay
	end
	local popup = hud.get("ProximityPopup", "WBP_ProximityTextPopup_C", "WBP_HUDScreen_C")
	if not hud.valid(popup) then
		return nil
	end
	local ok, child = pcall(function()
		return popup.ReticleOverlay or (popup.WidgetTree and popup.WidgetTree.ReticleOverlay)
	end)
	if ok and hud.valid(child) then
		return child
	end
end

local function proximityCircles(overlay)
	local out = {}
	if not hud.valid(overlay) then
		return out
	end
	for _, name in ipairs({ "Circle", "CircleStroke" }) do
		local ok, child = pcall(function()
			local tree = overlay
			-- Circle sits under ReticleOverlay > Overlay_2
			local nested = overlay.Overlay_2 or (overlay.WidgetTree and overlay.WidgetTree.Overlay_2)
			if nested then
				return nested[name]
			end
			return overlay[name]
		end)
		if ok and hud.valid(child) then
			out[#out + 1] = child
		end
	end
	return out
end

local function collectTargets()
	local sonic = sonicRoot()
	local targets = {}
	local seen = {}
	local function add(w)
		if not hud.valid(w) then
			return
		end
		local ok, addr = pcall(function()
			return w:GetAddress()
		end)
		local key = (ok and addr) or tostring(w)
		if seen[key] then
			return
		end
		seen[key] = true
		targets[#targets + 1] = w
	end
	-- named binds only — never FindAllOf("Image") (GPU hang / TDR risk)
	add(sonic)
	add(sonicCenter(sonic))
	-- whole hover target (finger + prompts); icon alone as fallback
	add(hoverTarget())
	add(interactionIcon())
	local prox = proximityReticle()
	add(prox)
	for _, c in ipairs(proximityCircles(prox)) do
		add(c)
	end
	return targets, sonic
end

local function lookMoved(ctx)
	if not hud.valid(ctx.pc) then
		return false
	end
	local rot
	pcall(function()
		rot = ctx.pc.ControlRotation
	end)
	if rot == nil then
		local ok, r = pcall(function()
			return ctx.pc:GetControlRotation()
		end)
		if ok then
			rot = r
		end
	end
	if not rot then
		return false
	end
	local pitch = num(rot.Pitch) or num(rot.pitch)
	local yaw = num(rot.Yaw) or num(rot.yaw)
	if pitch == nil or yaw == nil then
		return false
	end
	local moved = false
	if lastPitch ~= nil then
		local dp = math.abs(pitch - lastPitch)
		local dy = math.abs(yaw - lastYaw)
		if dy > 180 then
			dy = 360 - dy
		end
		moved = dp >= LOOK_EPS or dy >= LOOK_EPS
	end
	lastPitch, lastYaw = pitch, yaw
	return moved
end

local function setHidden(w)
	hud.setVisibility(w, hud.Collapsed)
	pcall(function()
		w:SetRenderOpacity(0)
	end)
end

local function setShown(w, alpha)
	hud.setVisibility(w, hud.Visible)
	pcall(function()
		w:SetRenderOpacity(alpha or 1)
	end)
end

function reticle.enabled()
	return config.Widgets.Reticle
end

function reticle.tick(dt, ctx)
	local targets, sonic = collectTargets()
	if #targets == 0 then
		return
	end
	if not boundLog then
		boundLog = true
		local parts = {}
		for i, w in ipairs(targets) do
			parts[i] = (w:GetFullName() or "?"):match("([^%.]+)$") or "?"
		end
		hud.log("reticle bound n=" .. #targets .. " " .. table.concat(parts, ","))
	end

	local armed = hasTool(ctx)
	local _, toolName = toolInfo(ctx)
	local resonator = isResonator(toolName)

	if armed and not wasArmed then
		stillTimer = 0
		toolLog = false
	end
	if not armed and wasArmed then
		stillTimer = 0
	end
	if armed and not toolLog and toolName then
		toolLog = true
		hud.log("reticle tool " .. toolName)
	end
	if not armed then
		toolLog = false
	end
	wasArmed = armed

	-- fabricator / builder / cursor menus: never accumulate still-time, hide hand + crosshair
	if ctx.busy then
		stillTimer = 0
		lastPitch, lastYaw = nil, nil
		fadeState.alpha = 0
		for _, w in ipairs(targets) do
			setHidden(w)
		end
		return
	end

	-- resonator held: always full visible (holding + charging), no still/look fade
	if resonator or ctx.force then
		stillTimer = stillSeconds()
		lastPitch, lastYaw = nil, nil
		fadeState.alpha = 1
		for _, w in ipairs(targets) do
			setShown(w, 1)
		end
		return
	end

	-- empty hands + other tools: look resets still clock; after StillSeconds settled, show
	if lookMoved(ctx) then
		stillTimer = 0
	else
		stillTimer = math.min(stillSeconds(), stillTimer + dt)
	end

	local show = stillTimer >= stillSeconds()
	local fadeTarget = sonic or targets[1]
	if show then
		hud.fade(fadeState, fadeTarget, true, dt, fadeInSeconds(), fadeOutSeconds())
		local a = fadeState.alpha or 1
		for _, w in ipairs(targets) do
			setShown(w, a)
		end
	else
		hud.fade(fadeState, fadeTarget, false, dt, fadeInSeconds(), fadeOutSeconds())
		local a = fadeState.alpha or 0
		if a <= 0.05 then
			for _, w in ipairs(targets) do
				setHidden(w)
			end
		else
			for _, w in ipairs(targets) do
				setShown(w, a)
			end
		end
	end
end

function reticle.restore()
	local targets = collectTargets()
	for _, w in ipairs(targets) do
		setShown(w, 1)
	end
	hud.unfade(fadeState)
	stillTimer, wasArmed, boundLog, toolLog = 0, false, false, false
	lastPitch, lastYaw = nil, nil
end

return reticle
