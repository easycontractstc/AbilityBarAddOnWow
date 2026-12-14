-- AbilityBarAddOnWow: Rotation
-- The Rotation button: one larger button at the left end of the bar. Clicking it casts the
-- first ability in your priority list that the game can cast right now; its face shows
-- which one that is.
--
-- How it works with WoW's combat rules:
--   * WoW won't let an add-on change what a button casts during combat. So the button's
--     macro lists your priority abilities in order, one "/cast" line each, and the GAME
--     decides at click time: lines that can't be cast (cooldown, not enough rage, not
--     usable, out of range) fail, and the first one that can is cast. The skipped lines
--     can show red "not ready" error text (clearing it would need a /run line, which makes
--     WoW ask "Allow custom scripts?").
--   * The face shows the ability that click would cast, using the same trick as the glow:
--     one copy of each ability's icon, stacked, each inside a chain of frames whose
--     opacity the game sets from the hidden cooldown state. Only the first castable one
--     shows. Here "castable" follows the game's rules: being short on rage skips an
--     ability (the game won't wait), unlike the glow's "Wait for rage".
--   * "On next swing" abilities (Heroic Strike, Cleave...) always count as a success when
--     affordable and don't use the global cooldown, so clicks during the global cooldown
--     would cast them every time. They're left out by default; with the setting on they go
--     last, as "/cast !Name" ("!" = queue it, never cancel it on a second click).
--   * Included: spells and items from your priority list. Left out: your own macros
--     (their lines would mix into the rotation) and abilities set to "Only if missing"
--     (a macro can't check whether your debuff is on the target).

local _, ns = ...

local GCD_MAX = 1.5
local BUTTON_NAME = "AbilityBarRotationButton"

local button -- the secure, clickable Rotation button
local faces = {} -- [rotation position] = { gates = {...}, own = frame, icon = texture }
local order = {} -- [rotation position] = main slot index (set by the layout)
local nextSwing = {} -- [main slot index] = true for "on next swing" abilities

-- Which main-bar abilities take part in the rotation.
local function Eligible(slot)
    return slot and (slot.kind == "spell" or slot.kind == "item") and not slot.whenMissing
        and not slot.noRotation -- "Rotation: Off" in the Priority list
end

-- "On next swing" abilities (Heroic Strike, Cleave, Maul, Raptor Strike...): casting them
-- only queues them on your next weapon swing, so the game treats the line as a success
-- whenever you have the rage (even out of range), and casting again cancels them. They
-- go last in the rotation, with "!" so a click never cancels them.
local NEXT_SWING_NAMES = { ["Heroic Strike"] = true, ["Cleave"] = true, ["Maul"] = true, ["Raptor Strike"] = true }

local function IsNextSwing(slot)
    if not slot or slot.kind ~= "spell" then return false end
    if NEXT_SWING_NAMES[slot.name] then return true end
    local ok, text = pcall(function()
        return C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(slot.id)
    end)
    if ok and type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
        local lower = text:lower()
        return lower:find("next melee", 1, true) or lower:find("next attack", 1, true)
            or lower:find("next swing", 1, true) or false
    end
    return false
end

-- Rotation order: eligible abilities in priority order, "next swing" ones moved to the end.
local function BuildOrder()
    wipe(order)
    wipe(nextSwing)
    local later = {}
    for i = 1, ns.db.layout.numButtons do
        local slot = ns.slots and ns.slots[i]
        if Eligible(slot) then
            if IsNextSwing(slot) then
                -- Left out unless the setting is on: they don't use the global cooldown,
                -- so clicks during it would cast them every time.
                if ns.db.layout.rotationNextSwing then
                    nextSwing[i] = true
                    later[#later + 1] = i
                end
            else
                order[#order + 1] = i
            end
        end
    end
    for _, i in ipairs(later) do
        order[#order + 1] = i
    end
end

local function MacroText()
    local lines = {}
    for _, i in ipairs(order) do
        local slot = ns.slots[i]
        if slot.kind == "spell" then
            lines[#lines + 1] = "/cast " .. (nextSwing[i] and "!" or "") .. slot.name
        else
            lines[#lines + 1] = "/use item:" .. slot.id
        end
    end
    if #lines == 0 then return nil end
    -- No "/run" line to clear the red "not ready" errors: on this engine any /run in a
    -- macro makes WoW ask "Allow custom scripts?", so the errors are left alone.
    return table.concat(lines, "\n")
end

local function IsQueued(spellName)
    local fn = (C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    if not fn then return false end
    local ok, current = pcall(fn, spellName)
    return ok and current == true
end

-- "ready", "notready" or "cooldown", by the game's rules for a /cast line.
local function CastState(btn, index)
    local slot = btn.slot
    if not Eligible(slot) or not btn:IsShown() or not btn.resolvedKind then
        return "notready"
    end
    if not btn.usableNow then -- includes not enough rage: the line would fail
        return "notready"
    end
    if nextSwing[index] then
        -- Queues even out of range; already queued means the "!" line does nothing.
        if IsQueued(slot.name) then
            return "notready"
        end
    elseif btn.inRange == false then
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

-- Face --------------------------------------------------------------------------------

local function CreateFaceIcon(parent)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return icon
end

-- Face position p shows rotation ability order[p] only if it's castable and every ability
-- before it in the rotation (positions 1..p-1) isn't.
function ns:UpdateRotationFace()
    if not button or not button:IsVisible() then return end
    local states = {}
    for p, index in ipairs(order) do
        states[p] = CastState(ns.buttons[index], index)
    end
    local anyShown = false
    for p, face in ipairs(faces) do
        local index = order[p]
        local btn = index and ns.buttons[index]
        if not btn or not Eligible(btn.slot) or not btn:IsShown() then
            face.own:Hide()
        else
            for q, gate in ipairs(face.gates) do
                ns.SetGate(gate, states[q], ns.buttons[order[q]])
            end
            ns.SetOwn(face.own, states[p], btn)
            face.icon:SetTexture(btn.icon:GetTexture())
            face.own:Show()
            anyShown = true
        end
    end
    button.empty:SetShown(not anyShown)
end

-- Creation and layout ---------------------------------------------------------------

function ns:CreateRotationButton()
    button = CreateFrame("Button", BUTTON_NAME, ns.root, "SecureActionButtonTemplate")
    button:SetAttribute("type", "macro")
    button:RegisterForClicks(ns:ClickMode())

    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.85, 0.7, 0.2, 0.9)
    local inner = button:CreateTexture(nil, "BORDER")
    inner:SetAllPoints()
    inner:SetColorTexture(0, 0, 0, 0.85)

    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    -- Shown when nothing in the rotation can be cast right now.
    button.empty = button:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
    button.empty:SetPoint("CENTER")
    button.empty:SetText("...")

    button:SetScript("OnEnter", function(self)
        if ns.db.layout.locked and not ns.db.layout.tooltips then return end
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        end
        GameTooltip:SetText("Rotation button")
        GameTooltip:AddLine("Casts the first ability in your priority list that the game can cast right now (the one shown).", 1, 1, 1, true)
        GameTooltip:AddLine("Leaves out your own macros and \"Only if missing\" abilities.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)

    -- One stacked face icon per main slot, each inside its gate chain.
    for k = 1, ns.MAX_BUTTONS do
        local parent = button
        local gates = {}
        for j = 1, k - 1 do
            local gate = CreateFrame("Frame", nil, parent)
            gate:SetAllPoints(button)
            gates[j] = gate
            parent = gate
        end
        local own = CreateFrame("Frame", nil, parent)
        own:SetAllPoints(button)
        faces[k] = { gates = gates, own = own, icon = CreateFaceIcon(own) }
        own:Hide()
    end
    ns.rotationButton = button
end

function ns:UpdateRotationClickRegistration(mode)
    if button then
        button:RegisterForClicks(mode)
    end
end

-- Placement and macro (called by the layout, out of combat).
function ns:LayoutRotationButton(layout)
    BuildOrder()
    local text = MacroText()
    button:SetAttribute("macrotext", text)
    local show = layout.rotation and layout.locked and text ~= nil
    if not show then
        button:Hide()
        return
    end
    local size = layout.rotationSize
    button:ClearAllPoints()
    button:SetSize(size, size)
    button:SetPoint("RIGHT", ns.holder, "LEFT", -6, 0)
    button:Show()
    ns:UpdateRotationFace()
end

-- /abb rotstatus: the exact macro the Rotation button runs.
function ns:RotationStatus()
    BuildOrder()
    local text = MacroText()
    if not text then
        ns.Print("Rotation button: no abilities to use (spells/items in the Priority list, not \"Only if missing\").")
        return
    end
    ns.Print(("Rotation button is %s. It runs, top to bottom:"):format(
        (button and button:IsShown()) and "shown" or "hidden (turn it on in the Priority tab, and lock the bar)"))
    for line in text:gmatch("[^\n]+") do
        ns.Print("  " .. line)
    end
    local live = button and button:GetAttribute("macrotext")
    if live ~= text then
        ns.Print("|cffff6060The button still has an older macro; it updates out of combat (/reload to be sure).|r")
    end
end

-- Where the stance icon should sit: left of the Rotation button when it shows.
function ns:LeftEdgeFrame()
    if button and button:IsShown() then
        return button
    end
    return ns.holder
end
