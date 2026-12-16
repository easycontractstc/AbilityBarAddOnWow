-- AbilityBarAddOnWow: Stance
-- Shows your current stance (warrior), form (druid) or similar, each part switchable in
-- settings (General tab):
--   * stance icon   - small icon at the left end of the button row, rimmed in the color
--   * bar frame     - a colored rim hugging the enemy health bar
--   * power outline - a colored rim hugging the rage/energy/mana bar
--   * indicator     - round icon with a colored ring and the stance name, on screen even
--                     when the bar is hidden; drag it while the bar is unlocked
-- Warrior colors: Battle = yellow, Defensive = blue, Berserker = red.
-- All display-only, so everything updates freely in combat.

local _, ns = ...

local GAP = 4
local RING = 2 -- width of the colored ring around the indicator
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local COLORS = {
    ["Battle Stance"] = { 1, 0.8, 0.1 }, -- yellow
    ["Defensive Stance"] = { 0.3, 0.6, 1 }, -- blue
    ["Berserker Stance"] = { 1, 0.2, 0.15 }, -- red
    ["Bear Form"] = { 0.75, 0.5, 0.25 },
    ["Dire Bear Form"] = { 0.75, 0.5, 0.25 },
    ["Cat Form"] = { 1, 0.75, 0.2 },
    ["Travel Form"] = { 0.45, 0.85, 0.45 },
    ["Aquatic Form"] = { 0.35, 0.75, 0.95 },
    ["Moonkin Form"] = { 0.6, 0.6, 1 },
    ["Stealth"] = { 0.7, 0.4, 0.9 },
    ["Shadowform"] = { 0.65, 0.3, 0.85 },
}
local DEFAULT_COLOR = { 0.8, 0.8, 0.8 }

local icon -- small icon beside the buttons
local barRim -- rim around the enemy health bar
local powerRim -- rim around the power bar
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

-- Label text a bit lighter than the stance color, so it reads on dark backgrounds.
local function Lighter(color)
    return color[1] + (1 - color[1]) * 0.35, color[2] + (1 - color[2]) * 0.35, color[3] + (1 - color[3]) * 0.35
end

-- A solid colored rim hugging `frame`, with a thin dark line outside it for contrast.
-- Drawn behind the frame's own content (lowest background sublevels), so it shows only
-- around the edge. The frames it's used on already have a 1px black rim, which the color
-- covers. Hidden together with the frame.
local function CreateRim(frame, thickness)
    local outer = 1 + thickness
    local dark = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    dark:SetPoint("TOPLEFT", -(outer + 1), outer + 1)
    dark:SetPoint("BOTTOMRIGHT", outer + 1, -(outer + 1))
    dark:SetColorTexture(0, 0, 0, 0.85)
    local color = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    color:SetPoint("TOPLEFT", -outer, outer)
    color:SetPoint("BOTTOMRIGHT", outer, -outer)
    local inner = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    inner:SetPoint("TOPLEFT", -1, 1)
    inner:SetPoint("BOTTOMRIGHT", 1, -1)
    inner:SetColorTexture(0, 0, 0, 1) -- stops the color showing through the empty part of the bar

    local rim = {}
    function rim:SetColor(c)
        color:SetColorTexture(c[1], c[2], c[3], 1)
    end
    function rim:SetShown(shown)
        dark:SetShown(shown)
        color:SetShown(shown)
        inner:SetShown(shown)
    end
    rim:SetShown(false)
    return rim
end

-- A texture clipped to a circle.
local function Round(parent, layer, sublevel)
    local tex = parent:CreateTexture(nil, layer, nil, sublevel)
    local mask = parent:CreateMaskTexture()
    mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(tex)
    tex:AddMaskTexture(mask)
    return tex
end

-- Updates every stance visual (stance change, settings change, layout).
function ns:UpdateStanceIcon()
    if not icon then return end
    local layout = ns.db.layout
    local texture, name, color = ActiveForm()

    -- Icon beside the buttons.
    if layout.stanceIcon and texture then
        icon.icon:SetTexture(texture)
        icon.rim:SetColor(color)
        icon:Show()
    else
        icon:Hide()
    end

    -- Rims around the enemy health bar and the power bar.
    if texture then
        barRim:SetColor(color)
        powerRim:SetColor(color)
    end
    barRim:SetShown(layout.stanceFrame and texture ~= nil)
    powerRim:SetShown(layout.stancePowerBorder and texture ~= nil)

    -- Always-on indicator (also shown while unlocked with no stance, so it can be placed).
    if layout.stanceIndicator and (texture or not layout.locked) then
        local c = color or DEFAULT_COLOR
        indicator.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        indicator.ring:SetColorTexture(c[1], c[2], c[3], 1)
        indicator.label:SetText(texture and ShortName(name) or "Stance")
        indicator.label:SetTextColor(Lighter(c))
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

    -- Round: dark edge, colored ring, then the icon.
    indicator.edge = Round(indicator, "BACKGROUND", 0)
    indicator.edge:SetPoint("TOPLEFT", -1, 1)
    indicator.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    indicator.edge:SetColorTexture(0, 0, 0, 0.9)
    indicator.ring = Round(indicator, "BORDER", 0)
    indicator.ring:SetAllPoints()
    indicator.icon = Round(indicator, "ARTWORK", 0)
    indicator.icon:SetPoint("TOPLEFT", RING, -RING)
    indicator.icon:SetPoint("BOTTOMRIGHT", -RING, RING)
    indicator.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    indicator.label = indicator:CreateFontString(nil, "OVERLAY")
    indicator.label:SetPoint("TOP", indicator, "BOTTOM", 0, -2)
    indicator.label:SetShadowColor(0, 0, 0, 1)
    indicator.label:SetShadowOffset(1, -1)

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
    icon.icon = icon:CreateTexture(nil, "ARTWORK")
    icon.icon:SetAllPoints()
    icon.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.rim = CreateRim(icon, 1)
    icon.rim:SetShown(true)
    icon:Hide()

    barRim = CreateRim(ns.health, 2)
    powerRim = CreateRim(ns.powerBar, 1)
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
    icon:SetPoint("RIGHT", ns.holder, "LEFT", -GAP - 2, 0)

    local pos = layout.stanceIndicatorPos
    local indicatorSize = layout.stanceIndicatorSize
    indicator:ClearAllPoints()
    indicator:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    indicator:SetSize(indicatorSize, indicatorSize)
    indicator.label:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(indicatorSize * 0.34)), "OUTLINE")
    indicator:EnableMouse(not layout.locked) -- locked: never in the way of clicks

    ns:UpdateStanceIcon()
end
