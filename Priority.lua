-- AbilityBarAddOnWow: Priority
-- Your main-bar abilities in priority order (top = most important = leftmost button), and
-- a gold "next ability" glow on the highest-priority ability that's ready right now.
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

local ROW = 24
local GCD_MAX = 1.5
local GLOW = { 1, 0.82, 0.2 }

local chains = {} -- [button index] = { gates = {...}, own = frame }

-- Reordering (out of combat) -------------------------------------------------------

function ns:SwapSlots(a, b)
    if a < 1 or b < 1 or a > ns.MAX_BUTTONS or b > ns.MAX_BUTTONS then return end
    if InCombatLockdown() then
        ns.Print("The order can't change during combat.")
        return
    end
    local first, second = ns.slots[a], ns.slots[b]
    ns:SetSlot(a, second)
    ns:SetSlot(b, first)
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
function ns:CreatePriorityList(parent, x, y, width)
    local list = CreateFrame("Frame", nil, parent)
    list:SetPoint("TOPLEFT", x, y)
    list:SetSize(width, ns.MAX_BUTTONS * ROW)
    list.rows = {}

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
            ns:SwapSlots(i, i + 1)
        end)

        row.up = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.up:SetSize(52, 20)
        row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
        row.up:SetText("Up")
        row.up:SetScript("OnClick", function()
            ns:SwapSlots(i, i - 1)
        end)

        -- Per ability: only glow while your debuff from it is missing on the target (Rend...).
        row.missing = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.missing:SetSize(150, 20)
        row.missing:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
        row.missing:SetScript("OnClick", function()
            local slot = ns.slots and ns.slots[i]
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

    function list:Refresh()
        local count = ns.db.layout.numButtons
        for i, row in ipairs(self.rows) do
            if i <= count then
                local slot = ns.slots and ns.slots[i]
                local label, icon = SlotLabel(slot)
                row.name:SetText(label)
                row.icon:SetTexture(icon)
                row.missing:SetEnabled(slot ~= nil)
                row.missing:SetText("Only if missing: " .. ((slot and slot.whenMissing) and "|cff00ff00On|r" or "|cffff6060Off|r"))
                row.up:SetEnabled(i > 1)
                row.down:SetEnabled(i < count)
                row:Show()
            else
                row:Hide()
            end
        end
    end
    return list
end

-- Glow -------------------------------------------------------------------------------

local function CreateGlow(parent, button)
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
        CreateGlow(own, ns.buttons[k])
        own:Hide()
        chains[k] = { gates = gates, own = own }
    end
end

-- Debuffs ------------------------------------------------------------------------------

-- The spell name an ability's debuff has (a macro uses its #showtooltip spell).
local function DebuffName(slot)
    local kind, ref = ns.Resolve(slot)
    if kind ~= "spell" then return end
    return (ns.C.GetSpellInfo(ref))
end

-- Is YOUR debuff from this ability on the target? Returns true, false, or nil when the
-- game hides it from add-ons (then it's treated as not there, so the ability still glows).
local function TargetHasMyDebuff(slot)
    local name = DebuffName(slot)
    if not name or not UnitExists("target") or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then
        return nil
    end
    local ok, found = pcall(function()
        local aura = C_UnitAuras.GetAuraDataBySpellName("target", name, "HARMFUL|PLAYER")
        return aura ~= nil
    end)
    if not ok then
        return nil
    end
    return found
end
ns.TargetHasMyDebuff = TargetHasMyDebuff

-- /abb auras: what the add-on sees for abilities set to "Only if missing".
function ns:AuraStatus()
    local any = false
    for i = 1, ns.db.layout.numButtons do
        local slot = ns.slots and ns.slots[i]
        if slot and slot.whenMissing then
            any = true
            local name = DebuffName(slot) or "?"
            local state = TargetHasMyDebuff(slot)
            local text = (state == true and "|cff00ff00on your target|r")
                or (state == false and "|cffffd200missing on your target|r")
                or (UnitExists("target") and "|cffff6060hidden by the game|r" or "no target")
            ns.Print(("%d. %s: %s"):format(i, name, text))
        end
    end
    if not any then
        ns.Print("No abilities are set to \"Only if missing\" (Priority tab).")
    end
end

-- "ready", "notready", or "cooldown" (= ready unless the hidden cooldown is running).
local function SlotState(btn, layout)
    if not btn.slot or not btn:IsShown() or not btn.resolvedKind then
        return "notready"
    end
    -- "Only if missing": your debuff from it is already on the target, so it isn't needed.
    if btn.slot.whenMissing and TargetHasMyDebuff(btn.slot) == true then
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
    else
        frame:SetAlphaFromBoolean(btn.fadeDuration:IsActive(), 0, 1) -- off cooldown -> glow
    end
end

-- Called after every button update (about 10 times a second while the bar is visible).
function ns:UpdateHighlights()
    local layout = ns.db.layout
    local enabled = layout.highlight and layout.locked

    local states = {}
    for j, btn in ipairs(ns.buttons) do
        states[j] = SlotState(btn, layout)
    end

    for k, chain in ipairs(chains) do
        local btn = ns.buttons[k]
        if not enabled or not btn.slot or not btn:IsShown() then
            chain.own:Hide()
        else
            for j, gate in ipairs(chain.gates) do
                SetGate(gate, states[j], ns.buttons[j])
            end
            SetOwn(chain.own, states[k], btn)
            chain.own:Show()
        end
    end
end
