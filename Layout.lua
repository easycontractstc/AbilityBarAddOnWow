-- AbilityBarAddOnWow: Layout
-- Positions the enemy bar and the buttons from the saved settings, and decides when the
-- whole thing is visible. Runs out of combat only; requests made in combat wait for it to end.

local _, ns = ...

local function SetShown(frame, shown)
    if shown then frame:Show() else frame:Hide() end
end

-- When the bar is visible. These conditions are checked by the game itself, so they keep
-- working during combat. "linger" = your target just died: the bar stays a few seconds
-- (see the linger timer in EnemyBar.lua) instead of vanishing at the kill.
local function VisibilityCondition(layout)
    if not layout.locked then
        return "show" -- always visible while you set it up
    end
    local alive = (layout.showOn == "any") and "[@target,exists,nodead] show" or "[@target,harm,nodead] show"
    -- The game's pre-selected ("soft") enemy, as you approach and face it.
    if layout.softTarget then
        alive = alive .. ((layout.showOn == "any") and "; [@softenemy,exists,nodead] show" or "; [@softenemy,harm,nodead] show")
    end
    if (layout.lingerTime or 0) > 0 then
        return alive .. "; [@target,exists,dead] linger; hide"
    end
    return alive .. "; hide"
end

local function DoLayout()
    local layout = ns.db.layout
    local root, health, cast = ns.root, ns.health, ns.cast

    root:SetScale(layout.scale)
    root:ClearAllPoints()
    root:SetPoint(layout.point, UIParent, layout.relPoint, layout.x, layout.y)
    -- Extra room under the health bar for its stance-colored rim.
    local castGap = layout.stanceFrame and 6 or 2
    root:SetSize(layout.barWidth, layout.barHeight + castGap + layout.castHeight)
    root:EnableMouse(not layout.locked) -- locked: clicks pass through the enemy bar

    health:ClearAllPoints()
    health:SetPoint("TOPLEFT", root, "TOPLEFT")
    health:SetPoint("TOPRIGHT", root, "TOPRIGHT")
    health:SetHeight(layout.barHeight)

    -- Cast bar under the health bar, with room on the left for the spell icon.
    cast:ClearAllPoints()
    cast:SetPoint("TOPLEFT", health, "BOTTOMLEFT", layout.castHeight + 2, -castGap)
    cast:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 0, -castGap)
    cast:SetHeight(layout.castHeight)
    cast.icon:SetWidth(layout.castHeight)

    -- Buttons: a grid inside the holder. "Rows" fills a row of `perLine` buttons, then
    -- starts the next row; "Columns" fills a column, then the next. Slot 1 is nearest the
    -- enemy bar, and extra rows/columns stack away from it.
    local size, gap, count = layout.buttonSize, layout.spacing, layout.numButtons
    local perLine = math.max(1, math.min(layout.perLine or count, count))
    local lines = math.ceil(count / perLine)
    local vertical = layout.orientation == "VERTICAL"
    local cols, rows = perLine, lines
    if vertical then cols, rows = lines, perLine end
    local holder = ns.holder
    holder:SetSize(cols * size + (cols - 1) * gap, rows * size + (rows - 1) * gap)
    -- Grow away from the enemy bar: leftwards when the buttons sit on its left, upwards
    -- when they sit above it.
    local xEdge = layout.side == "LEFT" and "RIGHT" or "LEFT"
    local yEdge = layout.side == "TOP" and "BOTTOM" or "TOP"
    local xSign = xEdge == "LEFT" and 1 or -1
    local ySign = yEdge == "BOTTOM" and 1 or -1
    for i, btn in ipairs(ns.buttons) do
        btn:ClearAllPoints()
        btn:SetSize(size, size)
        local line, pos = math.floor((i - 1) / perLine), (i - 1) % perLine
        local col, row = pos, line
        if vertical then col, row = line, pos end
        btn:SetPoint(yEdge .. xEdge, holder, yEdge .. xEdge, xSign * col * (size + gap), ySign * row * (size + gap))
        ns:StyleCountdown(btn, size)

        -- Empty slots only show while unlocked, so you can drop abilities on them.
        SetShown(btn, i <= count and (btn.slot ~= nil or not layout.locked))
    end

    ns:LayoutPowerBar(layout)
    ns:LayoutStanceIcon(layout)
    ns:SyncTemplates(layout) -- bar templates + their tab button

    -- The buttons: centered on the chosen side of the enemy bar. The power bar sits on top
    -- of the buttons, so when they hang below the bar, leave room for it.
    local powerRoom = layout.powerBar and (layout.powerHeight + 2) or 0
    holder:ClearAllPoints()
    if layout.side == "BOTTOM" then
        holder:SetPoint("TOP", root, "BOTTOM", 0, -gap - powerRoom)
    elseif layout.side == "LEFT" then
        holder:SetPoint("RIGHT", root, "LEFT", -gap, 0)
    elseif layout.side == "RIGHT" then
        holder:SetPoint("LEFT", root, "RIGHT", gap, 0)
    else -- TOP
        holder:SetPoint("BOTTOM", root, "TOP", 0, gap)
    end

    -- Second ability set: setup row while unlocked, buttons on enemy nameplates.
    ns:LayoutPlateSetup(layout)
    ns:RefreshPlateGroups()

    RegisterStateDriver(root, "abvis", VisibilityCondition(layout))

    ns:RefreshEnemyUnit()
    ns:UpdateHealth()
    ns:UpdateCast()
    ns:UpdateButtons()
    ns:RefreshOptions()
end

function ns:ApplyLayout()
    return ns:RunOutOfCombat("layout", DoLayout)
end
