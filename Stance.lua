-- AbilityBarAddOnWow: Stance
-- Shows your current stance (warrior), form (druid) or similar, each part switchable in
-- settings (General tab):
--   * stance icon   - small icon + name at the left end of the button row
--   * bar frame     - the enemy bar's border in the stance's color
--   * power outline - an outline around the rage/energy/mana bar in the stance's color
--   * indicator     - icon + colored name that stays on screen even when the bar is hidden;
--                     drag it while the bar is unlocked
-- Warrior colors: Battle = yellow, Defensive = blue, Berserker = red.
-- All display-only, so everything updates freely in combat.

local _, ns = ...

local GAP = 4
local BORDER = 2

local COLORS = {
    ["Battle Stance"] = { 1, 0.82, 0 }, -- yellow
    ["Defensive Stance"] = { 0.25, 0.55, 1 }, -- blue
    ["Berserker Stance"] = { 1, 0.15, 0.1 }, -- red
    ["Bear Form"] = { 0.65, 0.45, 0.2 },
    ["Dire Bear Form"] = { 0.65, 0.45, 0.2 },
    ["Cat Form"] = { 1, 0.75, 0.2 },
    ["Travel Form"] = { 0.4, 0.8, 0.4 },
    ["Aquatic Form"] = { 0.3, 0.7, 0.9 },
    ["Moonkin Form"] = { 0.55, 0.55, 1 },
    ["Stealth"] = { 0.6, 0.3, 0.8 },
    ["Shadowform"] = { 0.55, 0.2, 0.75 },
}
local DEFAULT_COLOR = { 0.8, 0.8, 0.8 }

local icon -- small icon beside the buttons
local barBorder -- frame around the enemy bar
local powerBorder -- outline around the power bar
local indicator -- always-on, movable

-- Icon, name and color of the active stance/form, or nil.
local function ActiveForm()
    local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i = 1, count do
        local texture, isActive, _, spellID = GetShapeshiftFormInfo(i)
        if isActive then
            local name = spellID and ns.C.GetSpellInfo(spellID)
            return texture, name, (name and COLORS[name]) or DEFAULT_COLOR
        end
    end
end
ns.ActiveStance = ActiveForm

-- "Defensive Stance" -> "Defensive": short enough for small labels.
local function ShortName(name)
    return name and (name:match("^(%S+) Stance$") or name) or ""
end

-- Four edge textures around `anchor`, `offset` pixels outside it.
local function CreateBorder(parent, anchor, offset)
    local border = CreateFrame("Frame", nil, parent)
    border:SetPoint("TOPLEFT", anchor, "TOPLEFT", -offset, offset)
    border:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", offset, -offset)
    border:SetFrameLevel(anchor:GetFrameLevel() + 3)
    border.edges = {}
    for _, edge in ipairs({
        { "TOPLEFT", "TOPRIGHT", nil, BORDER },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, BORDER },
        { "TOPLEFT", "BOTTOMLEFT", BORDER, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", BORDER, nil },
    }) do
        local tex = border:CreateTexture(nil, "OVERLAY")
        tex:SetPoint(edge[1])
        tex:SetPoint(edge[2])
        if edge[3] then tex:SetWidth(edge[3]) end
        if edge[4] then tex:SetHeight(edge[4]) end
        border.edges[#border.edges + 1] = tex
    end
    function border:SetColor(color)
        for _, tex in ipairs(self.edges) do
            tex:SetColorTexture(color[1], color[2], color[3], 1)
        end
    end
    border:Hide()
    return border
end

local function SetShown(frame, shown)
    if shown then frame:Show() else frame:Hide() end
end

-- Updates every stance visual (stance change, settings change, layout).
function ns:UpdateStanceIcon()
    if not icon then return end
    local layout = ns.db.layout
    local texture, name, color = ActiveForm()

    -- Icon beside the buttons.
    if layout.stanceIcon and texture then
        icon.icon:SetTexture(texture)
        icon.label:SetText(ShortName(name))
        icon.label:SetTextColor(color[1], color[2], color[3])
        icon:Show()
    else
        icon:Hide()
    end

    -- Enemy bar frame and power bar outline.
    if texture then
        barBorder:SetColor(color)
        powerBorder:SetColor(color)
    end
    SetShown(barBorder, layout.stanceFrame and texture ~= nil)
    SetShown(powerBorder, layout.stancePowerBorder and texture ~= nil)

    -- Always-on indicator (shown while unlocked too, so it can be placed).
    if layout.stanceIndicator and (texture or not layout.locked) then
        indicator.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        indicator.label:SetText(texture and ShortName(name) or "Stance")
        local c = color or DEFAULT_COLOR
        indicator.label:SetTextColor(c[1], c[2], c[3])
        indicator.frame:SetColor(c)
        indicator:Show()
    else
        indicator:Hide()
    end
end

-- Creation --------------------------------------------------------------------------------

local function CreateIndicator()
    indicator = CreateFrame("Frame", "AbilityBarStanceIndicator", UIParent)
    indicator:SetFrameStrata("MEDIUM")
    indicator:SetClampedToScreen(true)
    indicator:SetMovable(true)
    indicator:RegisterForDrag("LeftButton")

    local bg = indicator:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.8)
    indicator.icon = indicator:CreateTexture(nil, "ARTWORK")
    indicator.icon:SetPoint("TOPLEFT", BORDER, -BORDER)
    indicator.icon:SetPoint("BOTTOMRIGHT", -BORDER, BORDER)
    indicator.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    indicator.frame = CreateBorder(indicator, indicator, 0)
    indicator.frame:Show()
    indicator.label = indicator:CreateFontString(nil, "OVERLAY")
    indicator.label:SetPoint("TOP", indicator, "BOTTOM", 0, -2)

    indicator:SetScript("OnDragStart", function(self)
        if not ns.db.layout.locked then self:StartMoving() end
    end)
    indicator:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        ns.db.layout.stanceIndicatorPos = { point = point, relPoint = relPoint, x = x, y = y }
        if self.SetUserPlaced then self:SetUserPlaced(false) end
    end)
    indicator:SetScript("OnEnter", function(self)
        if ns.db.layout.locked then return end
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
        end
        GameTooltip:SetText("Stance indicator")
        GameTooltip:AddLine("Drag to move (while the bar is unlocked).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    indicator:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    indicator:Hide()
end

function ns:CreateStanceIcon()
    icon = CreateFrame("Frame", "AbilityBarStanceIcon", ns.holder)
    local bg = icon:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.8)
    icon.icon = icon:CreateTexture(nil, "ARTWORK")
    icon.icon:SetAllPoints()
    icon.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.label = icon:CreateFontString(nil, "OVERLAY")
    icon.label:SetPoint("TOP", icon, "BOTTOM", 0, -1)
    icon:Hide()

    barBorder = CreateBorder(ns.root, ns.root, 3)
    powerBorder = CreateBorder(ns.powerBar, ns.powerBar, 1)
    CreateIndicator()

    icon:SetScript("OnEvent", function()
        ns:UpdateStanceIcon()
    end)
    for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_ENTERING_WORLD" }) do
        ns.C.TryRegisterEvent(icon, event)
    end
end

-- Placement (called by the layout, out of combat).
function ns:LayoutStanceIcon(layout)
    local size = math.max(12, math.floor(layout.buttonSize * 0.75))
    icon:ClearAllPoints()
    icon:SetSize(size, size)
    icon:SetPoint("RIGHT", ns.holder, "LEFT", -GAP, 0)
    icon.label:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.32)), "OUTLINE")

    local pos = layout.stanceIndicatorPos
    local indicatorSize = layout.stanceIndicatorSize
    indicator:ClearAllPoints()
    indicator:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    indicator:SetSize(indicatorSize, indicatorSize)
    indicator.label:SetFont(STANDARD_TEXT_FONT, math.max(9, math.floor(indicatorSize * 0.3)), "OUTLINE")
    indicator:EnableMouse(not layout.locked) -- locked: never in the way of clicks

    ns:UpdateStanceIcon()
end
