-- AbilityBarAddOnWow: Buttons
-- Clickable ability buttons. Each one holds a spell, a macro or an item.
--
-- What a button casts can only be changed out of combat (WoW's rule for clickable
-- buttons). Everything you see on it (cooldown, timer, tint, fading) updates anytime.

local _, ns = ...
local C = ns.C

local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local GCD_MAX = 1.5 -- cooldowns this short are the global cooldown: no timer, no fading
local TICK = 0.1

ns.buttons = {}

local function FormatTime(seconds)
    if seconds >= 3600 then
        return ("%dh"):format(math.ceil(seconds / 3600))
    elseif seconds >= 60 then
        return ("%dm"):format(math.ceil(seconds / 60))
    elseif seconds >= 10 then
        return ("%d"):format(math.ceil(seconds))
    end
    return ("%.1f"):format(seconds)
end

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

-- Secure attributes: what clicking the button does. Out of combat only.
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

-- Visual update -------------------------------------------------------------

function ns:UpdateButton(btn)
    local slot = btn.slot
    local layout = ns.db.layout

    if not slot then
        btn.icon:SetTexture(nil)
        btn.empty:SetShown(not layout.locked)
        btn.cdText:SetText("")
        btn.count:SetText("")
        if btn.cdDuration then
            btn.cooldown:SetCooldown(0, 0)
            btn.cdStart, btn.cdDuration = nil, nil
        end
        btn:SetAlpha(1)
        return
    end
    btn.empty:Hide()

    local kind, ref, icon = Resolve(slot)
    btn.icon:SetTexture(icon)

    local start, duration, enabled, usable, noPower, inRange, count
    if kind == "spell" then
        start, duration, enabled = C.GetSpellCooldown(ref)
        usable, noPower = C.IsSpellUsable(ref)
        if UnitExists("target") then
            inRange = C.IsSpellInRange(ref, "target")
        end
        local charges, maxCharges = C.GetSpellCharges(ref)
        if maxCharges and maxCharges > 1 then
            count = charges
        else
            local casts = C.GetSpellCastCount(ref)
            if casts and casts > 0 then
                count = casts
            end
        end
    elseif kind == "item" then
        start, duration, enabled = C.GetItemCooldown(ref)
        usable, noPower = C.IsItemUsable(ref)
        local owned = C.GetItemCount(ref)
        if owned and owned ~= 1 then
            count = owned
        end
    else
        usable = true
    end

    -- Cooldown sweep: only restart it when the cooldown actually changes.
    if start and duration and duration > 0 and enabled then
        if btn.cdStart ~= start or btn.cdDuration ~= duration then
            btn.cooldown:SetCooldown(start, duration)
            btn.cdStart, btn.cdDuration = start, duration
        end
    elseif btn.cdDuration then
        btn.cooldown:SetCooldown(0, 0)
        btn.cdStart, btn.cdDuration = nil, nil
    end

    local remaining = btn.cdDuration and (btn.cdStart + btn.cdDuration - GetTime()) or 0
    local onCooldown = btn.cdDuration ~= nil and btn.cdDuration > GCD_MAX and remaining > 0
    btn.cdText:SetText(onCooldown and FormatTime(remaining) or "")

    -- Tint: red = target out of range, blue = not enough mana/rage/energy, grey = unusable.
    if inRange == false then
        btn.icon:SetVertexColor(1, 0.25, 0.25)
    elseif noPower then
        btn.icon:SetVertexColor(0.35, 0.35, 0.9)
    elseif not usable then
        btn.icon:SetVertexColor(0.4, 0.4, 0.4)
    else
        btn.icon:SetVertexColor(1, 1, 1)
    end

    -- See-through while it can't be used, to free up the view.
    btn:SetAlpha((onCooldown or not usable) and layout.fadeAlpha or 1)

    btn.count:SetText(count and tostring(count) or "")
end

function ns:UpdateButtons()
    for _, btn in ipairs(ns.buttons) do
        if btn:IsVisible() then
            ns:UpdateButton(btn)
        end
    end
end

-- Changing slots (out of combat) --------------------------------------------

function ns:SetSlot(index, slot)
    ns.slots[index] = slot
    local btn = ns.buttons[index]
    btn.slot = slot
    ns:ApplySlotAttributes(btn, slot)
    ns:ApplyLayout()
    ns:UpdateButton(btn)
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

-- Puts whatever is on the cursor into a slot. The slot's old content goes onto the
-- cursor, like Blizzard's action bars.
function ns:DropOnSlot(index)
    local kind, a, b, c = GetCursorInfo()
    if not kind then return end
    if InCombatLockdown() then
        ns.Print("Abilities can't be changed during combat.")
        return
    end

    local new
    if kind == "spell" then
        local spellID = (type(c) == "number" and c) or C.SpellIDFromBook(a, b)
        local name = spellID and C.GetSpellInfo(spellID)
        if name then
            new = { kind = "spell", id = spellID, name = name }
        end
    elseif kind == "macro" then
        local name = GetMacroInfo(a)
        if name then
            new = { kind = "macro", name = name }
        end
    elseif kind == "item" and type(a) == "number" then
        new = { kind = "item", id = a }
    end

    if not new then
        ns.Print("Only spells, macros and items can go on the bar.")
        return
    end

    local old = ns.slots[index]
    ClearCursor()
    ns:SetSlot(index, new)
    if old then
        ns:PickupSlot(old)
    end
end

-- Re-reads the active spec's abilities into the buttons. Out of combat only.
function ns:RefreshSlots()
    ns.slots = ns:GetSlots()
    for i, btn in ipairs(ns.buttons) do
        btn.slot = ns.slots[i]
        btn.cdStart, btn.cdDuration = nil, nil
        ns:ApplySlotAttributes(btn, btn.slot)
    end
    ns:ApplyLayout()
end

-- Creation ------------------------------------------------------------------

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local slot = self.slot
    if not slot then
        GameTooltip:SetText("Empty slot")
        GameTooltip:AddLine("Drag a spell, macro or item here.", 1, 1, 1, true)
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
    if slot then
        if ns.db.layout.locked then
            GameTooltip:AddLine("Shift-drag to remove.", 0.5, 0.8, 1)
        else
            GameTooltip:AddLine("Drag off to remove.", 0.5, 0.8, 1)
        end
    end
    GameTooltip:Show()
end

local function OnLeave()
    GameTooltip:Hide()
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
    btn:RegisterForClicks("AnyUp")
    btn:RegisterForDrag("LeftButton")

    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetPoint("TOPLEFT", -1, 1)
    btn.bg:SetPoint("BOTTOMRIGHT", 1, -1)
    btn.bg:SetColorTexture(0, 0, 0, 0.8)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    btn:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    btn.cooldown = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints()
    if btn.cooldown.SetHideCountdownNumbers then
        btn.cooldown:SetHideCountdownNumbers(true) -- we draw our own timer
    end

    -- Text sits on its own layer above the cooldown sweep.
    local overlay = CreateFrame("Frame", nil, btn)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(btn.cooldown:GetFrameLevel() + 2)

    btn.cdText = overlay:CreateFontString(nil, "OVERLAY")
    btn.cdText:SetPoint("CENTER")
    btn.cdText:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")

    btn.count = overlay:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    btn.count:SetPoint("BOTTOMRIGHT", -2, 2)

    btn.empty = overlay:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    btn.empty:SetPoint("CENTER")
    btn.empty:SetText("+")

    btn:SetScript("OnEnter", OnEnter)
    btn:SetScript("OnLeave", OnLeave)
    btn:SetScript("OnDragStart", OnDragStart)
    btn:SetScript("OnReceiveDrag", OnReceiveDrag)
    btn:SetScript("PreClick", PreClick)
    btn:SetScript("PostClick", PostClick)

    return btn
end

function ns:CreateButtons()
    for i = 1, ns.MAX_BUTTONS do
        ns.buttons[i] = CreateButton(i)
    end

    -- One ticker for all buttons. It lives on the anchor, so it stops when the bar is hidden.
    local ticker = CreateFrame("Frame", nil, ns.root)
    local elapsed = 0
    ticker:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= TICK then
            elapsed = 0
            if ns.slots then
                ns:UpdateButtons()
            end
        end
    end)
end
