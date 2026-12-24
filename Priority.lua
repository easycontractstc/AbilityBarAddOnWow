-- AbilityBarAddOnWow: Priority
-- Your main-bar abilities in priority order (top = most important), and a gold "next
-- ability" glow on the highest-priority ability that's ready right now. The priority order
-- is its own list, separate from where the buttons sit on the bar: moving buttons around
-- never changes it.
--
-- How the glow works with the modern engine's hidden combat values:
--   During combat the game hides whether an ability is on cooldown, so the add-on can't
--   simply pick "the first ready one". But the game can set a frame's opacity from a hidden
--   yes/no (SetAlphaFromBoolean), and opacity multiplies through parent frames. So each
--   button's glow sits inside a chain of frames, one per higher-priority ability:
--       gate for ability 1 -> gate for ability 2 -> ... -> own gate -> glow
--   A gate is fully visible when its ability is NOT ready; the own gate when this ability
--   IS ready. The glow therefore shows only for the first ready ability in your order,
--   without the add-on ever seeing the hidden values.
--   "Ready" = off cooldown (the global cooldown is ignored) and usable (so reactive
--   abilities like Overpower count only when the game allows them), and, if those settings
--   are on, in range of your target. Being short on rage doesn't count as "not ready" by
--   default: the glow waits on your top ability instead of skipping to a cheaper one.

local _, ns = ...

local ROW = 22 -- compact rows: up to 15 abilities fit in the window
local GCD_MAX = 1.5
local GLOW = { 1, 0.82, 0.2 }

local chains = {} -- [priority rank] = { gates = {...}, own = frame, glow = frame, button = index }

-- Bar order (out of combat) ----------------------------------------------------------

function ns:SwapSlots(a, b)
    if a < 1 or b < 1 or a > ns.MAX_BUTTONS or b > ns.MAX_BUTTONS then return end
    if InCombatLockdown() then
        ns.Print("The bar order can't change during combat.")
        return
    end
    local first, second = ns.slots[a], ns.slots[b]
    ns:SetSlot(a, second)
    ns:SetSlot(b, first)
end

-- Priority order ------------------------------------------------------------------------
-- Stored per template as a list of ability keys (each ability is on a bar once), so it
-- follows the ability wherever its button is. Abilities not in the list yet (new ones, or
-- bars from before this list existed) join at the end in bar order; an ability taken off
-- the bar and put back keeps its old rank.

local function SlotKey(slot)
    return slot.kind .. ":" .. tostring(slot.name or slot.id)
end

local function ActiveTemplate()
    local rec = ns.SpecRecord()
    return rec.templates[rec.active]
end

-- [template] = button indices, highest priority first (shown slots only)
local orderCache = setmetatable({}, { __mode = "k" })

-- Something changed (abilities, template, number of buttons, priority): rebuild.
function ns:PriorityChanged()
    wipe(orderCache)
end

-- The priority order of `template` (default: the active one, which the glow uses).
function ns:PriorityOrder(template)
    template = template or ActiveTemplate()
    if orderCache[template] then return orderCache[template] end
    local slots = template.slots
    local count = ns:TemplateShape(template).numButtons

    -- Where each ability sits on the bar (all slots, so hidden extra ones keep their rank).
    local where = {}
    for i = 1, ns.MAX_BUTTONS do
        if slots[i] then where[SlotKey(slots[i])] = i end
    end

    -- The stored list, then any newcomers in bar order. Abilities that left the bar keep
    -- their place in the list: dragging a button picks its ability up (off the bar) before
    -- it's dropped on another slot, and it must come back with the same rank. Only if the
    -- list grows very long are absent abilities dropped.
    local stored = template.priority or {}
    local keepAbsent = #stored <= 2 * ns.MAX_BUTTONS
    local priority, seen = {}, {}
    for _, key in ipairs(stored) do
        if (where[key] or keepAbsent) and not seen[key] then
            priority[#priority + 1] = key
            seen[key] = true
        end
    end
    for i = 1, ns.MAX_BUTTONS do
        local key = slots[i] and SlotKey(slots[i])
        if key and not seen[key] then
            priority[#priority + 1] = key
            seen[key] = true
        end
    end
    template.priority = priority

    local order = {}
    for _, key in ipairs(priority) do
        if where[key] and where[key] <= count then
            order[#order + 1] = where[key]
        end
    end
    orderCache[template] = order
    return order
end

-- Moves the ability at `rank` one place up (-1) or down (+1) in `template` (default: the
-- active one). Allowed in combat: the glow isn't a protected frame.
function ns:MovePriority(rank, step, template)
    template = template or ActiveTemplate()
    local order = ns:PriorityOrder(template)
    local a, b = order[rank], order[rank + step]
    if not a or not b then return end
    local keyA, keyB = SlotKey(template.slots[a]), SlotKey(template.slots[b])
    local list = template.priority
    local ia, ib
    for n, key in ipairs(list) do
        if key == keyA then ia = n elseif key == keyB then ib = n end
    end
    list[ia], list[ib] = list[ib], list[ia]
    ns:PriorityChanged()
    ns:UpdateButtons()
end

local function SlotLabel(slot)
    if not slot then
        return "|cff808080(empty)|r", nil
    end
    local _, _, icon = ns.Resolve(slot)
    if slot.kind == "macro" then
        return slot.name .. " |cff808080(macro)|r", icon
    elseif slot.kind == "item" then
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(slot.id))
            or (GetItemInfo and GetItemInfo(slot.id))
        return name or ("Item " .. slot.id), icon
    end
    return slot.name or tostring(slot.id), icon
end

-- The list in the Priority tab: one row per main-bar slot, with Up/Down buttons.
-- At most this many rows are visible; the rest scroll (mouse wheel or the bar on the right).
local VISIBLE_ROWS = 15
local SCROLLBAR = 16

function ns:CreatePriorityList(parent, x, y, fullWidth)
    local viewHeight = VISIBLE_ROWS * ROW
    local view = CreateFrame("ScrollFrame", nil, parent)
    view:SetPoint("TOPLEFT", x, y)
    view:SetSize(fullWidth, viewHeight)

    -- Which template the list edits: one picked in the settings, or else the active one.
    function view:SetTemplate(n)
        self.selected = n
        self:Refresh()
    end
    function view:Template()
        if not ns.slots then return nil end -- not logged in yet
        local templates, active = ns:Templates()
        return templates[self.selected or active] or templates[active]
    end

    local width = fullWidth - SCROLLBAR - 4
    local list = CreateFrame("Frame", nil, view)
    list:SetSize(width, ns.MAX_BUTTONS * ROW)
    view:SetScrollChild(list)
    list.rows = {}

    local bar = CreateFrame("Slider", nil, view)
    bar:SetOrientation("VERTICAL")
    bar:EnableMouse(true)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0, 0, 0, 0.5)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(0.6, 0.6, 0.6, 0.9)
    thumb:SetSize(SCROLLBAR - 4, 40)
    bar:SetThumbTexture(thumb)
    bar:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
    bar:SetWidth(SCROLLBAR)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetMinMaxValues(0, 0)
    bar:SetScript("OnValueChanged", function(_, value)
        view:SetVerticalScroll(value * ROW)
    end)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta)
        bar:SetValue(bar:GetValue() - delta * 3)
    end)

    for i = 1, ns.MAX_BUTTONS do
        local row = CreateFrame("Frame", nil, list)
        row:SetSize(width, ROW - 2)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)

        row.number = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.number:SetPoint("LEFT", 0, 0)
        row.number:SetWidth(18)
        row.number:SetJustifyH("RIGHT")
        row.number:SetText(i .. ".")

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(20, 20)
        row.icon:SetPoint("LEFT", 22, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        row.down = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.down:SetSize(52, 20)
        row.down:SetPoint("RIGHT", 0, 0)
        row.down:SetText("Down")
        row.down:SetScript("OnClick", function()
            ns:MovePriority(i, 1, view:Template())
            list:Refresh()
        end)

        row.up = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.up:SetSize(52, 20)
        row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
        row.up:SetText("Up")
        row.up:SetScript("OnClick", function()
            ns:MovePriority(i, -1, view:Template())
            list:Refresh()
        end)

        -- Per ability: usable-looking and glowing on its real triggers in any stance (for
        -- stance-dance macros: Overpower, Execute... from Defensive Stance).
        row.anyStance = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.anyStance:SetSize(108, 20)
        row.anyStance:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
        row.anyStance:SetScript("OnClick", function()
            local slot = row.slot
            if not slot then return end
            slot.anyStance = not slot.anyStance or nil
            list:Refresh()
        end)

        -- Per ability: invisible until usable (reactive abilities like Overpower, Revenge).
        row.popIn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.popIn:SetSize(92, 20)
        row.popIn:SetPoint("RIGHT", row.anyStance, "LEFT", -4, 0)
        row.popIn:SetScript("OnClick", function()
            local slot = row.slot
            if not slot then return end
            slot.popIn = not slot.popIn or nil
            list:Refresh()
        end)

        -- Per ability: only glow while your debuff from it is missing on the target (Rend...).
        row.missing = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.missing:SetSize(136, 20)
        row.missing:SetPoint("RIGHT", row.popIn, "LEFT", -4, 0)
        row.missing:SetScript("OnClick", function()
            local slot = row.slot
            if not slot then return end
            slot.whenMissing = not slot.whenMissing or nil
            list:Refresh()
        end)

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetPoint("RIGHT", row.missing, "LEFT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        list.rows[i] = row
    end

    -- The scroll range follows the number of abilities.
    function view:Refresh()
        local template = view:Template()
        local ranked = template and #ns:PriorityOrder(template) or 0
        local hidden = math.max(0, ranked - VISIBLE_ROWS)
        bar:SetMinMaxValues(0, hidden)
        bar:SetShown(hidden > 0)
        if bar:GetValue() > hidden then bar:SetValue(hidden) end
        view:SetVerticalScroll(bar:GetValue() * ROW)
        list:Refresh()
    end

    -- Row r = the ability ranked r (empty bar slots have no rank).
    function list:Refresh()
        local template = view:Template()
        local order = template and ns:PriorityOrder(template) or {}
        local count = #order
        for i, row in ipairs(self.rows) do
            local index = order[i]
            local slot = index and template.slots[index]
            row.slot = slot
            if slot then
                local label, icon = SlotLabel(slot)
                row.name:SetText(label .. " |cff808080- button " .. index .. "|r")
                row.icon:SetTexture(icon)
                row.missing:SetText("Only if missing: " .. (slot.whenMissing and "|cff00ff00On|r" or "|cffff6060Off|r"))
                row.popIn:SetText("Pop-in: " .. (slot.popIn and "|cff00ff00On|r" or "|cffff6060Off|r"))
                row.anyStance:SetText("Any stance: " .. (slot.anyStance and "|cff00ff00On|r" or "|cffff6060Off|r"))
                row.up:SetEnabled(i > 1)
                row.down:SetEnabled(i < count)
                row:Show()
            else
                row:Hide()
            end
        end
    end
    return view
end

-- Glow -------------------------------------------------------------------------------

-- `steady`: no pulse (the "queued" glow).
local function CreateGlow(parent, button, steady)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetPoint("TOPLEFT", button, "TOPLEFT", -3, 3)
    glow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 3, -3)
    glow:SetFrameLevel(button:GetFrameLevel() + 10)

    local thickness = 3
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, thickness },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, thickness },
        { "TOPLEFT", "BOTTOMLEFT", thickness, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", thickness, nil },
    }
    for _, edge in ipairs(edges) do
        local tex = glow:CreateTexture(nil, "OVERLAY")
        tex:SetColorTexture(GLOW[1], GLOW[2], GLOW[3], 1)
        tex:SetPoint(edge[1])
        tex:SetPoint(edge[2])
        if edge[3] then tex:SetWidth(edge[3]) end
        if edge[4] then tex:SetHeight(edge[4]) end
    end

    local wash = glow:CreateTexture(nil, "ARTWORK")
    wash:SetPoint("TOPLEFT", thickness, -thickness)
    wash:SetPoint("BOTTOMRIGHT", -thickness, thickness)
    wash:SetColorTexture(GLOW[1], GLOW[2], GLOW[3], 0.2)
    wash:SetBlendMode("ADD")

    if steady then return glow end

    -- Gentle pulse so it catches the eye.
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.45)
    fade:SetDuration(0.6)
    pulse:Play()
    return glow
end

-- Steady gold glow on a queued next-swing ability (Heroic Strike, Cleave), held from your
-- click until the swing. Made the first time a button needs it.
function ns:ShowQueuedGlow(btn, shown)
    if shown and not btn.queuedGlow then
        btn.queuedGlow = CreateGlow(btn, btn, true)
    end
    if btn.queuedGlow then
        btn.queuedGlow:SetShown(shown)
    end
end

function ns:CreateHighlights()
    for k = 1, ns.MAX_BUTTONS do
        local parent = ns.holder
        local gates = {}
        for j = 1, k - 1 do
            local gate = CreateFrame("Frame", nil, parent)
            gate:SetAllPoints(ns.holder)
            gates[j] = gate
            parent = gate
        end
        local own = CreateFrame("Frame", nil, parent)
        own:SetAllPoints(ns.holder)
        local glow = CreateGlow(own, ns.buttons[k])
        own:Hide()
        chains[k] = { gates = gates, own = own, glow = glow, button = k }
    end
end

-- Debuffs ------------------------------------------------------------------------------

-- The spell name an ability's debuff has (a macro uses its #showtooltip spell).
local function DebuffName(slot)
    local kind, ref = ns.Resolve(slot)
    if kind ~= "spell" then return end
    return (ns.C.GetSpellInfo(ref))
end

-- Asking the game: is YOUR debuff of this name on the target? true / false / nil (hidden).
-- In combat the game may hide enemy debuffs from add-ons (then this says "missing").
local function GameSaysOnTarget(name)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
    local ok, found = pcall(function()
        return C_UnitAuras.GetAuraDataBySpellName("target", name, "HARMFUL|PLAYER") ~= nil
    end)
    if ok then return found end
end

-- Backup that doesn't read the enemy at all: remember your own successful casts of these
-- debuffs, on which target, and until when (the duration comes from the spell's own
-- description, e.g. "over 21 sec").
local tracked = {} -- [debuff name] = { guid = target GUID or nil, expires = time }

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- The target's GUID if the game shows it (nil when hidden).
local function TargetGUID()
    local ok, guid = pcall(UnitGUID, "target")
    if ok and guid and not IsSecret(guid) then
        return guid
    end
end

local function SpellDuration(spellID)
    local ok, text = pcall(function()
        return C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
    end)
    if ok and type(text) == "string" and not IsSecret(text) then
        local seconds = text:match("(%d+%.?%d*) sec")
        if seconds then return tonumber(seconds) end
    end
    return 15 -- unknown: a common debuff length
end

local function IsWhenMissingName(name)
    for i = 1, ns.MAX_BUTTONS do
        local slot = ns.slots and ns.slots[i]
        if slot and slot.whenMissing and DebuffName(slot) == name then
            return true
        end
    end
end

-- You successfully cast something: if it's one of the watched debuffs, remember it.
local function OnPlayerCast(spellID)
    local ok, name = pcall(function()
        if IsSecret(spellID) then return nil end
        return (ns.C.GetSpellInfo(spellID))
    end)
    if not ok or not name or not IsWhenMissingName(name) or not UnitExists("target") then return end
    tracked[name] = { guid = TargetGUID(), expires = GetTime() + SpellDuration(spellID) }
end

-- From your own casts: true while your debuff should still be on this target.
local function TrackedOnTarget(name)
    local entry = tracked[name]
    if not entry or GetTime() > entry.expires or not UnitExists("target") or UnitIsDead("target") then
        return false
    end
    local guid = TargetGUID()
    if entry.guid and guid then
        return entry.guid == guid
    end
    return true -- can't tell targets apart right now: assume the same one
end

-- Is YOUR debuff from this ability on the target? The game's answer when it gives one,
-- otherwise your own cast record.
local function TargetHasMyDebuff(slot)
    local name = DebuffName(slot)
    if not name or not UnitExists("target") then return false end
    return GameSaysOnTarget(name) == true or TrackedOnTarget(name)
end
ns.TargetHasMyDebuff = TargetHasMyDebuff

function ns:CreateDebuffTracking()
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, _, _, _, spellID)
        OnPlayerCast(spellID)
    end)
    ns.C.TryRegisterEvent(events, "UNIT_SPELLCAST_SUCCEEDED", "player")
end

-- /abb auras: what the add-on sees for abilities set to "Only if missing".
function ns:AuraStatus()
    local any = false
    for i = 1, ns.db.layout.numButtons do
        local slot = ns.slots and ns.slots[i]
        if slot and slot.whenMissing then
            any = true
            local name = DebuffName(slot) or "?"
            if not UnitExists("target") then
                ns.Print(("%d. %s: no target"):format(i, name))
            else
                local game = GameSaysOnTarget(name)
                local gameText = (game == true and "|cff00ff00on target|r")
                    or (game == false and "|cffffd200not seen|r") or "|cffff6060hidden|r"
                local entry = tracked[name]
                local trackText = TrackedOnTarget(name)
                    and ("|cff00ff00on target, %ds left|r"):format(math.ceil(entry.expires - GetTime()))
                    or "|cffffd200none|r"
                ns.Print(("%d. %s: game says %s; your cast record: %s -> %s"):format(i, name, gameText, trackText,
                    TargetHasMyDebuff(slot) and "|cff00ff00won't glow|r" or "|cffffd200may glow|r"))
            end
        end
    end
    if not any then
        ns.Print("No abilities are set to \"Only if missing\" (Priority tab).")
    end
end

-- "ready", "notready", or "cooldown" (= ready unless the hidden cooldown is running).
-- `swingQueued`: a next-swing ability is waiting for your swing.
local function SlotState(btn, layout, swingQueued)
    if not btn.slot or not btn:IsShown() or not btn.resolvedKind then
        return "notready"
    end
    -- Only one ability can wait for the swing: the queued one needs no more clicks, and
    -- clicking another (Cleave over Heroic Strike) would replace it. The glow skips both.
    if swingQueued and btn.nextSwing then
        return "notready"
    end
    -- "Only if missing": your debuff from it is already on the target, so it isn't needed.
    if btn.slot.whenMissing and TargetHasMyDebuff(btn.slot) then
        return "notready"
    end
    -- Short on rage/energy/mana only: with "wait for power" on, it still counts, so the
    -- glow stays on it rather than jumping to a cheaper, lower-priority ability.
    if not btn.usableNow and not (layout.highlightWaitPower and btn.onlyShortOnPower) then
        return "notready"
    end
    if layout.highlightRange and btn.inRange == false then
        return "notready"
    end
    -- Execute through "Any stance": ready only while the target is below the threshold
    -- (hidden value; the game applies it). It has no cooldown of its own.
    if btn.healthGate then
        return "health"
    end
    if btn.fadeDuration then
        return "cooldown"
    end
    if btn.cdDuration and btn.cdDuration > GCD_MAX and (btn.cdStart + btn.cdDuration) > GetTime() then
        return "notready"
    end
    return "ready"
end

-- A gate lets the glow through (opacity 1) when its ability is NOT ready.
local function SetGate(frame, state, btn)
    if state == "notready" then
        frame:SetAlpha(1)
    elseif state == "ready" then
        frame:SetAlpha(0)
    elseif state == "health" then
        frame:SetAlpha(ns:HealthGateValue(btn.healthGate, 0, 1)) -- not low yet -> through
    else
        frame:SetAlphaFromBoolean(btn.fadeDuration:IsActive(), 1, 0) -- on cooldown -> through
    end
end

-- The own gate shows the glow when this ability IS ready.
local function SetOwn(frame, state, btn)
    if state == "ready" then
        frame:SetAlpha(1)
    elseif state == "notready" then
        frame:SetAlpha(0)
    elseif state == "health" then
        frame:SetAlpha(ns:HealthGateValue(btn.healthGate, 1, 0)) -- below threshold -> glow
    else
        frame:SetAlphaFromBoolean(btn.fadeDuration:IsActive(), 0, 1) -- off cooldown -> glow
    end
end
ns.SetOwn = SetOwn -- shared with the interrupt alert (Interrupt.lua)


-- Called after every button update (about 10 times a second while the bar is visible).
function ns:UpdateHighlights()
    local layout = ns.db.layout
    local enabled = layout.highlight -- also while unlocked (e.g. while moving the stance indicator)
    if not ns.slots then return end -- not logged in yet

    local order = ns:PriorityOrder()
    local swingQueued = false
    for _, index in ipairs(order) do
        swingQueued = swingQueued or ns.buttons[index].queued
    end
    local states = {}
    for _, index in ipairs(order) do
        states[index] = SlotState(ns.buttons[index], layout, swingQueued)
    end

    -- Chain r belongs to the ability ranked r; its gates to the abilities ranked above it.
    for r, chain in ipairs(chains) do
        local index = order[r]
        local btn = index and ns.buttons[index]
        if not enabled or not btn or not btn.slot or not btn:IsShown() then
            chain.own:Hide()
        else
            if chain.button ~= index then
                chain.button = index
                chain.glow:ClearAllPoints()
                chain.glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
                chain.glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
            end
            for j, gate in ipairs(chain.gates) do
                SetGate(gate, states[order[j]], ns.buttons[order[j]])
            end
            SetOwn(chain.own, states[index], btn)
            chain.own:Show()
        end
    end
end
