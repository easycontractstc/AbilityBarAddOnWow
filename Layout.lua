-- AbilityBarAddOnWow: Layout
-- Positions the enemy bar and the buttons from the saved settings, and decides when the
-- whole thing is visible. Runs out of combat only; requests made in combat wait for it to end.

local _, ns = ...

local function SetShown(frame, shown)
    if shown then frame:Show() else frame:Hide() end
end

-- When the bar is visible. These conditions are checked by the game itself, so they keep
-- working during combat.
local function VisibilityCondition(layout)
    if not layout.locked then
        return "show" -- always visible while you set it up
    elseif layout.showOn == "any" then
        return "[@target,exists,nodead] show; hide"
    end
    return "[@target,harm,nodead] show; hide"
end

local function DoLayout()
    local layout = ns.db.layout
    local root, health, cast = ns.root, ns.health, ns.cast

    root:SetScale(layout.scale)
    root:ClearAllPoints()
    root:SetPoint(layout.point, UIParent, layout.relPoint, layout.x, layout.y)
    root:SetSize(layout.barWidth, layout.barHeight + 2 + layout.castHeight)
    root:EnableMouse(not layout.locked) -- locked: clicks pass through the enemy bar

    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", root, "TOPLEFT")
    health:SetPoint("TOPRIGHT", root, "TOPRIGHT")
    health:SetHeight(layout.barHeight)

    -- Cast bar under the health bar, with room on the left for the spell icon.
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", health, "BOTTOMLEFT", layout.castHeight + 2, -2)
    cast:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 0, -2)
    cast:SetHeight(layout.castHeight)
    cast.icon:SetWidth(layout.castHeight)

    -- Buttons: one row inside the holder. Slot 1 is nearest the enemy bar, so for LEFT
    -- the row runs right to left.
    local size, gap, count = layout.buttonSize, layout.spacing, layout.numButtons
    local holder = ns.holder
    holder:SetSize(count * size + (count - 1) * gap, size)
    for i, btn in ipairs(ns.buttons) do
        btn:ClearAllPoints()
        btn:SetSize(size, size)
        local offset = (i - 1) * (size + gap)
        if layout.side == "LEFT" then
            btn:SetPoint("RIGHT", holder, "RIGHT", -offset, 0)
        else
            btn:SetPoint("LEFT", holder, "LEFT", offset, 0)
        end
        ns:StyleCountdown(btn, size)

        -- Empty slots only show while unlocked, so you can drop abilities on them.
        SetShown(btn, i <= count and (btn.slot ~= nil or not layout.locked))
    end

    ns:LayoutPowerBar(layout)

    -- "UNLOCKED" label on the side of the enemy bar away from the buttons.
    local label = root.unlockedLabel
    label:ClearAllPoints()
    if layout.side == "BOTTOM" then
        label:SetPoint("BOTTOM", root, "TOP", 0, 4)
    else
        label:SetPoint("TOP", root, "BOTTOM", 0, -4)
    end
    SetShown(label, not layout.locked)

    -- The holder's home: centered on the chosen side of the enemy bar. The power bar sits
    -- on top of the buttons, so when they hang below something, leave room for it.
    ns.powerRoom = layout.powerBar and (layout.powerHeight + 2) or 0
    if layout.side == "BOTTOM" then
        ns:SetHolderHome("TOP", "BOTTOM", 0, -gap - ns.powerRoom)
    elseif layout.side == "LEFT" then
        ns:SetHolderHome("RIGHT", "LEFT", -gap, 0)
    elseif layout.side == "RIGHT" then
        ns:SetHolderHome("LEFT", "RIGHT", gap, 0)
    else -- TOP
        ns:SetHolderHome("BOTTOM", "TOP", 0, gap)
    end
    ns:UpdatePlateAttachment()

    RegisterStateDriver(root, "visibility", VisibilityCondition(layout))

    ns:UpdateHealth()
    ns:UpdateCast()
    ns:UpdateButtons()
    ns:RefreshOptions()
end

function ns:ApplyLayout()
    return ns:RunOutOfCombat("layout", DoLayout)
end
