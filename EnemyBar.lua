-- AbilityBarAddOnWow: EnemyBar
-- The add-on's own compact enemy health bar and cast bar. It never touches nameplates.
--
-- Frame layout:
--   AbilityBarAnchor (secure, the thing you drag; buttons are anchored to it)
--     health  (plain status bar: name, health %)
--     cast    (plain status bar: spell icon, name, time left)
-- Only the anchor is secure. Health and cast bars are display-only, so they can update,
-- show and hide freely during combat.

local _, ns = ...
local C = ns.C

local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"
-- The enemy shown: your target, or (with the setting on) the game's "soft" enemy - the one
-- it pre-selects as you approach and face it - while you have no target.
local UNIT = "target"

function ns:RefreshEnemyUnit()
    if not UnitExists("target") and ns.db.layout.softTarget and UnitExists("softenemy") then
        UNIT = "softenemy"
    else
        UNIT = "target"
    end
    ns.enemyUnit = UNIT
    return UNIT
end

local root, health, cast

local function AddBackground(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.75)
    return bg
end

local function UnitColor(unit)
    if UnitIsPlayer(unit) then
        local _, class = UnitClass(unit)
        -- The game can hide an enemy player's class (e.g. a pre-selected one). A hidden
        -- value can't be used to look up a color, so fall through to hostile/neutral.
        local hidden = issecretvalue and issecretvalue(class)
        local color = not hidden and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then
            return color.r, color.g, color.b
        end
    end
    if UnitIsTapDenied and UnitIsTapDenied(unit) then
        return 0.5, 0.5, 0.5
    end
    local reaction = UnitReaction(unit, "player")
    if reaction then
        if reaction <= 3 then
            return 0.85, 0.15, 0.15 -- hostile
        elseif reaction == 4 then
            return 0.9, 0.8, 0.2 -- neutral
        end
        return 0.2, 0.8, 0.2 -- friendly
    end
    return 0.85, 0.15, 0.15
end

-- Health ----------------------------------------------------------------------
-- On the modern engine enemy health is a "secret value": add-ons may not do math with it,
-- but can hand it to a status bar or text, which display it. So no arithmetic here.

local percentCurve

-- Enemy health as 0-100 (possibly secret: only pass it to display functions).
local function HealthPercent(unit)
    if UnitHealthPercent then
        if not percentCurve then
            percentCurve = CurveConstants and CurveConstants.ScaleTo100
            if not percentCurve and C_CurveUtil and C_CurveUtil.CreateCurve then
                percentCurve = C_CurveUtil.CreateCurve()
                percentCurve:AddPoint(0, 0)
                percentCurve:AddPoint(1, 100)
            end
        end
        if percentCurve then
            return UnitHealthPercent(unit, true, percentCurve)
        end
    end
    -- Older clients: plain numbers.
    local current, maximum = UnitHealth(unit), UnitHealthMax(unit)
    return (maximum and maximum > 0) and (current / maximum * 100) or 0
end

function ns:UpdateHealth()
    if not health then return end

    if not UnitExists(UNIT) then
        -- Only visible like this while unlocked: a placeholder to drag around.
        health:SetMinMaxValues(0, 1)
        health:SetValue(1)
        health:SetStatusBarColor(0.35, 0.35, 0.35)
        health.name:SetText("AbilityBar - drag to move")
        health.value:SetText("")
        return
    end

    health:SetMinMaxValues(0, UnitHealthMax(UNIT))
    health:SetValue(UnitHealth(UNIT))
    health:SetStatusBarColor(UnitColor(UNIT))
    health.name:SetText(UnitName(UNIT))
    if UnitIsDead(UNIT) then
        health.value:SetText("Dead")
    else
        health.value:SetFormattedText("%.0f%%", HealthPercent(UNIT))
    end
end

-- Cast bar --------------------------------------------------------------------

local function ShowCastPlaceholder()
    cast.active = false
    cast:SetMinMaxValues(0, 1)
    cast:SetValue(0.6)
    cast:SetStatusBarColor(0.35, 0.35, 0.35)
    cast.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    cast.text:SetText("Enemy cast bar")
    cast.time:SetText("")
    cast:Show()
end

function ns:StopCast()
    if not cast then return end
    cast.active = false
    if not ns.db.layout.locked then
        ShowCastPlaceholder()
    else
        cast:Hide()
    end
end

local INTERRUPTIBLE = { 1, 0.7, 0 } -- orange
local NOT_INTERRUPTIBLE = { 0.6, 0.6, 0.6 } -- grey
local interruptibleColor, notInterruptibleColor

-- Colors the cast bar by whether it can be interrupted. On the modern engine that flag
-- may be secret, so the game picks the color for us.
local function ColorCast(notInterruptible)
    local texture = cast:GetStatusBarTexture()
    if texture and texture.SetVertexColorFromBoolean and CreateColor then
        interruptibleColor = interruptibleColor or CreateColor(INTERRUPTIBLE[1], INTERRUPTIBLE[2], INTERRUPTIBLE[3], 1)
        notInterruptibleColor = notInterruptibleColor or CreateColor(NOT_INTERRUPTIBLE[1], NOT_INTERRUPTIBLE[2], NOT_INTERRUPTIBLE[3], 1)
        cast:SetStatusBarColor(1, 1, 1)
        if not pcall(texture.SetVertexColorFromBoolean, texture, notInterruptible, notInterruptibleColor, interruptibleColor) then
            -- Flag missing (nil): treat as interruptible. Never compare it ourselves here,
            -- because it may be secret.
            texture:SetVertexColor(INTERRUPTIBLE[1], INTERRUPTIBLE[2], INTERRUPTIBLE[3])
        end
        return
    end
    local color = (notInterruptible == true) and NOT_INTERRUPTIBLE or INTERRUPTIBLE
    cast:SetStatusBarColor(color[1], color[2], color[3])
end

-- Modern engine: the game animates the bar from a duration object; we never see the times.
local function StartCastModern(channel)
    local name, displayName, icon, notInterruptible, duration, _
    if channel then
        name, displayName, icon, _, _, _, notInterruptible = UnitChannelInfo(UNIT)
        duration = name and UnitChannelDuration(UNIT)
    else
        name, displayName, icon, _, _, _, _, notInterruptible = UnitCastingInfo(UNIT)
        duration = name and UnitCastingDuration(UNIT)
    end
    if not name or not duration then
        return false
    end

    local direction = Enum and Enum.StatusBarTimerDirection
    local smoothing = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
    if direction and smoothing then
        cast:SetTimerDuration(duration, smoothing, channel and direction.RemainingTime or direction.ElapsedTime)
    else
        cast:SetTimerDuration(duration)
    end
    cast.icon:SetTexture(icon)
    cast.text:SetText(displayName)
    cast.time:SetText("")
    ColorCast(notInterruptible)
    cast.notInterruptible = notInterruptible -- may be secret: only handed back to the game
    cast.modern = true
    cast.active = true
    cast:Show()
    return true
end

function ns:StartCast(channel)
    if not cast then return end

    if cast.SetTimerDuration and UnitCastingDuration then
        if not StartCastModern(channel) then
            ns:StopCast()
        end
        return
    end

    -- Older clients: plain numbers, animated by CastOnUpdate.
    local name, text, icon, startMS, endMS, notInterruptible
    if channel then
        name, text, icon, startMS, endMS, notInterruptible = C.UnitChannelInfo(UNIT)
    else
        name, text, icon, startMS, endMS, notInterruptible = C.UnitCastingInfo(UNIT)
    end
    if not name or not startMS or not endMS then
        return ns:StopCast()
    end

    cast.channel = channel
    cast.modern = false
    cast.startTime = startMS / 1000
    cast.endTime = endMS / 1000
    cast:SetMinMaxValues(0, math.max(cast.endTime - cast.startTime, 0.01))
    cast.icon:SetTexture(icon)
    cast.text:SetText(name or text)
    ColorCast(notInterruptible)
    cast.notInterruptible = notInterruptible -- may be secret: only handed back to the game
    cast.active = true
    cast:Show()
end

-- Picks up whatever the current target is doing (used on target change).
function ns:UpdateCast()
    if not cast then return end
    if UnitExists(UNIT) then
        if C.UnitCastingInfo(UNIT) then
            return ns:StartCast(false)
        elseif C.UnitChannelInfo(UNIT) then
            return ns:StartCast(true)
        end
    end
    ns:StopCast()
end

local CAST_CHECK = 0.2
local castCheck = 0

local function CastOnUpdate(self, elapsed)
    if not self.active then return end

    if self.modern then
        -- The game animates the bar. Just make sure it goes away if the cast ended
        -- without an event reaching us (for example the target left view).
        castCheck = castCheck + elapsed
        if castCheck >= CAST_CHECK then
            castCheck = 0
            if not UnitCastingInfo(UNIT) and not UnitChannelInfo(UNIT) then
                ns:StopCast()
            end
        end
        return
    end

    local now = GetTime()
    if now >= self.endTime then
        return ns:StopCast()
    end
    if self.channel then
        self:SetValue(self.endTime - now)
    else
        self:SetValue(now - self.startTime)
    end
    self.time:SetFormattedText("%.1f", self.endTime - now)
end

-- Events ----------------------------------------------------------------------

local castStart = {
    UNIT_SPELLCAST_START = false,
    UNIT_SPELLCAST_DELAYED = false,
    UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_CHANNEL_UPDATE = true,
}
local castStop = {
    UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_CHANNEL_STOP = true,
}

local function OnEvent(_, event, unit)
    if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_SOFT_ENEMY_CHANGED" then
        ns:RefreshEnemyUnit()
        ns:UpdateHealth()
        ns:UpdateCast()
        return
    end
    if unit ~= UNIT then return end

    if castStart[event] ~= nil then
        ns:StartCast(castStart[event])
    elseif castStop[event] then
        -- A channel's STOP can arrive after a new cast started; only stop if nothing is running.
        if not C.UnitCastingInfo(UNIT) and not C.UnitChannelInfo(UNIT) then
            ns:StopCast()
        end
    elseif event == "UNIT_SPELLCAST_INTERRUPTIBLE" or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        ns:UpdateCast()
    else
        ns:UpdateHealth() -- health, max health, faction
    end
end

-- Creation --------------------------------------------------------------------

function ns:CreateEnemyBar()
    root = CreateFrame("Frame", "AbilityBarAnchor", UIParent, "SecureHandlerStateTemplate")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:SetScript("OnDragStart", function(self)
        if not InCombatLockdown() and not ns.db.layout.locked then
            self:StartMoving()
        end
    end)
    root:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns:SavePosition()
    end)
    ns.root = root

    -- Visibility (state set by the game from conditions, see Layout.lua): "show" and
    -- "linger" (target just died) show the bar, "hide" hides it. Runs securely, so it works
    -- in combat.
    root:SetAttribute("_onstate-abvis", [=[
        if newstate == "hide" then
            self:Hide()
        else
            self:Show()
        end
    ]=])

    -- Linger: a few seconds after your target dies, hide the bar. Hiding is only allowed out
    -- of combat, so if you're still fighting it waits for combat to end (or you target
    -- something else first, which shows it normally).
    root:HookScript("OnAttributeChanged", function(self, name, value)
        if name ~= "state-abvis" or value ~= "linger" then return end
        local token = {}
        self.lingerToken = token
        C_Timer.After(ns.db.layout.lingerTime or 8, function()
            if self.lingerToken ~= token then return end -- a newer kill restarted the timer
            ns:RunOutOfCombat("linger", function()
                if self:GetAttribute("state-abvis") == "linger" then
                    self:Hide()
                end
            end)
        end)
    end)

    -- While unlocked, hovering the grey bar explains setup mode (instead of a label in the way).
    root:SetScript("OnEnter", function(self)
        if ns.db.layout.locked then return end
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
        end
        GameTooltip:SetText("AbilityBar is unlocked")
        GameTooltip:AddLine("Drag this bar to move it. Drag spells, macros or items onto the + slots.", 1, 1, 1, true)
        GameTooltip:AddLine("Lock it: right-click the minimap button, or /abb lock.", 0.5, 0.8, 1, true)
        GameTooltip:Show()
    end)
    root:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then
            GameTooltip:Hide()
        end
    end)

    health = CreateFrame("StatusBar", nil, root)
    health:SetStatusBarTexture(BAR_TEXTURE)
    health:SetMinMaxValues(0, 1)
    AddBackground(health)
    health.name = health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    health.name:SetPoint("LEFT", 4, 0)
    health.name:SetPoint("RIGHT", -40, 0)
    health.name:SetJustifyH("LEFT")
    health.name:SetWordWrap(false)
    health.value = health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    health.value:SetPoint("RIGHT", -4, 0)
    ns.health = health

    cast = CreateFrame("StatusBar", nil, root)
    cast:SetStatusBarTexture(BAR_TEXTURE)
    AddBackground(cast)
    cast.icon = cast:CreateTexture(nil, "ARTWORK")
    cast.icon:SetPoint("TOPRIGHT", cast, "TOPLEFT", -2, 0)
    cast.icon:SetPoint("BOTTOMRIGHT", cast, "BOTTOMLEFT", -2, 0)
    cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cast.text = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.text:SetPoint("LEFT", 4, 0)
    cast.text:SetPoint("RIGHT", -30, 0)
    cast.text:SetJustifyH("LEFT")
    cast.text:SetWordWrap(false)
    cast.time = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    cast.time:SetPoint("RIGHT", -4, 0)
    cast:SetScript("OnUpdate", CastOnUpdate)
    cast:Hide()
    ns.cast = cast

    health:SetScript("OnEvent", OnEvent)
    health:RegisterEvent("PLAYER_TARGET_CHANGED")
    C.TryRegisterEvent(health, "PLAYER_SOFT_ENEMY_CHANGED")
    for _, event in ipairs({
        "UNIT_HEALTH", "UNIT_HEALTH_FREQUENT", "UNIT_MAXHEALTH", "UNIT_FACTION",
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    }) do
        -- Both your target and the soft enemy (if the game sends unit events for it).
        if not pcall(health.RegisterUnitEvent, health, event, "target", "softenemy") then
            C.TryRegisterEvent(health, event, "target")
        end
    end
end

function ns:SavePosition()
    local point, _, relPoint, x, y = root:GetPoint(1)
    local layout = ns.db.layout
    layout.point, layout.relPoint, layout.x, layout.y = point, relPoint, x, y
    if root.SetUserPlaced then
        root:SetUserPlaced(false) -- we save the position ourselves
    end
end
