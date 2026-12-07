local hud = require("hud")
local config = require("config")

-- tadpole / seafrog chassis gauges (health, battery, optional heat)
-- hide while full and stable; any change keeps them up for TadpoleIdleSeconds
-- heat bar only exists on seafrog chassis; cool/empty counts as "full"
local tadpole = {}

local FULL_EPS = 0.01
local RISE = 0.005
local DROP = 0.005

local BAR_KINDS = {
	{ key = "Health", match = "Attribute_Health", highFull = true },
	{ key = "Energy", match = "Attribute_Energy", highFull = true },
	{ key = "Heat", match = "Attribute_Heat", highFull = false },
	{ key = "Temperature", match = "Attribute_Temperature", highFull = false },
	{ key = "Overheat", match = "Attribute_Overheat", highFull = false },
	{ key = "Overheating", match = "Attribute_Overheating", highFull = false },
}

local states = {}

local function idleSeconds()
	return config.TadpoleIdleSeconds or 6
end

local function kindFor(path)
	for _, k in ipairs(BAR_KINDS) do
		if path:find(k.match, 1, true) then
			return k
		end
	end
	local leaf = path:match("([^%.]+)$") or "TadpoleBar"
	-- heat-ish name without Attribute_ prefix still inverts full
	local highFull = not leaf:find("[Hh]eat") and not leaf:find("[Tt]emp") and not leaf:find("[Oo]verheat")
	return { key = leaf, match = leaf, highFull = highFull }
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

-- live attribute radials only (blueprint templates live under /Game/)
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

function tadpole.enabled()
	return config.Widgets.Tadpole
end

function tadpole.tick(dt, ctx)
	local bars = liveBars()
	local seen = {}

	for _, bar in ipairs(bars) do
		local key = bar.kind.key
		seen[key] = true
		local st = stateFor(key)
		local frac = readFrac(bar.widget)

		if frac ~= nil then
			if st.source ~= "value" then
				hud.debug("tadpole " .. key .. " value source: value")
				st.source = "value"
			end
			if st.last ~= nil then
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

		if st.timer > 0 then
			st.timer = st.timer - dt
		end

		-- unknown keeps visible; not-full stays up; change pulse uses timer
		local show = ctx.force or st.timer > 0 or frac == nil or not isFull(bar.kind, frac)
		hud.fade(st.fade, bar.widget, show, dt)
	end

	for key, st in pairs(states) do
		if not seen[key] then
			hud.unfade(st.fade)
			st.last, st.timer, st.source = nil, 0, nil
		end
	end
end

function tadpole.restore()
	for _, st in pairs(states) do
		hud.unfade(st.fade)
		st.last, st.timer, st.source = nil, 0, nil
	end
end

return tadpole
