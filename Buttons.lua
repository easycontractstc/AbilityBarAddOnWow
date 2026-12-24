-- AbilityBarAddOnWow: Buttons
-- Clickable ability buttons. Each one holds a spell, a macro or an item.
-- This file has the main bar plus the shared pieces (look, drag and drop, cooldowns)
-- that the nameplate buttons (PlateButtons.lua) reuse.
--
-- What a button casts can only be changed out of combat (WoW's rule for clickable
-- buttons). Everything you see on it (cooldown, tint, fading, counts) updates anytime.
--
-- On the modern engine cooldown numbers are hidden from add-ons during combat. The game
-- hands us "duration objects" instead, which the cooldown sweep and its countdown
-- numbers can display, and which can drive fading without us seeing the numbers.

local _, ns = ...
local C = ns.C

local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local MIN_COUNTDOWN_MS = 1600 -- no countdown numbers for the global cooldown
local GCD_MAX = 1.5
local TICK = 0.1

ns.buttons = {}

-- What a slot points at right now: kind ("spell"/"item"/nil), reference, icon.
-- Macros resolve to the spell or item they would use (their #showtooltip).
local function Resolve(slot)
    if slot.kind == "spell" then
        local name, icon = C.GetSpellInfo(slot.id)
        return "spell", slot.name or name or slot.id, icon or QUESTION_MARK
    elseif slot.kind == "item" then
        return "item", slot.id, C.GetItemIcon(slot.id) or QUESTION_MARK
    elseif slot.kind == "macro" then
        local name, icon = GetMacroInfo(slot.name)
        if not name then
            return nil, nil, QUESTION_MARK -- macro was deleted or renamed
        end
        local spellID = C.GetMacroSpell(slot.name)
        if spellID then
            return "spell", spellID, icon
        end
        local itemID = C.GetMacroItemID(slot.name)
        if itemID then
            return "item", itemID, icon
        end
        return nil, nil, icon
    end
end
ns.Resolve = Resolve

-- Secure attributes: what clicking a main-bar button does. Out of combat only.
function ns:ApplySlotAttributes(btn, slot)
    btn:SetAttribute("type", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("macro", nil)
    btn:SetAttribute("item", nil)
    if not slot then return end

    if slot.kind == "spell" then
        btn:SetAttribute("type", "spell")
        btn:SetAttribute("spell", slot.name or slot.id)
    elseif slot.kind == "macro" then
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("macro", slot.name)
    elseif slot.kind == "item" then
        btn:SetAttribute("type", "item")
        btn:SetAttribute("item", "item:" .. slot.id)
    end
end

-- Mouse clicks: modern secure buttons act on mouse-down when "cast on key down" is on
-- (the default) and on mouse-up otherwise. Registering the wrong one means clicks
-- silently do nothing, so follow the setting. Out of combat only.
function ns:ClickMode()
    local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")
    return keyDown and "AnyDown" or "AnyUp"
end

-- While you're arranging the bar (unlocked, or holding Shift to drag on a locked bar) the
-- main buttons ignore mouse-down, so pressing to drag never casts. With "cast on key down"
-- on, a click then does nothing; with it off, clicks still cast on release as usual.
-- Entering combat always restores normal clicks (`entering`: called as combat starts,
-- the last moment buttons can still be changed).
function ns:UpdateClickRegistration(entering)
    ns:RunOutOfCombat("clicks", function()
        local mode = ns:ClickMode()
        local arranging = not ns.db.layout.locked or IsShiftKeyDown()
        local mainMode = (arranging and not entering) and "AnyUp" or mode
        for _, btn in ipairs(ns.buttons) do
            btn:RegisterForClicks(mainMode)
        end
        if ns.UpdatePlateClickRegistration then
            ns:UpdatePlateClickRegistration(mode)
        end
    end)
end

-- Look --------------------------------------------------------------------------

-- Icon, border, cooldown sweep with countdown numbers, count text and "+" for empty slots.
function ns:DecorateButton(btn)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetPoint("TOPLEFT", -1, 1)
    btn.bg:SetPoint("BOTTOMRIGHT", 1, -1)
    btn.bg:SetColorTexture(0, 0, 0, 0.8)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    btn:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    -- The cooldown sweep shows its own countdown numbers (they work with hidden values).
    btn.cooldown = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints()
    if btn.cooldown.SetHideCountdownNumbers then
        btn.cooldown:SetHideCountdownNumbers(false)
    end
    if btn.cooldown.SetMinimumCountdownDuration then
        btn.cooldown:SetMinimumCountdownDuration(MIN_COUNTDOWN_MS)
    end

    -- Count and "+" sit on their own layer above the cooldown sweep.
    local overlay = CreateFrame("Frame", nil, btn)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(btn.cooldown:GetFrameLevel() + 2)

    btn.count = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    btn.count:SetPoint("BOTTOMRIGHT", -2, 2)

    -- Proc countdown (Overpower, Revenge, Victory Rush...): seconds left to use it.
    btn.procText = overlay:CreateFontString(nil, "OVERLAY")
    btn.procText:SetPoint("TOP", 0, -1)
    btn.procText:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")

    btn.empty = overlay:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    btn.empty:SetPoint("CENTER")
    btn.empty:SetText("+")
end

-- Sets the size of the cooldown countdown numbers to fit the button.
function ns:StyleCountdown(btn, size)
    local text = btn.cooldown.GetCountdownFontString and btn.cooldown:GetCountdownFontString()
    if text then
        text:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.4)), "OUTLINE")
    end
    if btn.procText then
        btn.procText:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.34)), "OUTLINE")
    end
end

-- Shows the seconds left in a proc window inside the button, colored by urgency.
local function ShowProcTimer(btn, left)
    if not left or not ns.db.layout.procTimer then
        btn.procText:SetText("")
        return
    end
    if left < 10 then
        btn.procText:SetFormattedText("%.1f", left)
    else
        btn.procText:SetText(tostring(math.floor(left)))
    end
    if left > 3 then
        btn.procText:SetTextColor(0.2, 1, 0.2) -- bright green
    elseif left > 1.5 then
        btn.procText:SetTextColor(1, 0.5, 0.05) -- orange
    else
        btn.procText:SetTextColor(1, 0.15, 0.1) -- red: use it now
    end
end

-- Cooldowns (on cooldown events and slot changes) -----------------------------

-- Cooldown info for a slot: duration objects on the modern engine, else plain numbers.
-- Returns full (sweep, includes the global cooldown), real (without it: drives fading),
-- start, duration (plain numbers, older clients and items).
function ns:SlotCooldown(slot)
    if not slot then return end
    local kind, ref = Resolve(slot)
    if kind == "spell" and C.HasDurationAPI then
        return C.GetSpellCooldownDuration(ref, false), C.GetSpellCooldownDuration(ref, true)
    end
    local start, duration, enabled
    if kind == "spell" then
        start, duration, enabled = C.GetSpellCooldown(ref)
    elseif kind == "item" then
        start, duration, enabled = C.GetItemCooldown(ref)
    end
    if start and duration and duration > 0 and enabled then
        return nil, nil, start, duration
    end
end

-- Shows cooldown info (from SlotCooldown) on a button.
function ns:ShowCooldown(btn, full, real, start, duration)
    if full then
        btn.cooldown:SetCooldownFromDurationObject(full)
    elseif start then
        btn.cooldown:SetCooldown(start, duration)
    else
        btn.cooldown:Clear()
    end
    btn.fadeDuration = real
    btn.cdStart, btn.cdDuration = start, duration
end

function ns:UpdateCooldown(btn)
    ns:ShowCooldown(btn, ns:SlotCooldown(btn.slot))
end

function ns:UpdateCooldowns()
    for _, btn in ipairs(ns.buttons) do
        ns:UpdateCooldown(btn)
    end
end

-- Queued abilities ------------------------------------------------------------

-- "On next swing" abilities: clicking one queues it until your weapon swings. Only these
-- hold the glow; other spells also count as "current" for a moment while they're cast.
local NEXT_SWING = {
    ["Heroic Strike"] = true, ["Cleave"] = true, ["Maul"] = true, ["Raptor Strike"] = true,
}

-- Is this ability queued right now? Asked by name (any rank) and by what the slot points at.
local function IsQueued(name, ref)
    return (name and NEXT_SWING[name] and (C.IsCurrentSpell(name) or C.IsCurrentSpell(ref))) and true or false
end

-- Everything else (every 0.1 s while visible) --------------------------------

function ns:UpdateButton(btn)
    local slot = btn.slot
    local layout = ns.db.layout

    btn.queued, btn.nextSwing = false, false
    if not slot then
        ns:ShowQueuedGlow(btn, false)
        btn.icon:SetTexture(nil)
        btn.empty:SetShown(not layout.locked and not btn.isPlate)
        btn.count:SetText("")
        btn.procText:SetText("")
        btn:SetAlpha(1)
        return
    end
    btn.empty:Hide()

    local kind, ref, icon = Resolve(slot)
    btn.icon:SetTexture(icon)

    -- Main bar: range to your target. Nameplate buttons: range to that nameplate's mob.
    local unit = btn.unit or ns.enemyUnit or "target"
    local usable, noPower, inRange = true, false, nil
    btn.healthGate = nil
    btn.procText:SetText("") -- spells set it again below
    if kind == "spell" then
        usable, noPower = C.IsSpellUsable(ref)
        local procName = C.GetSpellInfo(ref)
        btn.nextSwing = procName and NEXT_SWING[procName] or false
        btn.queued = layout.queuedGlow and IsQueued(procName, ref)
        ns:NoteProcUsable(procName, usable or noPower)
        local procLeft = ns:ProcRemaining(procName)
        ShowProcTimer(btn, (procLeft and (usable or noPower or slot.anyStance)) and procLeft or nil)
        -- "Any stance" (AnyStance.lua): the game calls it unusable, most likely the stance;
        -- use the ability's real conditions instead, since your macro switches stance.
        if slot.anyStance and not usable and not noPower then
            local name, _, spellID = C.GetSpellInfo(ref)
            local ok, threshold = ns:AnyStanceUsable(name, spellID)
            usable = ok
            btn.healthGate = ok and threshold or nil -- Execute: only below 20% health
            if usable and not ns:CanAffordSpell(ref) then
                usable, noPower = false, true
            end
        end
        if UnitExists(unit) then
            inRange = C.IsSpellInRange(ref, unit)
        end
        if C.HasDurationAPI then
            btn.count:SetText(C.GetSpellDisplayCount(ref)) -- may be secret; the text shows it
        else
            local charges, maxCharges = C.GetSpellCharges(ref)
            local casts = C.GetSpellCastCount(ref)
            if maxCharges and maxCharges > 1 then
                btn.count:SetText(charges)
            elseif casts and casts > 0 then
                btn.count:SetText(casts)
            else
                btn.count:SetText("")
            end
        end
    elseif kind == "item" then
        usable, noPower = C.IsItemUsable(ref)
        local owned = C.GetItemCount(ref)
        btn.count:SetText((owned and owned ~= 1) and owned or "")
    else
        btn.count:SetText("")
    end

    ns:ShowQueuedGlow(btn, btn.queued)

    -- Remembered for the priority glow (Priority.lua). "Usable but short on power" is kept
    -- apart, so the glow can wait for rage instead of skipping to a cheaper ability.
    btn.resolvedKind = kind
    btn.usableNow = usable and not noPower
    btn.onlyShortOnPower = (not usable) and noPower and true or false
    btn.inRange = inRange

    -- Tint: red = out of range, blue = not enough mana/rage/energy, grey = unusable.
    if inRange == false then
        btn.icon:SetVertexColor(1, 0.25, 0.25)
    elseif noPower then
        btn.icon:SetVertexColor(0.35, 0.35, 0.9)
    elseif not usable then
        btn.icon:SetVertexColor(0.4, 0.4, 0.4)
    else
        btn.icon:SetVertexColor(1, 1, 1)
    end

    -- See-through while it can't be used, to free up the view. On cooldown it can instead
    -- disappear completely ("Hide abilities while on cooldown"); the slot stays in place,
    -- because buttons can't move during combat.
    local fade = layout.fadeAlpha
    -- With "Wait for rage" on, an ability that's only short on rage counts as next for the
    -- glow, so it stays fully visible (its blue tint already says "waiting for rage");
    -- otherwise a low opacity setting would leave the glow around an almost empty square.
    local waitingForPower = noPower and layout.highlightWaitPower
    local readyAlpha = (usable or waitingForPower) and 1 or fade
    local cooldownAlpha = layout.hideOnCooldown and 0 or fade
    -- Pop-in: invisible until the game says it's usable (Overpower after a dodge, Revenge
    -- after a block, Execute below 20%...), and while on cooldown. Short on rage still
    -- shows it, since it's lit up and just waiting for rage.
    local gradual = layout.cooldownFadeIn and not layout.hideOnCooldown
    if slot.popIn and layout.locked then
        readyAlpha = (usable or waitingForPower) and 1 or (noPower and fade or 0)
        cooldownAlpha = 0
        gradual = false
    end
    -- Execute through "Any stance": only fully shown while the target is below the health
    -- threshold (the value may be secret; the game applies it).
    if btn.healthGate and usable then
        readyAlpha = ns:HealthGateValue(btn.healthGate, 1, (slot.popIn and layout.locked) and 0 or fade)
    end
    if btn.queued then
        btn:SetAlpha(1) -- stays bright until the swing, even if your rage drops meanwhile
    elseif btn.fadeDuration then
        -- IsActive may be secret in combat; the game applies the right alpha for us. With
        -- the gradual fade-in, the on-cooldown opacity is the remaining share of the
        -- cooldown run through a curve (100% left = faded, 0% left = fully visible); the
        -- game only uses it while the cooldown runs, so ready icons are never affected.
        local onCooldown = btn.fadeDuration:IsActive()
        local curve = gradual and ns:CooldownFadeCurve(fade)
        if curve then
            cooldownAlpha = btn.fadeDuration:EvaluateRemainingPercent(curve)
        end
        btn:SetAlphaFromBoolean(onCooldown, cooldownAlpha, readyAlpha)
    elseif btn.cdDuration and btn.cdDuration > GCD_MAX and (btn.cdStart + btn.cdDuration) > GetTime() then
        if gradual then
            -- Plain numbers (items, older clients): same fade-in, worked out here.
            local elapsed = (GetTime() - btn.cdStart) / btn.cdDuration
            cooldownAlpha = fade + (1 - fade) * math.min(1, math.max(0, elapsed))
        end
        btn:SetAlpha(cooldownAlpha)
    else
        btn:SetAlpha(readyAlpha)
    end
end

-- Curve for the gradual fade-in: remaining share of the cooldown (0..1) -> opacity
-- (1 when done, the faded opacity at the start). Rebuilt when the opacity setting changes.
local fadeCurve, fadeCurveFor
function ns:CooldownFadeCurve(fade)
    if fadeCurve and fadeCurveFor == fade then
        return fadeCurve
    end
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then
        return nil
    end
    fadeCurve = C_CurveUtil.CreateCurve()
    fadeCurve:AddPoint(0, 1)
    fadeCurve:AddPoint(1, fade)
    fadeCurveFor = fade
    return fadeCurve
end

function ns:UpdateButtons()
    for _, btn in ipairs(ns.buttons) do
        if btn:IsVisible() then
            ns:UpdateButton(btn)
            ns:UpdateInterruptAlert(btn)
        end
    end
    if ns.UpdateHighlights then
        ns:UpdateHighlights()
    end
end

-- Drag and drop (out of combat) -------------------------------------------------

local function SameContent(a, b)
    if not a or not b or a.kind ~= b.kind then
        return false
    end
    if a.kind == "macro" then
        return a.name == b.name
    end
    return a.id == b.id
end

function ns:PickupSlot(slot)
    ClearCursor()
    if slot.kind == "spell" then
        C.PickupSpell(slot.id)
    elseif slot.kind == "macro" then
        PickupMacro(slot.name)
    elseif slot.kind == "item" then
        C.PickupItem(slot.id)
    end
end

-- How many of your macros (account + character) have this name. The bar refers to macros
-- by name, like the game's /click and macro attributes, so two macros with one name are
-- ambiguous: the game always uses the first.
function ns:MacroNameCount(name)
    if not (GetNumMacros and GetMacroInfo) then return 1 end
    local numAccount, numCharacter = GetNumMacros()
    local first = MAX_ACCOUNT_MACROS or 120
    local count = 0
    for i = 1, numAccount or 0 do
        if GetMacroInfo(i) == name then count = count + 1 end
    end
    for i = first + 1, first + (numCharacter or 0) do
        if GetMacroInfo(i) == name then count = count + 1 end
    end
    return count
end

local function DuplicateMacroWarning(name)
    ns.Print(("|cffff6060You have %d macros named \"%s\".|r The bar finds macros by name, so it always uses the first one. Rename the other one in the macro window (e.g. after the spell it casts), then drag it again."):format(ns:MacroNameCount(name), name))
end

-- At login / when macros change: warn once per name about bar macros with a shared name.
local warnedDuplicates = {}
function ns:CheckDuplicateMacros()
    local rec = ns.SpecRecord()
    local lists = { rec.plateSlots }
    for _, template in ipairs(rec.templates) do lists[#lists + 1] = template.slots end
    for _, slots in ipairs(lists) do
        for i = 1, ns.MAX_BUTTONS do
            local slot = slots[i]
            if slot and slot.kind == "macro" and not warnedDuplicates[slot.name]
                and ns:MacroNameCount(slot.name) > 1 then
                warnedDuplicates[slot.name] = true
                DuplicateMacroWarning(slot.name)
            end
        end
    end
end

-- What's on the cursor, as a slot (spell, macro or item), or nil.
local function SlotFromCursor()
    local kind, a, b, c = GetCursorInfo()
    if kind == "spell" then
        local spellID = (type(c) == "number" and c) or C.SpellIDFromBook(a, b)
        local name = spellID and C.GetSpellInfo(spellID)
        if name then
            return { kind = "spell", id = spellID, name = name }
        end
    elseif kind == "macro" then
        local name = GetMacroInfo(a)
        if name then
            return { kind = "macro", name = name }
        end
    elseif kind == "item" and type(a) == "number" then
        return { kind = "item", id = a }
    end
end

-- Puts whatever is on the cursor into slots[index], using set(index, slot) to store it.
-- Each ability can be in a list once: dropping one that's already there moves it (the two
-- slots swap). Otherwise the slot's old content goes onto the cursor, like Blizzard's bars.
function ns:DropInto(slots, index, set)
    if not GetCursorInfo() then return end
    if InCombatLockdown() then
        ns.Print("Abilities can't be changed during combat.")
        return
    end

    local new = SlotFromCursor()
    if not new then
        ns.Print("Only spells, macros and items can go on the bar.")
        return
    end

    -- Two macros with this name: the bar couldn't tell them apart. Leave it on the cursor.
    if new.kind == "macro" and ns:MacroNameCount(new.name) > 1 then
        DuplicateMacroWarning(new.name)
        return
    end

    local old = slots[index]
    ClearCursor()
    if SameContent(old, new) then
        return -- dropped back where it already is
    end

    for j = 1, ns.MAX_BUTTONS do
        if j ~= index and SameContent(slots[j], new) then
            set(j, old)
            set(index, new)
            return
        end
    end

    set(index, new)
    if old then
        ns:PickupSlot(old)
    end
end

-- Main bar slots ---------------------------------------------------------------

function ns:SetSlot(index, slot)
    ns.slots[index] = slot
    ns:PriorityChanged()
    local btn = ns.buttons[index]
    btn.slot = slot
    ns:ApplySlotAttributes(btn, slot)
    ns:ApplyLayout()
    ns:UpdateCooldown(btn)
    ns:UpdateButton(btn)
end

local function SetMainSlot(index, slot)
    ns:SetSlot(index, slot)
end

function ns:DropOnSlot(index)
    ns:DropInto(ns.slots, index, SetMainSlot)
end

-- Re-reads the active spec's abilities (main bar and nameplate set). Out of combat only.
function ns:RefreshSlots()
    ns.slots = ns:GetSlots()
    ns.plateSlots = ns:GetPlateSlots()
    ns:LoadTemplateShape() -- this template's number of buttons, per row, rows/columns
    ns:PriorityChanged()
    for i, btn in ipairs(ns.buttons) do
        btn.slot = ns.slots[i]
        ns:ApplySlotAttributes(btn, btn.slot)
    end
    ns:ApplyLayout()
    ns:UpdateCooldowns()
end

-- Tooltips ---------------------------------------------------------------------

-- Ability tooltip in the game's default tooltip spot (bottom-right), not over the fight.
function ns:ShowSlotTooltip(owner, slot, emptyText)
    if GameTooltip_SetDefaultAnchor then
        GameTooltip_SetDefaultAnchor(GameTooltip, owner)
    else
        GameTooltip:SetOwner(owner, "ANCHOR_NONE")
        GameTooltip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 120)
    end
    if not slot then
        GameTooltip:SetText("Empty slot")
        GameTooltip:AddLine(emptyText or "Drag a spell, macro or item here.", 1, 1, 1, true)
    elseif slot.kind == "spell" then
        GameTooltip:SetSpellByID(slot.id)
    elseif slot.kind == "item" then
        GameTooltip:SetHyperlink("item:" .. slot.id)
    else
        local kind, ref = Resolve(slot)
        if kind == "spell" then
            GameTooltip:SetSpellByID(ref)
        elseif kind == "item" then
            GameTooltip:SetHyperlink("item:" .. ref)
        else
            GameTooltip:SetText(slot.name)
        end
        GameTooltip:AddLine("Macro: " .. slot.name, 0.6, 0.6, 0.6)
    end
end

-- Main bar buttons --------------------------------------------------------------

local function OnEnter(self)
    -- While locked, tooltips only show if turned on: they cover the fight.
    if ns.db.layout.locked and not ns.db.layout.tooltips then
        return
    end
    ns:ShowSlotTooltip(self, self.slot)
    if self.slot then
        if ns.db.layout.locked then
            GameTooltip:AddLine("Shift-drag to remove.", 0.5, 0.8, 1)
        else
            GameTooltip:AddLine("Drag off to remove.", 0.5, 0.8, 1)
        end
    end
    GameTooltip:Show()
end

local function OnLeave(self)
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

local function OnDragStart(self)
    if InCombatLockdown() or not self.slot then return end
    if ns.db.layout.locked and not IsShiftKeyDown() then return end
    local slot = self.slot
    ns:SetSlot(self:GetID(), nil)
    ns:PickupSlot(slot)
end

local function OnReceiveDrag(self)
    ns:DropOnSlot(self:GetID())
end

-- Clicking with something on the cursor places it instead of casting.
local function PreClick(self)
    if not InCombatLockdown() and GetCursorInfo() then
        self.dropping = true
        self:SetAttribute("type", nil)
    end
end

local function PostClick(self)
    if self.dropping then
        self.dropping = nil
        ns:DropOnSlot(self:GetID())
        ns:ApplySlotAttributes(self, self.slot)
    end
end

local function CreateButton(index)
    local btn = CreateFrame("Button", "AbilityBarButton" .. index, ns.root, "SecureActionButtonTemplate")
    btn:SetID(index)
    btn:RegisterForDrag("LeftButton")
    ns:DecorateButton(btn)
    ns:AttachInterruptAlert(btn)

    btn:SetScript("OnEnter", OnEnter)
    btn:SetScript("OnLeave", OnLeave)
    btn:SetScript("OnDragStart", OnDragStart)
    btn:SetScript("OnReceiveDrag", OnReceiveDrag)
    btn:SetScript("PreClick", PreClick)
    btn:SetScript("PostClick", PostClick)
    return btn
end

function ns:CreateButtons()
    -- The buttons sit in a row inside this holder, so they move as one group.
    ns.holder = CreateFrame("Frame", "AbilityBarButtonHolder", ns.root, "SecureHandlerStateTemplate")
    ns.holder:SetSize(1, 1)

    for i = 1, ns.MAX_BUTTONS do
        ns.buttons[i] = CreateButton(i)
    end
    ns:UpdateClickRegistration()

    -- One ticker for all buttons. It lives on the anchor, so it stops when the bar is hidden.
    -- Nameplate buttons have their own ticker (PlateButtons.lua).
    local ticker = CreateFrame("Frame", nil, ns.root)
    local elapsed = 0
    ticker:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= TICK then
            elapsed = 0
            if ns.slots then
                ns:UpdateButtons()
            end
            -- The soft enemy may not send health events: refresh its health here.
            if ns.enemyUnit == "softenemy" then
                ns:UpdateHealth()
            end
        end
    end)
    ticker:SetScript("OnShow", function()
        if ns.slots then
            ns:UpdateCooldowns()
        end
    end)

    -- Cooldown changes (while hidden, OnShow catches up instead).
    ticker:SetScript("OnEvent", function(self)
        if ns.slots and self:IsVisible() then
            ns:UpdateCooldowns()
        end
    end)
    for _, event in ipairs({
        "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "ACTIONBAR_UPDATE_COOLDOWN",
        "BAG_UPDATE_COOLDOWN", "PLAYER_TARGET_CHANGED", "MODIFIER_STATE_CHANGED",
    }) do
        C.TryRegisterEvent(ticker, event)
    end
end
