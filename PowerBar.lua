-- AbilityBarAddOnWow: PowerBar
-- A thin bar with your own rage / energy / mana, sitting just above the ability buttons.
-- It is attached to the button holder, so it moves with the buttons (also under a nameplate).
-- Display-only, so it updates freely in combat. Power may be a hidden ("secret") value on
-- the modern engine: it's handed straight to the bar, never calculated with.

local _, ns = ...

local UNIT = "player"
local BAR_TEXTURE = "Interface\\TargetingFrame\\UI-StatusBar"

-- Used if the game's own PowerBarColor table is missing.
local FALLBACK_COLORS = {
    MANA = { r = 0, g = 0, b = 1 },
    RAGE = { r = 1, g = 0, b = 0 },
    FOCUS = { r = 1, g = 0.5, b = 0.25 },
    ENERGY = { r = 1, g = 1, b = 0 },
    RUNIC_POWER = { r = 0, g = 0.82, b = 1 },
}

local bar

local function UpdateColor()
    local _, token, r, g, b = UnitPowerType(UNIT)
    local color = (PowerBarColor and token and PowerBarColor[token]) or (token and FALLBACK_COLORS[token])
    if color then
        bar:SetStatusBarColor(color.r, color.g, color.b)
    elseif r then
        bar:SetStatusBarColor(r, g, b)
    else
        bar:SetStatusBarColor(0, 0, 1)
    end
end

local function UpdateValue()
    bar:SetMinMaxValues(0, UnitPowerMax(UNIT))
    bar:SetValue(UnitPower(UNIT))
end

function ns:UpdatePowerBar()
    if not bar or not bar:IsShown() then return end
    UpdateColor()
    UpdateValue()
end

function ns:CreatePowerBar()
    bar = CreateFrame("StatusBar", "AbilityBarPowerBar", ns.holder)
    bar:SetStatusBarTexture(BAR_TEXTURE)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.75)

    bar:SetScript("OnShow", function()
        ns:UpdatePowerBar()
    end)
    bar:SetScript("OnEvent", function(_, event)
        if event == "UNIT_DISPLAYPOWER" then
            UpdateColor() -- e.g. a druid changing form
        end
        UpdateValue()
    end)
    for _, event in ipairs({ "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        ns.C.TryRegisterEvent(bar, event, UNIT)
    end
    ns.powerBar = bar
end

-- Placement: across the top edge of the button row. Called by the layout.
function ns:LayoutPowerBar(layout)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", ns.holder, "TOPLEFT", 0, 2)
    bar:SetPoint("BOTTOMRIGHT", ns.holder, "TOPRIGHT", 0, 2)
    bar:SetHeight(layout.powerHeight)
    if layout.powerBar then
        bar:Show()
        ns:UpdatePowerBar()
    else
        bar:Hide()
    end
end
