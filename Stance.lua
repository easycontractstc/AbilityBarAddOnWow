-- AbilityBarAddOnWow: Stance
-- A small icon at the left end of the main button row showing your current stance
-- (warrior), form (druid) or similar, with its name underneath. It is attached to the
-- button holder, so it moves with the buttons. Display-only: updates freely in combat.
-- Hidden for characters with no stances/forms, or when none is active.

local _, ns = ...

local GAP = 4

local frame

-- Icon and name of the active stance/form, or nil.
local function ActiveForm()
    local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i = 1, count do
        local texture, isActive, _, spellID = GetShapeshiftFormInfo(i)
        if isActive then
            local name = spellID and ns.C.GetSpellInfo(spellID)
            return texture, name
        end
    end
end

function ns:UpdateStanceIcon()
    if not frame then return end
    if not ns.db.layout.stanceIcon then
        frame:Hide()
        return
    end
    local texture, name = ActiveForm()
    if not texture then
        frame:Hide()
        return
    end
    frame.icon:SetTexture(texture)
    -- "Defensive Stance" -> "Defensive": short enough to fit under the icon.
    frame.label:SetText(name and (name:match("^(%S+) Stance$") or name) or "")
    frame:Show()
end

function ns:CreateStanceIcon()
    frame = CreateFrame("Frame", "AbilityBarStanceIcon", ns.holder)

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.8)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetAllPoints()
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    frame.label = frame:CreateFontString(nil, "OVERLAY")
    frame.label:SetPoint("TOP", frame, "BOTTOM", 0, -1)

    frame:SetScript("OnEvent", function()
        ns:UpdateStanceIcon()
    end)
    for _, event in ipairs({ "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_ENTERING_WORLD" }) do
        ns.C.TryRegisterEvent(frame, event)
    end
    frame:Hide()
end

-- Placement: just left of the button row, a bit smaller than a button. Called by the layout.
function ns:LayoutStanceIcon(layout)
    local size = math.max(12, math.floor(layout.buttonSize * 0.75))
    frame:ClearAllPoints()
    frame:SetSize(size, size)
    frame:SetPoint("RIGHT", ns.LeftEdgeFrame and ns:LeftEdgeFrame() or ns.holder, "LEFT", -GAP, 0)
    frame.label:SetFont(STANDARD_TEXT_FONT, math.max(8, math.floor(size * 0.32)), "OUTLINE")
    ns:UpdateStanceIcon()
end
