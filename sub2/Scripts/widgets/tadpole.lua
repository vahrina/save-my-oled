local hud = require("hud")
local config = require("config")

-- tadpole / seafrog chassis gauges
-- health + battery radials; seafrog Overheating overlay (HeatIcon + HeatBar)
local tadpole = {}

local FULL_EPS = 0.01
local RISE = 0.005
local DROP = 0.005
local HEAT_RISE = 0.015
local HEAT_PARTS = { "HeatIcon", "HeatBar", "Container" }

local BAR_KINDS = {
	{ key = "Health", match = "Attribute_Health", highFull = true },
	{ key = "Energy", match = "Attribute_Energy", highFull = true },
}

local states = {}

local function idleSeconds()
	return config.TadpoleIdle or config.Idle or 3
end

local function gaugeFadeIn()
	return config.TadpoleFadeIn or 0.4
end

local function gaugeFadeOut()
	return config.TadpoleFadeOut or 1.0
end

-- smoothstep: less snap than linear opacity
local function ease(t)
	if t <= 0 then
		return 0
	end
	if t >= 1 then
		return 1
	end
	return t * t * (3 - 2 * t)
end

local function kindFor(path)
	for _, k in ipairs(BAR_KINDS) do
		if path:find(k.match, 1, true) then
			return k
		end
	end
	local leaf = path:match("([^%.]+)$") or "TadpoleBar"
	return { key = leaf, match = leaf, highFull = true }
end

local function isFull(kind, frac)
	if frac == nil then
		return false
	end
	if kind.highFull then
		return frac >= 1 - FULL_EPS
	end
	return frac <= FULL_EPS
end

local function childNamed(root, name)
	if not hud.valid(root) then
		return nil
	end
	local ok, w = pcall(function()
		return root[name]
	end)
	if ok and hud.valid(w) then
		return w
	end
	ok, w = pcall(function()
		local tree = root.WidgetTree
		return tree and tree[name]
	end)
	if ok and hud.valid(w) then
		return w
	end
	return nil
end

local function leafName(w)
	local ok, full = pcall(function()
		return w:GetFullName()
	end)
	if ok and type(full) == "string" then
		return full:match("([^%.%s]+)$")
	end
	return nil
end

local function findChild(root, want, depth)
	depth = depth or 0
	if not hud.valid(root) or depth > 8 then
		return nil
	end
	local direct = childNamed(root, want)
	if direct then
		return direct
	end
	if not hud.isA(root, "/Script/UMG.PanelWidget") then
		return nil
	end
	local ok, count = pcall(function()
		return root:GetChildrenCount()
	end)
	for i = 0, (ok and count or 0) - 1 do
		local okc, child = pcall(function()
			return root:GetChildAt(i)
		end)
		if okc and hud.valid(child) then
			if leafName(child) == want then
				return child
			end
			local nested = findChild(child, want, depth + 1)
			if nested then
				return nested
			end
		end
	end
	return nil
end

local function readFrac(bar)
	for _, prop in ipairs({ "Percent", "Progress", "CurrentPercent", "FillAmount", "BarPercent" }) do
		local ok, v = pcall(function()
			return bar[prop]
		end)
		if ok and type(v) == "number" then
			if v > 1.0 + FULL_EPS then
				return v / 100
			end
			return v
		end
	end

	local text = hud.findText(bar, function(s)
		return type(s) == "string" and s:match("%d") ~= nil
	end)
	if not text then
		return nil
	end
	local s = hud.getText(text)
	if not s then
		return nil
	end
	local n = tonumber((s:gsub("[^%d%.%-]", "")))
	if not n then
		return nil
	end
	if n > 1.0 + FULL_EPS then
		return n / 100
	end
	return n
end

local function readOverheatFrac()
	local set = hud.get("TadpoleOverheatSet", "UWEOverheatingAttributeSet", "BP_Tadpole", { anyPath = true })
	if not set then
		return nil
	end
	local ok, frac = pcall(function()
		local cur = set.Overheating.CurrentValue
		local max = set.MaxOverheating.CurrentValue
		if type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then
			return nil
		end
		return cur / max
	end)
	if ok then
		return frac
	end
	return nil
end

local function cacheParts(st, root, names)
	st.parts = {}
	for _, name in ipairs(names) do
		st.parts[name] = findChild(root, name)
	end
end

-- heat: fade sibling parts (avoid UMG multiply) + fight Collapsed
-- radial: fade widget root
local function applyVisual(st, w, a)
	local visual = ease(a)
	if st.parts then
		pcall(function()
			w:SetRenderOpacity(1)
		end)
		for name, part in pairs(st.parts) do
			if not hud.valid(part) then
				st.parts[name] = findChild(w, name)
				part = st.parts[name]
			end
			if part then
				pcall(function()
					part:SetRenderOpacity(visual)
				end)
			end
		end
		if a > 0.02 then
			local vis = hud.getVisibility(w)
			if vis == hud.Collapsed or vis == hud.Hidden then
				hud.setVisibility(w, hud.SelfHitTestInvisible)
			end
		end
	else
		pcall(function()
			w:SetRenderOpacity(visual)
		end)
	end
end

-- prefer in-progress fade widget (even if game Collapsed it)
local function liveHeatOverlay()
	local st = states.Heat
	if st and st.fade and (st.fade.alpha or 0) > 0.02 and hud.valid(st.fade.widget) then
		return st.fade.widget
	end
	local all = FindAllOf("WBP_TadpoleHUD_C")
	if not all then
		return nil
	end
	for _, o in pairs(all) do
		if hud.valid(o) then
			local path = o:GetFullName()
			if path:find("Transient", 1, true) then
				local over = childNamed(o, "Overheating") or findChild(o, "Overheating")
				if over then
					local vis = hud.getVisibility(over)
					if vis ~= hud.Collapsed and vis ~= hud.Hidden then
						return over
					end
				end
			end
		end
	end
	return nil
end

local function fadeGauge(st, w, show, dt, partNames)
	if st.fade.widget ~= w then
		local keep = st.fade.alpha
		st.fade.widget = w
		st.parts = nil
		if keep == nil then
			st.fade.alpha = show and 1 or 0
		end
		if partNames then
			cacheParts(st, w, partNames)
		end
	end
	local target = show and 1 or 0
	local duration = show and gaugeFadeIn() or gaugeFadeOut()
	local a = st.fade.alpha
	if a == nil then
		a = target
	end
	if not duration or duration <= 0 then
		a = target
	elseif a < target then
		a = math.min(target, a + dt / duration)
	elseif a > target then
		a = math.max(target, a - dt / duration)
	end
	st.fade.alpha = a
	applyVisual(st, w, a)
end

local function liveBars()
	local out = {}
	local all = FindAllOf("WBP_Tadpole_Attribute_RadialBar_C")
	if not all then
		return out
	end
	for _, o in pairs(all) do
		if hud.valid(o) then
			local path = o:GetFullName()
			if path:find("Transient", 1, true) then
				out[#out + 1] = { widget = o, path = path, kind = kindFor(path) }
			end
		end
	end
	return out
end

local function stateFor(key)
	local s = states[key]
	if not s then
		s = { fade = { name = "Tadpole." .. key }, last = nil, timer = 0, source = nil }
		states[key] = s
	end
	return s
end

local function tickGauge(key, widget, kind, frac, dt, ctx, seen, opts)
	seen[key] = true
	local st = stateFor(key)
	opts = opts or {}
	local heat = opts.heat

	if frac ~= nil then
		if st.source ~= "value" then
			hud.debug("tadpole " .. key .. " value source: value")
			st.source = "value"
		end
		if heat then
			-- stay up while hot; when empty, hold TadpoleIdle more
			if st.last == nil then
				if frac > FULL_EPS then
					st.timer = idleSeconds()
				end
			elseif st.last > FULL_EPS and frac <= FULL_EPS then
				st.timer = idleSeconds()
				hud.debug("tadpole heat cool hold: " .. tostring(idleSeconds()) .. "s")
			elseif (frac - st.last) >= HEAT_RISE then
				hud.debug("tadpole heat rose: " .. string.format("%.3f", frac))
			end
		elseif st.last ~= nil then
			local d = frac - st.last
			if d > RISE or d < -DROP then
				st.timer = idleSeconds()
				hud.debug("tadpole " .. key .. " changed: " .. string.format("%.3f", frac))
			end
		end
		st.last = frac
	elseif st.source ~= "none" then
		hud.debug("tadpole " .. key .. " value source: none")
		st.source = "none"
	end

	if st.timer > 0 and not ctx.busy then
		st.timer = st.timer - dt
	end

	local show
	if heat then
		show = ctx.force or (frac ~= nil and frac > FULL_EPS) or st.timer > 0
	else
		show = ctx.force or st.timer > 0 or frac == nil or not isFull(kind, frac)
	end
	fadeGauge(st, widget, show, dt, heat and HEAT_PARTS or nil)
end

function tadpole.enabled()
	return config.Widgets.Tadpole
end

-- seafrog climb prompt at bottom — gone forever (icon + black disc)
local climbHide = { name = "Tadpole.Climb" }

local function hideClimbing()
	local all = FindAllOf("WBP_TadpoleHUD_C")
	if not all then
		return
	end
	for _, o in pairs(all) do
		if hud.valid(o) then
			local path = o:GetFullName()
			if path:find("Transient", 1, true) then
				local climb = childNamed(o, "ClimbingAbility") or findChild(o, "ClimbingAbility")
				if climb then
					if climbHide.widget ~= climb and not climbHide.widget then
						climbHide.widget = climb
						climbHide.original = hud.getVisibility(climb)
						climbHide.hidden = true
					end
					local vis = hud.getVisibility(climb)
					if vis ~= nil and vis ~= hud.Hidden then
						hud.setVisibility(climb, hud.Hidden)
					end
					pcall(function()
						climb:SetRenderOpacity(0)
					end)
					for _, name in ipairs({
						"Back_3",
						"Fill_1",
						"Stroke_1",
						"Climbing",
						"Background",
						"Fill",
						"Stroke",
						"CanClimbIcon",
						"CannotClimbIcon",
					}) do
						local part = findChild(climb, name)
						if part then
							pcall(function()
								part:SetRenderOpacity(0)
							end)
						end
					end
				end
			end
		end
	end
end

function tadpole.tick(dt, ctx)
	local seen = {}

	for _, bar in ipairs(liveBars()) do
		tickGauge(bar.kind.key, bar.widget, bar.kind, readFrac(bar.widget), dt, ctx, seen)
	end

	local over = liveHeatOverlay()
	if over then
		tickGauge("Heat", over, { key = "Heat", highFull = false }, readOverheatFrac(), dt, ctx, seen, { heat = true })
	end

	hideClimbing()

	for key, st in pairs(states) do
		if not seen[key] then
			local heat = key == "Heat"
			if heat and hud.valid(st.fade.widget) and (st.fade.alpha or 0) > 0.02 then
				fadeGauge(st, st.fade.widget, false, dt, HEAT_PARTS)
			else
				if heat and hud.valid(st.fade.widget) then
					applyVisual(st, st.fade.widget, 1)
				end
				hud.unfade(st.fade)
				st.last, st.timer, st.source, st.parts = nil, 0, nil, nil
			end
		end
	end
end

function tadpole.restore()
	for _, st in pairs(states) do
		if hud.valid(st.fade.widget) and st.parts then
			applyVisual(st, st.fade.widget, 1)
		end
		hud.unfade(st.fade)
		st.last, st.timer, st.source, st.parts = nil, 0, nil, nil
	end
	if climbHide.hidden and hud.valid(climbHide.widget) then
		hud.setVisibility(climbHide.widget, climbHide.original or hud.SelfHitTestInvisible)
		pcall(function()
			climbHide.widget:SetRenderOpacity(1)
		end)
	end
	climbHide.hidden = false
end

return tadpole
