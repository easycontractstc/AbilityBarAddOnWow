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

        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetPoint("RIGHT", row.up, "LEFT", -4, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)

        list.rows[i] = row
    end

    function list:Refresh()
        local count = ns.db.layout.numButtons
        for i, row in ipairs(self.rows) do
            if i <= count then
                local label, icon = SlotLabel(ns.slots and ns.slots[i])
                row.name:SetText(label)
                row.icon:SetTexture(icon)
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

-- "Next up": a larger copy of an ability's icon, all stacked in one spot above the bar.
-- Each copy sits in the same gate chain as that ability's glow, so only the copy for the
-- highest-priority ready ability shows. Display-only: click the glowing button on the bar.
local nextAnchor -- where the stacked "Next up" icons sit

local function CreateNextIcon(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(nextAnchor)

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -2, 2)
    bg:SetPoint("BOTTOMRIGHT", 2, -2)
    bg:SetColorTexture(GLOW[1], GLOW[2], GLOW[3], 0.9)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints()
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    frame.label = frame:CreateFontString(nil, "OVERLAY")
    frame.label:SetPoint("BOTTOM", frame, "TOP", 0, 3)
    frame.label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    return frame
end

function ns:CreateHighlights()
    nextAnchor = CreateFrame("Frame", "AbilityBarNextUp", ns.holder)
    nextAnchor:SetSize(1, 1)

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
        local nextIcon = CreateNextIcon(own)
        own:Hide()
        chains[k] = { gates = gates, own = own, glow = glow, nextIcon = nextIcon }
    end
end

-- Placement of "Next up": above the button row (and its power bar), or below the row when
-- the buttons hang below the enemy bar. Called by the layout, out of combat.
function ns:LayoutNextUp(layout)
    local size = layout.nextUpSize
    local powerRoom = layout.powerBar and (layout.powerHeight + 2) or 0
    nextAnchor:ClearAllPoints()
    nextAnchor:SetSize(size, size)
    if layout.side == "BOTTOM" then
        nextAnchor:SetPoint("TOP", ns.holder, "BOTTOM", 0, -6)
    else
        nextAnchor:SetPoint("BOTTOM", ns.holder, "TOP", 0, powerRoom + 18) -- room for the name
    end
    local font = math.max(9, math.floor(size * 0.22))
    for _, chain in ipairs(chains) do
        chain.nextIcon.label:SetFont(STANDARD_TEXT_FONT, font, "OUTLINE")
        chain.nextIcon.label:ClearAllPoints()
        if layout.side == "BOTTOM" then
            chain.nextIcon.label:SetPoint("TOP", chain.nextIcon, "BOTTOM", 0, -3)
        else
            chain.nextIcon.label:SetPoint("BOTTOM", chain.nextIcon, "TOP", 0, 3)
        end
    end
end

-- Keeps a "Next up" copy matching its button: icon, name, and a blue tint while it only
-- waits for rage.
local function UpdateNextIcon(nextIcon, btn)
    nextIcon.icon:SetTexture(btn.icon:GetTexture())
    if btn.onlyShortOnPower then
        nextIcon.icon:SetVertexColor(0.45, 0.45, 1)
    else
        nextIcon.icon:SetVertexColor(1, 1, 1)
    end
    local slot = btn.slot
    local kind, ref = ns.Resolve(slot)
    local name = (kind == "spell" and ns.C.GetSpellInfo(ref)) or slot.name
    nextIcon.label:SetText(name or "")
end

-- "ready", "notready", or "cooldown" (= ready unless the hidden cooldown is running).
local function SlotState(btn, layout)
    if not btn.slot or not btn:IsShown() or not btn.resolvedKind then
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
    local showGlow = layout.highlight and layout.locked
    local showNext = layout.nextUp and layout.locked

    local states = {}
    for j, btn in ipairs(ns.buttons) do
        states[j] = SlotState(btn, layout)
    end

    for k, chain in ipairs(chains) do
        local btn = ns.buttons[k]
        if not (showGlow or showNext) or not btn.slot or not btn:IsShown() then
            chain.own:Hide()
        else
            for j, gate in ipairs(chain.gates) do
                SetGate(gate, states[j], ns.buttons[j])
            end
            SetOwn(chain.own, states[k], btn)
            if showGlow then chain.glow:Show() else chain.glow:Hide() end
            if showNext then
                UpdateNextIcon(chain.nextIcon, btn)
                chain.nextIcon:Show()
            else
                chain.nextIcon:Hide()
            end
            chain.own:Show()
        end
    end
end
