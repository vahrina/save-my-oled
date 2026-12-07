--[[
  SaveMyOled / Pacific Drive
  hotbar + health idle fade; missions follow BP_UIManager.HUDExpanded;
  kick prompt always hidden. opacity lerp only (Visibility stays Visible).
]]

---@diagnostic disable: undefined-global

local config = require("config")

local MOD = "[SaveMyOled]"
local VIS_VISIBLE = 0
local MAX_DT = 0.25

local lastHotbar, lastHealth, lastTick = 0, 0, os.clock()
local hotbarHidden, healthHidden, missionHidden = false, false, true
local hotbarWidgets, healthWidgets, missionWidgets, alwaysHideWidgets = {}, {}, {}, {}
local fadeStates, loggedTrack = {}, {}

local hotbarContainer, characterManager, healthReceiver, uiManager
local prevHotbarSel, prevHotbarSig, prevHps, prevAccum
local hooksReady = false

local function log(msg)
	if config.Debug then
		print(string.format("%s %s\n", MOD, msg))
	end
end

local function now()
	return os.clock()
end

local function fullNameOf(obj)
	local ok, name = pcall(function()
		return obj:GetFullName()
	end)
	return ok and name or nil
end

local function classNameOf(obj)
	local ok, name = pcall(function()
		local c = obj:GetClass()
		if c and c:IsValid() then
			return c:GetFName():ToString()
		end
	end)
	return ok and name or nil
end

local function isLiveHud(full)
	if not full or not full:find("Transient", 1, true) then
		return false
	end
	if config.RequireSubstring and not full:find(config.RequireSubstring, 1, true) then
		return false
	end
	for _, sub in ipairs(config.ExcludeSubstrings or {}) do
		if sub ~= "" and full:lower():find(sub:lower(), 1, true) then
			return false
		end
	end
	return true
end

local function setOpacity(w, value)
	pcall(function()
		w:SetVisibility(VIS_VISIBLE)
		w:SetRenderOpacity(value)
	end)
end

local function applyBucket(bucket, wantHidden)
	local a = wantHidden and 0.0 or 1.0
	for full, w in pairs(bucket) do
		if w and w:IsValid() then
			setOpacity(w, a)
		end
		fadeStates[full] = { alpha = a }
	end
end

local function fadeBucket(bucket, show, dt)
	local target = show and 1.0 or 0.0
	local duration = show and (config.FadeInSeconds or 0.35) or (config.FadeOutSeconds or 0.55)
	for full, w in pairs(bucket) do
		if w and w:IsValid() then
			local state = fadeStates[full]
			if not state then
				state = { alpha = 0.0 }
				fadeStates[full] = state
			end
			if not duration or duration <= 0 then
				state.alpha = target
			elseif state.alpha < target then
				state.alpha = math.min(target, state.alpha + dt / duration)
			elseif state.alpha > target then
				state.alpha = math.max(target, state.alpha - dt / duration)
			end
			if math.abs(state.alpha - target) < 0.02 then
				state.alpha = target
			end
			setOpacity(w, state.alpha)
		end
	end
end

local function remember(bucket, widget)
	local full = fullNameOf(widget)
	if not full then
		return
	end
	bucket[full] = widget
	if not loggedTrack[full] then
		loggedTrack[full] = true
		log("track " .. (classNameOf(widget) or "?"))
	end
end

local function collectClass(className, bucket)
	local list = FindAllOf(className)
	if not list then
		return
	end
	for _, w in pairs(list) do
		if w and w:IsValid() and isLiveHud(fullNameOf(w)) then
			remember(bucket, w)
		end
	end
end

local function prune(bucket, seen)
	for full in pairs(bucket) do
		if not seen[full] then
			bucket[full] = nil
		end
	end
end

local function markLive(bucket)
	local seen = {}
	for full, w in pairs(bucket) do
		if w and w:IsValid() then
			seen[full] = true
		end
	end
	prune(bucket, seen)
end

local function findTransient(className, pred)
	local list = FindAllOf(className)
	if not list then
		return nil
	end
	for _, o in pairs(list) do
		if o and o:IsValid() then
			local name = fullNameOf(o) or ""
			if name:find("Transient", 1, true) and (not pred or pred(o, name)) then
				return o
			end
		end
	end
end

local function hotbarSignature(container)
	if not container or not container:IsValid() then
		return nil
	end
	local parts = {}
	local ok, sel = pcall(function()
		return container.CurSelected
	end)
	if ok and sel ~= nil then
		parts[#parts + 1] = "sel=" .. tostring(sel)
	end
	pcall(function()
		local shortcuts = container.Shortcuts
		if not shortcuts or not shortcuts.GetArrayNum then
			return
		end
		local n = shortcuts:GetArrayNum()
		if type(n) ~= "number" then
			return
		end
		for i = 1, math.min(n, 12) do
			local okE, elem = pcall(function()
				return shortcuts:Get(i)
			end)
			local itemId = "empty"
			if okE and elem and type(elem) == "userdata" then
				pcall(function()
					local item = elem.ShortcutItem
					if (not item or not item:IsValid()) and elem.GetShortcutItem then
						item = elem:GetShortcutItem()
					end
					if item and item:IsValid() then
						itemId = classNameOf(item) or "item"
					end
				end)
			end
			parts[#parts + 1] = "s" .. i .. "=" .. itemId
		end
	end)
	return #parts > 0 and table.concat(parts, "|") or nil
end

local function bindManagers()
	characterManager = findTransient("BP_MainCharacterManager_C")
	if characterManager then
		pcall(function()
			local hb = characterManager.HotbarShortcuts
			if hb and hb:IsValid() then
				hotbarContainer = hb
			end
		end)
	end
	if not hotbarContainer then
		local list = FindAllOf("HotbarContainer") or FindAllOf("BP_HotbarContainer_C")
		if list then
			for _, c in pairs(list) do
				if c and c:IsValid() then
					local name = fullNameOf(c) or ""
					if name:find("MainCharacterManager", 1, true) then
						local ok, sel = pcall(function()
							return c.CurSelected
						end)
						if ok and type(sel) == "number" then
							hotbarContainer = c
							break
						end
					end
				end
			end
		end
	end
	healthReceiver = findTransient("AC_PlayerHealthReceiverHelper_C")
	if not (uiManager and uiManager:IsValid()) then
		uiManager = findTransient("BP_UIManager_C", function(m)
			local ok, v = pcall(function()
				return m.HUDExpanded
			end)
			return ok and type(v) == "boolean"
		end)
	end
end

local function collectAlwaysHide()
	local seen = {}
	for _, spec in ipairs(config.AlwaysHide or {}) do
		local list = FindAllOf(spec.class)
		if list then
			for _, parent in pairs(list) do
				if parent and parent:IsValid() and isLiveHud(fullNameOf(parent)) then
					local child = parent
					if spec.child then
						pcall(function()
							child = parent[spec.child] or (parent.WidgetTree and parent.WidgetTree[spec.child])
						end)
					end
					if child and child:IsValid() then
						local full = fullNameOf(child)
						if full then
							seen[full] = true
							alwaysHideWidgets[full] = child
						end
					end
				end
			end
		end
	end
	prune(alwaysHideWidgets, seen)
end

local function bucketHasLive(bucket)
	for _, w in pairs(bucket) do
		if w and w:IsValid() then
			return true
		end
	end
	return false
end

local function rebind(force)
	markLive(hotbarWidgets)
	markLive(healthWidgets)
	markLive(missionWidgets)

	-- FindAllOf is expensive on PD; only rescan when missing or forced
	if force or not bucketHasLive(hotbarWidgets) then
		for _, className in ipairs(config.HotbarClasses or {}) do
			collectClass(className, hotbarWidgets)
		end
	end
	if force or not bucketHasLive(healthWidgets) then
		for _, className in ipairs(config.HealthClasses or {}) do
			collectClass(className, healthWidgets)
		end
	end
	if force or not bucketHasLive(missionWidgets) then
		for _, className in ipairs(config.MissionClasses or {}) do
			collectClass(className, missionWidgets)
		end
	end

	collectAlwaysHide()
	bindManagers()
	applyBucket(alwaysHideWidgets, true)
end

local function pollHotbar()
	if not hotbarContainer or not hotbarContainer:IsValid() then
		return
	end
	local ok, sel = pcall(function()
		return hotbarContainer.CurSelected
	end)
	if ok and type(sel) == "number" then
		if prevHotbarSel ~= nil and sel ~= prevHotbarSel then
			lastHotbar = now()
		end
		prevHotbarSel = sel
	end
	local sig = hotbarSignature(hotbarContainer)
	if sig and prevHotbarSig ~= nil and sig ~= prevHotbarSig then
		lastHotbar = now()
	end
	if sig then
		prevHotbarSig = sig
	end
end

local function pollHealth()
	if characterManager and characterManager:IsValid() then
		local ok, hps = pcall(function()
			return characterManager.HealthChangePerSecond
		end)
		if ok and type(hps) == "number" then
			if math.abs(hps) > 0.05 then
				lastHealth = now()
			end
			prevHps = hps
		end
	end
	if healthReceiver and healthReceiver:IsValid() then
		local ok, accum = pcall(function()
			return healthReceiver.AccumHealthInLastSecond
		end)
		if ok and type(accum) == "number" then
			if prevAccum ~= nil and math.abs(accum - prevAccum) > 0.05 then
				lastHealth = now()
			end
			prevAccum = accum
		end
	end
end

local function bucketEmpty(bucket)
	return next(bucket) == nil
end

local function tickGroup(bucket, hiddenFlag, lastAct, label, dt)
	if bucketEmpty(bucket) then
		return hiddenFlag
	end
	local idle = now() - lastAct
	local wantHidden = idle >= (config.IdleSeconds or 3)
	fadeBucket(bucket, not wantHidden, dt)
	if wantHidden ~= hiddenFlag then
		log(string.format("%s %s idle=%.1fs", wantHidden and "HIDE" or "SHOW", label, idle))
	end
	return wantHidden
end

-- HUDExpanded true at rest (collapsed) → hide; false while Tab expand → show
local function tickMissions(dt)
	if bucketEmpty(missionWidgets) then
		return
	end
	if not uiManager or not uiManager:IsValid() then
		bindManagers()
	end
	local expanded = false
	if uiManager and uiManager:IsValid() then
		local ok, v = pcall(function()
			return uiManager.HUDExpanded
		end)
		expanded = ok and v == true
	end
	local wantHidden = expanded
	fadeBucket(missionWidgets, not wantHidden, dt)
	if wantHidden ~= missionHidden then
		missionHidden = wantHidden
		log(wantHidden and "HIDE missions" or "SHOW missions")
	end
end

local function tickHide(dt)
	hotbarHidden = tickGroup(hotbarWidgets, hotbarHidden, lastHotbar, "hotbar", dt)
	healthHidden = tickGroup(healthWidgets, healthHidden, lastHealth, "health", dt)
	tickMissions(dt)
	applyBucket(alwaysHideWidgets, true)
end

local function setupHooks()
	if hooksReady then
		return
	end
	hooksReady = true

	local function hook(path, onFire)
		pcall(function()
			RegisterHook(path, onFire)
		end)
	end

	local hb = "/Script/PenDriverInventory.HotbarContainer:"
	hook(hb .. "OnShortcutActivated", function()
		lastHotbar = now()
	end)
	hook(hb .. "HotbarShortcutActivated", function()
		lastHotbar = now()
	end)
	hook(hb .. "HotbarShortcutSet", function()
		lastHotbar = now()
	end)
	hook(hb .. "OnShortcutCleared", function()
		lastHotbar = now()
	end)

	-- not SetPlayerHealthChangePerSecond (tick spam), not ApplyFallDamage (false positives)
	hook(
		"/Game/Systems/Managers/BP_MainCharacterManager.BP_MainCharacterManager_C:FilterPlayerDamage",
		function(_, incoming, valid)
			local function num(v)
				if type(v) == "number" then
					return v
				end
				if v ~= nil then
					local ok, x = pcall(function()
						return v.get and v:get() or nil
					end)
					if ok and type(x) == "number" then
						return x
					end
				end
			end
			local dmg = num(valid) or num(incoming)
			if dmg and math.abs(dmg) > 0.5 then
				lastHealth = now()
			end
		end
	)
end

lastHotbar, lastHealth = now(), now()
setupHooks()

pcall(function()
	RegisterConsoleCommandHandler("savemyoled_dump", function()
		ExecuteInGameThread(function()
			print(
				string.format(
					"%s hps=%s accum=%s sel=%s hidden hotbar=%s health=%s missions=%s\n",
					MOD,
					tostring(prevHps),
					tostring(prevAccum),
					tostring(prevHotbarSel),
					tostring(hotbarHidden),
					tostring(healthHidden),
					tostring(missionHidden)
				)
			)
		end)
		return true
	end)
end)

local rebindEvery = config.RebindSeconds or 10
local nextRebind = now() + 1.0
local tickFrames = config.TickFrames or 2

-- game-thread frame loop; avoid LoopAsync+ExecuteInGameThread queue pileup
LoopInGameThreadAfterFrames(tickFrames, function()
	local t = now()
	local dt = math.min(math.max(t - lastTick, 0), MAX_DT)
	lastTick = t
	if t >= nextRebind then
		nextRebind = t + rebindEvery
		pcall(rebind, false)
	end
	pcall(pollHotbar)
	pcall(pollHealth)
	pcall(tickHide, dt)
end)

ExecuteInGameThread(function()
	pcall(rebind, true)
	hotbarHidden, healthHidden, missionHidden = false, false, true
	applyBucket(hotbarWidgets, false)
	applyBucket(healthWidgets, false)
	applyBucket(missionWidgets, true)
	applyBucket(alwaysHideWidgets, true)
end)
