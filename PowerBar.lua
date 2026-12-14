-- AbilityBarAddOnWow: PowerBar
-- A thin bar with your own rage / energy / mana, sitting just above the ability buttons,
-- with the current amount written inside it.
-- It is attached to the button holder, so it moves with the buttons (also under a nameplate).
-- Display-only, so it updates freely in combat. Power may be a hidden ("secret") value on
-- the modern engine: it's handed straight to the bar and the text, never calculated with.

local _, ns = ...

local UNIT = "player"
local FLAT_TEXTURE = "Interface\\Buttons\\WHITE8x8"
-- The same textures the game's own player frame uses, e.g. ...-Bar-Rage for warriors.
local ATLAS_PREFIX = "UI-HUD-UnitFrame-Player-PortraitOn-Bar-"

-- Used if the game's own PowerBarColor table is missing.
local FALLBACK_COLORS = {
    MANA = { r = 0, g = 0, b = 1, atlasElementName = "Mana" },
    RAGE = { r = 1, g = 0, b = 0, atlasElementName = "Rage" },
    FOCUS = { r = 1, g = 0.5, b = 0.25, atlasElementName = "Focus" },
    ENERGY = { r = 1, g = 1, b = 0, atlasElementName = "Energy" },
    RUNIC_POWER = { r = 0, g = 0.82, b = 1, atlasElementName = "RunicPower" },
}

local bar

local function AtlasExists(atlas)
    return atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

-- Look: the game's own texture for this power type if it has one, else a flat vivid color.
local function UpdateLook()
    local _, token, r, g, b = UnitPowerType(UNIT)
    local info = (PowerBarColor and token and PowerBarColor[token]) or (token and FALLBACK_COLORS[token])

    local atlas = info and (info.atlas or (info.atlasElementName and ATLAS_PREFIX .. info.atlasElementName))
    if AtlasExists(atlas) then
        bar:SetStatusBarTexture(atlas) -- same call the game's player frame uses
        bar:SetStatusBarColor(1, 1, 1) -- the atlas already has its colors
        return
    end

    bar:SetStatusBarTexture(FLAT_TEXTURE)
    if info then
        bar:SetStatusBarColor(info.r, info.g, info.b)
    elseif r then
        bar:SetStatusBarColor(r, g, b)
    else
        bar:SetStatusBarColor(0, 0, 1)
    end
end

local function UpdateValue()
    local current = UnitPower(UNIT)
    bar:SetMinMaxValues(0, UnitPowerMax(UNIT))
    bar:SetValue(current)
    bar.text:SetText(current) -- may be secret; the text displays it
end

function ns:UpdatePowerBar()
    if not bar or not bar:IsShown() then return end
    UpdateLook()
    UpdateValue()
end

function ns:CreatePowerBar()
    bar = CreateFrame("StatusBar", "AbilityBarPowerBar", ns.holder)
    bar:SetStatusBarTexture(FLAT_TEXTURE)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.75)

    -- The number sits on its own layer above the fill.
    local overlay = CreateFrame("Frame", nil, bar)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)
    bar.text = overlay:CreateFontString(nil, "OVERLAY")
    bar.text:SetPoint("CENTER", 0, 0)
    bar.text:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")

    bar:SetScript("OnShow", function()
        ns:UpdatePowerBar()
    end)
    bar:SetScript("OnEvent", function(_, event)
        if event == "UNIT_DISPLAYPOWER" then
            UpdateLook() -- e.g. a druid changing form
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

    -- Number sized to the bar; hidden if turned off or the bar is too thin to read.
    bar.text:SetFont(STANDARD_TEXT_FONT, math.max(7, math.min(16, layout.powerHeight - 1)), "OUTLINE")
    if layout.powerText and layout.powerHeight >= 8 then
        bar.text:Show()
    else
        bar.text:Hide()
    end

    if layout.powerBar then
        bar:Show()
        ns:UpdatePowerBar()
    else
        bar:Hide()
    end
end
