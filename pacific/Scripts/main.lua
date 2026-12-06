--[[
  SaveMyOled for Pacific Drive

  Separate idle:
    - hotbar — equip / HotbarContainer hooks
    - health — poll HealthChangePerSecond / AccumHealthInLastSecond
               + FilterPlayerDamage / ApplyFallDamage hooks only

  No SetPlayerHealthChangePerSecond hook (fires every tick = spam).
  No key binds.
  Hide = RenderOpacity lerp to 0 (sub2-style fade). Always keep Visibility Visible
  (old builds left Visibility=Hidden; opacity alone cannot undo that).
  Re-assert opacity every poll — game Fade_In fights us.
]]

local config = require("config")

local MOD = "[SaveMyOled]"
local VIS_VISIBLE = 0 -- ESlateVisibility::Visible
local MAX_DT = 0.25

local lastHotbar = 0
local lastHealth = 0
local lastTick = os.clock()
local hotbarHidden = false
local healthHidden = false
local missionHidden = true
local missionExpanded = false -- sticky: true after expand, false after collapse

local hotbarWidgets = {}
local healthWidgets = {}
local missionWidgets = {}
local alwaysHideWidgets = {} -- [fullName]=widget — forever opacity 0
local fadeStates = {} -- [fullName]={ alpha, applied } — sub2 hud.fade style
local loggedTrack = {}

local hotbarContainer = nil
local characterManager = nil
local healthReceiver = nil
local uiManager = nil -- BP_UIManager — HUDExpanded is live Tab expand state

local prevHotbarSel = nil
local prevHotbarSig = nil
local prevHps = nil
local prevAccum = nil
local hooksReady = false
local lastHealthLog = 0

local function log(msg)
    print(string.format("%s %s\n", MOD, msg))
end

local function now()
    return os.clock()
end

local function lower(s)
    return string.lower(s or "")
end

local function containsAny(hay, list)
    hay = lower(hay)
    for _, sub in ipairs(list or {}) do
        if sub ~= "" and string.find(hay, lower(sub), 1, true) then
            return true
        end
    end
    return false
end

local function markHotbar(reason)
    lastHotbar = now()
    if reason then
        log("hotbar: " .. reason)
    end
end

local function markHealth(reason)
    lastHealth = now()
    -- rate-limit health logs (hook/poll can still be chatty)
    if reason and (now() - lastHealthLog) > 0.5 then
        lastHealthLog = now()
        log("health: " .. reason)
    end
end

local function setMissionExpanded(expanded, reason)
    if missionExpanded == expanded then
        return
    end
    missionExpanded = expanded
    log("missions: " .. (expanded and "expanded" or "collapsed") .. (reason and (" (" .. reason .. ")") or ""))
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
        return nil
    end)
    return ok and name or nil
end

local function isLiveHudInstance(full)
    if not full then
        return false
    end
    if not string.find(full, "Transient", 1, true) then
        return false
    end
    if config.RequireSubstring and not string.find(full, config.RequireSubstring, 1, true) then
        return false
    end
    if containsAny(full, config.ExcludeSubstrings) then
        return false
    end
    return true
end

local function setOpacity(widget, value)
    pcall(function()
        widget:SetRenderOpacity(value)
    end)
end

local function ensureVisible(widget)
    pcall(function()
        widget:SetVisibility(VIS_VISIBLE)
    end)
end

-- snap opacity (always-hide / boot). No lerp.
local function apply(widget, wantHidden)
    if not widget or not widget:IsValid() then
        return
    end
    ensureVisible(widget)
    setOpacity(widget, wantHidden and 0.0 or 1.0)
end

-- snap + reset fade state (boot / always-hide only — never mid-fade rebind)
local function applyBucket(bucket, wantHidden)
    for full, w in pairs(bucket) do
        apply(w, wantHidden)
        fadeStates[full] = { alpha = wantHidden and 0.0 or 1.0, applied = wantHidden and 0.0 or 1.0 }
    end
end

-- sub2-style fade. No GetRenderOpacity — native call can crash on PD UE4.
local function fadeWidget(full, widget, show, dt)
    if not widget or not widget:IsValid() then
        return
    end

    local state = fadeStates[full]
    if not state then
        -- start from hidden so first show eases in (avoids pop)
        state = { alpha = 0.0, applied = nil }
        fadeStates[full] = state
    end

    local target = show and 1.0 or 0.0
    local duration = show and (config.FadeInSeconds or 0.35) or (config.FadeOutSeconds or 0.55)
    if not duration or duration <= 0 then
        state.alpha = target
    else
        -- ease toward target; direction change keeps current alpha (no snap)
        local step = dt / duration
        if state.alpha < target then
            state.alpha = math.min(target, state.alpha + step)
        elseif state.alpha > target then
            state.alpha = math.max(target, state.alpha - step)
        end
        -- softstep near ends — less stair-step at 33ms poll
        if math.abs(state.alpha - target) < 0.02 then
            state.alpha = target
        end
    end

    -- always re-assert (game fade fights us). never GetRenderOpacity on PD.
    ensureVisible(widget)
    setOpacity(widget, state.alpha)
    state.applied = state.alpha
end

local function fadeBucket(bucket, show, dt)
    for full, w in pairs(bucket) do
        fadeWidget(full, w, show, dt)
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
        log(string.format("track %s", classNameOf(widget) or "?"))
    end
end

local function collectClass(className, bucket)
    local list = FindAllOf(className)
    if not list then
        return
    end
    for _, w in pairs(list) do
        if w and w:IsValid() then
            local full = fullNameOf(w)
            if isLiveHudInstance(full) then
                remember(bucket, w)
            end
        end
    end
end

local function prune(bucket, seen)
    for full, _ in pairs(bucket) do
        if not seen[full] then
            bucket[full] = nil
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
    if #parts == 0 then
        return nil
    end
    return table.concat(parts, "|")
end

local function bindHotbarContainer()
    local list = FindAllOf("HotbarContainer") or FindAllOf("BP_HotbarContainer_C")
    if not list then
        return
    end
    for _, c in pairs(list) do
        if c and c:IsValid() then
            local name = fullNameOf(c) or ""
            if string.find(name, "MainCharacterManager", 1, true) then
                local ok, sel = pcall(function()
                    return c.CurSelected
                end)
                if ok and type(sel) == "number" then
                    hotbarContainer = c
                    return
                end
            end
        end
    end
end

local function bindCharacterManager()
    local list = FindAllOf("BP_MainCharacterManager_C")
    if not list then
        return
    end
    for _, m in pairs(list) do
        if m and m:IsValid() then
            local name = fullNameOf(m) or ""
            if string.find(name, "Transient", 1, true) then
                characterManager = m
                pcall(function()
                    local hb = m.HotbarShortcuts
                    if hb and hb:IsValid() then
                        hotbarContainer = hb
                    end
                end)
                return
            end
        end
    end
end

local function bindHealthReceiver()
    local list = FindAllOf("AC_PlayerHealthReceiverHelper_C")
    if not list then
        return
    end
    for _, r in pairs(list) do
        if r and r:IsValid() then
            local name = fullNameOf(r) or ""
            if string.find(name, "Transient", 1, true) then
                healthReceiver = r
                return
            end
        end
    end
end

local function bindUiManager()
    if uiManager and uiManager:IsValid() then
        return
    end
    uiManager = nil
    local list = FindAllOf("BP_UIManager_C")
    if not list then
        return
    end
    for _, m in pairs(list) do
        if m and m:IsValid() then
            local name = fullNameOf(m) or ""
            if string.find(name, "Transient", 1, true) then
                local ok, expanded = pcall(function()
                    return m.HUDExpanded
                end)
                if ok and type(expanded) == "boolean" then
                    uiManager = m
                    log("bound BP_UIManager")
                    return
                end
            end
        end
    end
end

local function collectAlwaysHide()
    local seen = {}
    for _, spec in ipairs(config.AlwaysHide or {}) do
        local list = FindAllOf(spec.class)
        if list then
            for _, parent in pairs(list) do
                if parent and parent:IsValid() then
                    local pname = fullNameOf(parent) or ""
                    if isLiveHudInstance(pname) then
                        local child = nil
                        if spec.child then
                            pcall(function()
                                child = parent[spec.child]
                                    or (parent.WidgetTree and parent.WidgetTree[spec.child])
                            end)
                        else
                            child = parent
                        end
                        if child and child:IsValid() then
                            local full = fullNameOf(child)
                            if full then
                                seen[full] = true
                                alwaysHideWidgets[full] = child
                                if not loggedTrack["always:" .. full] then
                                    loggedTrack["always:" .. full] = true
                                    log("always-hide " .. (spec.child or spec.class))
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    prune(alwaysHideWidgets, seen)
end

local function rebind()
    local seenHotbar = {}
    local seenHealth = {}
    local seenMission = {}

    for _, className in ipairs(config.HotbarClasses or {}) do
        collectClass(className, hotbarWidgets)
    end
    for _, className in ipairs(config.HealthClasses or {}) do
        collectClass(className, healthWidgets)
    end
    for _, className in ipairs(config.MissionClasses or {}) do
        collectClass(className, missionWidgets)
    end

    for full, w in pairs(hotbarWidgets) do
        if w and w:IsValid() then
            seenHotbar[full] = true
        end
    end
    for full, w in pairs(healthWidgets) do
        if w and w:IsValid() then
            seenHealth[full] = true
        end
    end
    for full, w in pairs(missionWidgets) do
        if w and w:IsValid() then
            seenMission[full] = true
        end
    end

    prune(hotbarWidgets, seenHotbar)
    prune(healthWidgets, seenHealth)
    prune(missionWidgets, seenMission)
    collectAlwaysHide()

    bindHotbarContainer()
    bindCharacterManager()
    bindHealthReceiver()
    bindUiManager()

    -- do NOT snap faded buckets here — resets mid-lerp every RebindMs (jank)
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
            markHotbar("select " .. tostring(sel))
        end
        prevHotbarSel = sel
    end

    local sig = hotbarSignature(hotbarContainer)
    if sig and prevHotbarSig ~= nil and sig ~= prevHotbarSig then
        markHotbar("equip")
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
            -- only act when rate is meaningful (damage or heal in progress)
            if math.abs(hps) > 0.05 then
                markHealth(string.format("hps %.2f", hps))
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
                markHealth(string.format("accum %.2f", accum))
            end
            prevAccum = accum
        end
    end
end

local function tickGroup(bucket, hiddenFlag, lastAct, label, dt)
    local count = 0
    for _ in pairs(bucket) do
        count = count + 1
    end
    if count == 0 then
        return hiddenFlag
    end

    local idle = now() - lastAct
    local wantHidden = idle >= (config.IdleSeconds or 3.0)

    fadeBucket(bucket, not wantHidden, dt)

    if wantHidden ~= hiddenFlag then
        log(string.format("%s %s n=%d idle=%.1fs", wantHidden and "HIDE" or "SHOW", label, count, idle))
    end
    return wantHidden
end

-- Live mirror BP_UIManager.HUDExpanded (Tab expand). No linger, no sticky hooks.
local function tickMissions(dt)
    local count = 0
    for _ in pairs(missionWidgets) do
        count = count + 1
    end
    if count == 0 then
        return
    end

    if not uiManager or not uiManager:IsValid() then
        bindUiManager()
    end

    local expanded = false
    if uiManager and uiManager:IsValid() then
        local ok, v = pcall(function()
            return uiManager.HUDExpanded
        end)
        if ok and v == true then
            expanded = true
        end
    end

    -- HUDExpanded polarity inverted vs Tab peek (true at rest / collapsed)
    setMissionExpanded(not expanded, "hud")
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
    -- kick prompt etc — always keep down (no fade)
    applyBucket(alwaysHideWidgets, true)
end

local function setupHooks()
    if hooksReady then
        return
    end
    hooksReady = true

    local function hook(path, kind, reason)
        local ok, err = pcall(function()
            RegisterHook(path, function()
                if kind == "hotbar" then
                    markHotbar(reason)
                else
                    markHealth(reason)
                end
            end)
        end)
        if ok then
            log("hook ok " .. reason)
        else
            log("hook fail " .. reason .. " " .. tostring(err))
        end
    end

    hook("/Script/PenDriverInventory.HotbarContainer:OnShortcutActivated", "hotbar", "activate")
    hook("/Script/PenDriverInventory.HotbarContainer:HotbarShortcutActivated", "hotbar", "activated")
    hook("/Script/PenDriverInventory.HotbarContainer:HotbarShortcutSet", "hotbar", "set")
    hook("/Script/PenDriverInventory.HotbarContainer:OnShortcutCleared", "hotbar", "clear")

    local mgr = "/Game/Systems/Managers/BP_MainCharacterManager.BP_MainCharacterManager_C:"
    -- NOT SetPlayerHealthChangePerSecond — tick spam
    -- NOT ApplyFallDamage — fires on every landing, even tiny jumps
    -- FilterPlayerDamage: only when Incoming Damage > 0
    pcall(function()
        RegisterHook(mgr .. "FilterPlayerDamage", function(_, incoming, valid)
            local function num(v)
                if type(v) == "number" then
                    return v
                end
                if v ~= nil then
                    local ok, x = pcall(function()
                        if v.get then
                            return v:get()
                        end
                        return nil
                    end)
                    if ok and type(x) == "number" then
                        return x
                    end
                end
                return nil
            end
            local dmg = num(valid) or num(incoming)
            if dmg and math.abs(dmg) > 0.5 then
                markHealth(string.format("dmg %.1f", dmg))
            end
        end)
        log("hook ok filter-dmg")
    end)

    -- HUDExpanded on BP_UIManager is polled each tick; optional hook for snappier log
    pcall(function()
        RegisterHook("/Game/Systems/Managers/BP_UIManager.BP_UIManager_C:SetHudExpanded", function(_, expanded)
            local v = expanded
            if type(v) ~= "boolean" and v ~= nil then
                local ok, x = pcall(function()
                    if v.get then
                        return v:get()
                    end
                    return nil
                end)
                if ok then
                    v = x
                end
            end
            if type(v) == "boolean" then
                setMissionExpanded(not v, "set-hud")
            end
        end)
        log("hook ok SetHudExpanded")
    end)
end

log("loading")
markHotbar("boot")
markHealth("boot")
missionExpanded = false
setupHooks()

pcall(function()
    RegisterConsoleCommandHandler("savemyoled_dump", function()
        ExecuteInGameThread(function()
            log("hps=" .. tostring(prevHps) .. " accum=" .. tostring(prevAccum))
            log("hotbarSel=" .. tostring(prevHotbarSel))
            log("hidden hotbar=" .. tostring(hotbarHidden) .. " health=" .. tostring(healthHidden))
        end)
        return true
    end)
end)

local rebindAccum = 0
local pollMs = config.PollMs or 100
local rebindMs = config.RebindMs or 5000

LoopAsync(pollMs, function()
    ExecuteInGameThread(function()
        local t = now()
        local dt = math.min(math.max(t - lastTick, 0), MAX_DT)
        lastTick = t

        rebindAccum = rebindAccum + pollMs
        if rebindAccum >= rebindMs then
            rebindAccum = 0
            pcall(rebind)
        end
        pcall(pollHotbar)
        pcall(pollHealth)
        pcall(tickHide, dt)
    end)
    return false
end)

ExecuteInGameThread(function()
    pcall(rebind)
    -- force visible on first bind after load/reload
    hotbarHidden = false
    healthHidden = false
    missionHidden = true
    applyBucket(hotbarWidgets, false)
    applyBucket(healthWidgets, false)
    applyBucket(missionWidgets, true)
    applyBucket(alwaysHideWidgets, true)
end)

log("loop started")
