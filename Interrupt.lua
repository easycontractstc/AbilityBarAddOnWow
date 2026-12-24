-- AbilityBarAddOnWow: Interrupt
-- Interrupt alert: while your target is casting something interruptible, any interrupt
-- ability on the bar (main bar or nameplate buttons) that's ready gets a pulsing red glow.
--
-- "Interrupt ability" = known interrupts (Pummel, Shield Bash, Kick, Counterspell...) or a
-- spell whose description mentions interrupting; a macro counts through its #showtooltip
-- spell. "Ready" = off cooldown, usable (enough rage, right stance) and in range.
--
-- Works with the engine's hidden combat values the same way as the priority glow: the red
-- glow sits behind two frames whose opacity the game sets:
--   cast gate  - visible only while the target's cast can be interrupted (that flag may
--                be secret, so the game applies it)
--   ready gate - visible only while the interrupt is off cooldown (the cooldown is secret)

local _, ns = ...

local GCD_MAX = 1.5
local RED = { 1, 0.12, 0.08 }

local KNOWN = {
    ["Pummel"] = true, ["Shield Bash"] = true, ["Kick"] = true, ["Counterspell"] = true,
    ["Earth Shock"] = true, ["Wind Shear"] = true, ["Mind Freeze"] = true, ["Spell Lock"] = true,
    ["Silence"] = true, ["Rebuke"] = true, ["Skull Bash"] = true, ["Counter Shot"] = true,
    ["Muzzle"] = true, ["Spear Hand Strike"] = true, ["Disrupt"] = true, ["Quell"] = true,
}

local isInterruptByName = {} -- [spell name] = true/false, worked out once

local function IsInterrupt(slot)
    if not slot then return false end
    local kind, ref = ns.Resolve(slot)
    if kind ~= "spell" then return false end
    local name, _, spellID = ns.C.GetSpellInfo(ref)
    if not name then return false end
    local known = isInterruptByName[name]
    if known == nil then
        known = KNOWN[name] or false
        if not known then
            local ok, text = pcall(function()
                return C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID or ref)
            end)
            if ok and type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
                known = text:lower():find("interrupt", 1, true) ~= nil
            end
        end
        isInterruptByName[name] = known
    end
    return known
end
ns.IsInterruptSlot = IsInterrupt

-- Red glow on one button, behind the two gates. Called when a button is created.
function ns:AttachInterruptAlert(btn)
    local castGate = CreateFrame("Frame", nil, btn)
    castGate:SetAllPoints(btn)
    castGate:SetFrameLevel(btn:GetFrameLevel() + 12)
    local readyGate = CreateFrame("Frame", nil, castGate)
    readyGate:SetAllPoints(btn)

    local glow = CreateFrame("Frame", nil, readyGate)
    glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
    glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -4)

    local thickness = 4
    for _, edge in ipairs({
        { "TOPLEFT", "TOPRIGHT", nil, thickness },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, thickness },
        { "TOPLEFT", "BOTTOMLEFT", thickness, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", thickness, nil },
    }) do
        local tex = glow:CreateTexture(nil, "OVERLAY")
        tex:SetColorTexture(RED[1], RED[2], RED[3], 1)
        tex:SetPoint(edge[1])
        tex:SetPoint(edge[2])
        if edge[3] then tex:SetWidth(edge[3]) end
        if edge[4] then tex:SetHeight(edge[4]) end
    end
    local wash = glow:CreateTexture(nil, "ARTWORK")
    wash:SetPoint("TOPLEFT", thickness, -thickness)
    wash:SetPoint("BOTTOMRIGHT", -thickness, thickness)
    wash:SetColorTexture(RED[1], RED[2], RED[3], 0.28)
    wash:SetBlendMode("ADD")

    -- A faster pulse than the gold glow: it's urgent.
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.3)
    pulse:Play()

    castGate:Hide()
    btn.interruptAlert = { castGate = castGate, readyGate = readyGate }
end

-- "ready", "notready" or "cooldown" (= ready unless the hidden cooldown is running).
local function ReadyState(btn)
    if not btn.usableNow then -- not enough rage, wrong stance, no shield...
        return "notready"
    end
    if btn.inRange == false then
        return "notready"
    end
    if btn.fadeDuration then
        return "cooldown"
    end
    if btn.cdDuration and btn.cdDuration > GCD_MAX and (btn.cdStart + btn.cdDuration) > GetTime() then
        return "notready"
    end
    return "ready"
end

-- Called after each button update (main bar and nameplate buttons).
function ns:UpdateInterruptAlert(btn)
    local alert = btn.interruptAlert
    if not alert then return end
    local layout = ns.db.layout
    local cast = ns.cast
    if not (layout.interruptAlert and layout.locked and cast and cast.active and btn.slot
        and btn:IsVisible() and IsInterrupt(btn.slot)) then
        alert.castGate:Hide()
        return
    end
    -- Only for casts that can be interrupted (the flag may be hidden from add-ons).
    if not pcall(alert.castGate.SetAlphaFromBoolean, alert.castGate, cast.notInterruptible, 0, 1) then
        alert.castGate:SetAlpha(1) -- flag unknown: assume it can be interrupted
    end
    ns.SetOwn(alert.readyGate, ReadyState(btn), btn)
    alert.castGate:Show()
end
