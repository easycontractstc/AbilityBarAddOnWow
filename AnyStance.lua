-- AbilityBarAddOnWow: AnyStance
-- Per-ability "Any stance" option, for stance-bound abilities you use through your own
-- stance-dance macros (Overpower or Execute while in Defensive Stance...).
--
-- In the wrong stance the game simply reports such an ability as unusable, so the bar
-- would grey it out and the glow would skip it. With "Any stance" on, the add-on uses the
-- ability's real conditions instead:
--   * Overpower - for 5 seconds after your target dodges (UNIT_COMBAT "DODGE" on the
--                 target), or while the game's own proc glow is up for it.
--   * Revenge   - for 5 seconds after you block, dodge or parry (UNIT_COMBAT on you), or
--                 while the game's proc glow is up.
--   * Execute   - while the target is below 20% health. Enemy health is hidden from
--                 add-ons in combat, so the game turns "below 20%" into an opacity value
--                 for the glow and the button (UnitHealthPercent with a curve).
--   * anything else - just off cooldown (and in range, if that setting is on).
-- Rage: in the wrong stance the game won't say whether you can afford it, so your rage is
-- compared with the spell's cost when those numbers are visible.

local _, ns = ...

local WINDOW = 5 -- seconds a dodge/block/parry keeps Overpower/Revenge available

local windows = {} -- [spell name] = time the window closes

-- Abilities that open for a few seconds after something happens.
local REACTIVE = { ["Overpower"] = true, ["Revenge"] = true }

-- Proc windows for the countdown shown inside the button: seconds the ability stays
-- usable after it opens.
local PROC_WINDOW = {
    ["Overpower"] = 5, ["Revenge"] = 5, ["Victory Rush"] = 20,
    ["Riposte"] = 5, ["Counterattack"] = 5, ["Mongoose Bite"] = 5,
}

local wasUsable = {} -- [spell name] = what the game said last time

-- The game's own usable answer for a proc ability: when it turns usable and no window is
-- open (e.g. Victory Rush after a kill, or a dodge we didn't see), open one.
function ns:NoteProcUsable(name, usable)
    local length = name and PROC_WINDOW[name]
    if not length then return end
    if usable and not wasUsable[name] then
        local closes = windows[name]
        if not closes or GetTime() >= closes then
            windows[name] = GetTime() + length
        end
    end
    wasUsable[name] = usable and true or false
end

-- Seconds left in an ability's proc window, or nil.
function ns:ProcRemaining(name)
    local closes = name and windows[name]
    if closes then
        local left = closes - GetTime()
        if left > 0 then return left end
    end
    return nil
end

-- Abilities that need the target below a health share.
local HEALTH_GATED = { ["Execute"] = 0.2 }

-- The game's own "this proc is up" glow, if it shows one for this spell.
local function Overlayed(spellID)
    local api = C_SpellActivationOverlay
    if not (api and api.IsSpellOverlayed and spellID) then return false end
    local ok, on = pcall(api.IsSpellOverlayed, spellID)
    return ok and on == true
end

-- For an ability with "Any stance" on that the game calls unusable (likely the stance):
-- returns whether to treat it as usable, and a health threshold if it only counts while
-- the target is below that share (Execute).
function ns:AnyStanceUsable(spellName, spellID)
    if Overlayed(spellID) then
        return true, nil
    end
    if REACTIVE[spellName] then
        local closes = windows[spellName]
        return closes ~= nil and GetTime() < closes, nil
    end
    local threshold = HEALTH_GATED[spellName]
    if threshold then
        return true, threshold
    end
    return true, nil
end

-- Can you afford it? Compares the spell's cost with your power. If the game hides either
-- number, it assumes you can.
function ns:CanAffordSpell(spell)
    if not (C_Spell and C_Spell.GetSpellPowerCost) then return true end
    local ok, enough = pcall(function()
        local costs = C_Spell.GetSpellPowerCost(spell)
        if type(costs) ~= "table" then return true end
        for _, cost in ipairs(costs) do
            if cost.minCost and cost.minCost > 0 and UnitPower("player", cost.type) < cost.minCost then
                return false
            end
        end
        return true
    end)
    return not ok or enough
end

-- Health gate ----------------------------------------------------------------------------

local curves = {} -- ["threshold:below:above"] = curve

-- A value that is `below` while the target is under `threshold` health and `above`
-- otherwise. It may be secret: only hand it to the game (SetAlpha...).
function ns:HealthGateValue(threshold, below, above)
    if not UnitExists("target") or UnitIsDead("target") then return above end
    if not (UnitHealthPercent and C_CurveUtil and C_CurveUtil.CreateCurve) then
        -- Older clients: plain numbers.
        local max = UnitHealthMax("target")
        if not max or max == 0 then return above end
        return (UnitHealth("target") / max < threshold) and below or above
    end
    local key = threshold .. ":" .. below .. ":" .. above
    local curve = curves[key]
    if not curve then
        curve = C_CurveUtil.CreateCurve()
        curve:AddPoint(0, below)
        curve:AddPoint(threshold - 0.0001, below)
        curve:AddPoint(threshold, above)
        curve:AddPoint(1, above)
        curves[key] = curve
    end
    return UnitHealthPercent("target", true, curve)
end

-- Tracking dodges, blocks and parries ---------------------------------------------------

function ns:CreateAnyStanceTracking()
    local events = CreateFrame("Frame")
    -- UNIT_COMBAT: unit, action ("DODGE"...), ... ; UNIT_SPELLCAST_SUCCEEDED: unit, castGUID, spellID
    events:SetScript("OnEvent", function(_, event, unit, second, third)
        local action, spellID = second, third
        if event == "UNIT_COMBAT" then
            local now = GetTime()
            if unit == "target" and action == "DODGE" then
                windows["Overpower"] = now + WINDOW
            elseif unit == "player" and (action == "BLOCK" or action == "DODGE" or action == "PARRY") then
                windows["Revenge"] = now + WINDOW
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            -- Used it: the window closes.
            local ok, name = pcall(function()
                if issecretvalue and issecretvalue(spellID) then return nil end
                return (ns.C.GetSpellInfo(spellID))
            end)
            if ok and name and windows[name] then
                windows[name] = nil
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            windows["Overpower"] = nil -- the dodge was by the previous target
        end
    end)
    pcall(events.RegisterUnitEvent, events, "UNIT_COMBAT", "target", "player")
    ns.C.TryRegisterEvent(events, "UNIT_SPELLCAST_SUCCEEDED", "player")
    ns.C.TryRegisterEvent(events, "PLAYER_TARGET_CHANGED")
end
