-- AbilityBarAddOnWow: Minimap
-- A round button on the minimap's edge, like other add-ons have.
-- Left-click: settings. Right-click: lock/unlock. Drag: move it around the minimap.
-- Also adds AbilityBar to the minimap's add-on menu (the "compartment"), if the game has one.

local _, ns = ...

local ICON = "Interface\\Icons\\Ability_Marksmanship"

local button

local function Position()
    local angle = math.rad(ns.db.minimap.angle or 200)
    local radius = (Minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    px, py = px / scale, py / scale
    ns.db.minimap.angle = math.deg(math.atan2(py - my, px - mx))
    Position()
end

local function OnClick(_, mouseButton)
    if mouseButton == "RightButton" then
        ns:SetLocked(not ns.db.layout.locked)
    else
        ns:ToggleOptions()
    end
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("AbilityBar")
    GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
    GameTooltip:AddLine(ns.db.layout.locked and "Right-click: unlock to set up" or "Right-click: lock", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

function ns:CreateMinimapButton()
    button = CreateFrame("Button", "AbilityBarMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("AnyUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetPoint("TOPLEFT", 7, -6)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    Position()
    if ns.db.minimap.hide then
        button:Hide()
    end
end

function ns:SetMinimapButtonShown(shown)
    ns.db.minimap.hide = not shown
    if button then
        if shown then button:Show() else button:Hide() end
    end
    ns:RefreshOptions()
    if not shown then
        ns.Print("Minimap button hidden. Type /abb to open settings, or /abb minimap to bring it back.")
    end
end

-- Called by the minimap's add-on menu (see AddonCompartmentFunc in the .toc).
function AbilityBarAddOnWow_OnAddonCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then
        ns:SetLocked(not ns.db.layout.locked)
    else
        ns:ToggleOptions()
    end
end
