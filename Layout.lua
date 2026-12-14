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

    -- Buttons: one row on the chosen side, centered on the bar for TOP/BOTTOM,
    -- starting next to the bar for LEFT/RIGHT.
    local size, gap, count = layout.buttonSize, layout.spacing, layout.numButtons
    local rowWidth = count * size + (count - 1) * gap
    for i, btn in ipairs(ns.buttons) do
        btn:ClearAllPoints()
        btn:SetSize(size, size)
        local offset = (i - 1) * (size + gap)
        if layout.side == "BOTTOM" then
            btn:SetPoint("TOPLEFT", root, "BOTTOM", -rowWidth / 2 + offset, -gap)
        elseif layout.side == "LEFT" then
            btn:SetPoint("RIGHT", root, "LEFT", -gap - offset, 0)
        elseif layout.side == "RIGHT" then
            btn:SetPoint("LEFT", root, "RIGHT", gap + offset, 0)
        else -- TOP
            btn:SetPoint("BOTTOMLEFT", root, "TOP", -rowWidth / 2 + offset, gap)
        end
        btn.cdText:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.4)), "OUTLINE")

        -- Empty slots only show while unlocked, so you can drop abilities on them.
        SetShown(btn, i <= count and (btn.slot ~= nil or not layout.locked))
    end

    RegisterStateDriver(root, "visibility", VisibilityCondition(layout))

    ns:UpdateHealth()
    ns:UpdateCast()
    ns:UpdateButtons()
end

function ns:ApplyLayout()
    return ns:RunOutOfCombat("layout", DoLayout)
end
