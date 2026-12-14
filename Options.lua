-- AbilityBarAddOnWow: Options
-- The settings window (minimap button, /abb, or Settings > AddOns > AbilityBar).
-- Two columns: setup and behavior on the left, sizes on the right.
-- Changes made during combat are saved right away and applied when combat ends.

local _, ns = ...

local COLUMN = 300 -- column width
local GAP = 24 -- space between columns
local PADDING = 20
local WIDTH = PADDING * 2 + COLUMN * 2 + GAP

local window
local controls = { sliders = {}, toggles = {}, choices = {} }

local function Layout()
    return ns.db.layout
end

-- Applies a layout change; tells the player once if it has to wait for combat to end.
local function Apply()
    if not ns:ApplyLayout() and not window.warned then
        window.warned = true
        ns.Print("Changes will apply when combat ends.")
    end
end

-- A column places widgets top to bottom.
local function Column(x)
    return { x = x, y = -44 }
end

-- Widgets ------------------------------------------------------------------

local function Header(col, text)
    local label = window:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", col.x, col.y)
    label:SetText(text)
    col.y = col.y - 18
end

local function Hint(col, text, height)
    local hint = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", col.x, col.y)
    hint:SetWidth(COLUMN)
    hint:SetJustifyH("LEFT")
    hint:SetText(text)
    col.y = col.y - height
end

local function Button(text, width, onClick)
    local btn = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    btn:SetSize(width, 22)
    btn:SetText(text)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- A row of buttons where one is selected (side of the bar, which targets...).
local function Choice(col, key, options)
    local row = { buttons = {} }
    local width = math.floor((COLUMN - (#options - 1) * 4) / #options)
    for i, option in ipairs(options) do
        local btn = Button(option.text, width, function()
            Layout()[key] = option.value
            Apply()
            row:Refresh()
        end)
        btn:SetPoint("TOPLEFT", col.x + (i - 1) * (width + 4), col.y)
        btn.value = option.value
        row.buttons[i] = btn
    end
    function row:Refresh()
        for _, btn in ipairs(self.buttons) do
            if Layout()[key] == btn.value then
                btn:LockHighlight()
            else
                btn:UnlockHighlight()
            end
        end
    end
    table.insert(controls.choices, row)
    col.y = col.y - 30
end

-- On/off button for a true/false layout setting.
local function Toggle(col, label, key)
    local btn = Button("", COLUMN, function(self)
        Layout()[key] = not Layout()[key]
        Apply()
        self:Refresh()
        if key == "plateButtons" then
            ns:PlateButtonsHint()
        end
    end)
    btn:SetPoint("TOPLEFT", col.x, col.y)
    function btn:Refresh()
        self:SetText(label .. ": " .. (Layout()[key] and "|cff00ff00On|r" or "|cffff6060Off|r"))
    end
    table.insert(controls.toggles, btn)
    col.y = col.y - 26
end

-- Slider with a label and value. `percent` sliders store 0-1 but show 0-100.
local function Slider(col, label, key, min, max, percent)
    local text = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", col.x, col.y)
    text:SetText(label)

    local value = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", window, "TOPLEFT", col.x + COLUMN, col.y)

    local slider = CreateFrame("Slider", nil, window, "UISliderTemplate")
    slider:SetPoint("TOPLEFT", col.x, col.y - 14)
    slider:SetWidth(COLUMN)
    slider:SetHeight(16)
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end

    local function Show(v)
        value:SetText(percent and (v .. "%") or tostring(v))
    end

    slider:SetScript("OnValueChanged", function(self, v)
        v = math.floor(v + 0.5)
        Show(v)
        if self.updating then return end
        local stored = percent and (v / 100) or v
        if Layout()[key] ~= stored then
            Layout()[key] = stored
            Apply()
        end
    end)

    function slider:Refresh()
        local stored = Layout()[key]
        local v = percent and math.floor(stored * 100 + 0.5) or stored
        self.updating = true
        self:SetValue(v)
        self.updating = false
        Show(v)
    end
    table.insert(controls.sliders, slider)
    col.y = col.y - 38
end

-- Window -------------------------------------------------------------------

local function CreateWindow()
    window = CreateFrame("Frame", "AbilityBarOptionsFrame", UIParent, "BackdropTemplate")
    window:SetWidth(WIDTH)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    window:SetBackdropBorderColor(0.6, 0.6, 0.6)
    window:Hide()
    tinsert(UISpecialFrames, "AbilityBarOptionsFrame") -- Escape closes it

    local title = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("AbilityBar Settings")

    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    -- Left column: setup and behavior --------------------------------------
    local left = Column(PADDING)

    controls.lock = Button("", COLUMN, function()
        ns:SetLocked(not Layout().locked)
    end)
    controls.lock:SetPoint("TOPLEFT", left.x, left.y)
    left.y = left.y - 26
    Hint(left, "While unlocked: drag spells, macros or items onto the + slots, and drag the grey bar to move it. Shift-drag removes an ability.", 40)

    Header(left, "Buttons sit")
    Choice(left, "side", {
        { text = "Above", value = "TOP" },
        { text = "Below", value = "BOTTOM" },
        { text = "Left", value = "LEFT" },
        { text = "Right", value = "RIGHT" },
    })

    Header(left, "Show the bar for")
    Choice(left, "showOn", {
        { text = "Enemies", value = "hostile" },
        { text = "Any target", value = "any" },
    })

    left.y = left.y - 6
    Header(left, "Nameplate abilities")
    Toggle(left, "Abilities on enemy nameplates", "plateButtons")
    Hint(left, "A second set (e.g. Charge, Intercept) under every enemy's nameplate. Clicking one targets that enemy and uses it. Choose them while unlocked: + slots appear under the enemy bar.", 52)
    Header(left, "Position on the nameplate")
    Choice(left, "plateSide", {
        { text = "Over", value = "OVER" },
        { text = "Below", value = "BOTTOM" },
        { text = "Above", value = "TOP" },
        { text = "Left", value = "LEFT" },
        { text = "Right", value = "RIGHT" },
    })
    Hint(left, "Clicks only work where the buttons overlap the nameplate (they use its mouseover). \"Over\" is safest; with other sides, use a negative distance to overlap it.", 40)
    Slider(left, "How many", "plateCount", 1, 6)
    Slider(left, "Button size", "plateButtonSize", 14, 48)
    Slider(left, "Distance from the nameplate", "plateOffset", -40, 60)

    -- Right column: sizes and display ------------------------------------------
    local right = Column(PADDING + COLUMN + GAP)

    Header(right, "Size")
    Slider(right, "Button size", "buttonSize", 16, 80)
    Slider(right, "Space between buttons", "spacing", 0, 40)
    Slider(right, "Number of buttons", "numButtons", 1, ns.MAX_BUTTONS)
    Slider(right, "Opacity while on cooldown or unusable", "fadeAlpha", 0, 100, true)
    Slider(right, "Enemy bar width", "barWidth", 80, 600)
    Slider(right, "Enemy bar height", "barHeight", 8, 40)
    Slider(right, "Overall scale", "scale", 50, 200, true)

    right.y = right.y - 6
    Header(right, "Display")
    Toggle(right, "Ability tooltips while locked", "tooltips")
    Toggle(right, "Stance icon beside the buttons", "stanceIcon")
    Toggle(right, "Rage / energy / mana bar above the buttons", "powerBar")
    Toggle(right, "Amount shown inside the power bar", "powerText")
    Slider(right, "Power bar height (8+ shows the amount)", "powerHeight", 2, 24)

    local half = math.floor((COLUMN - 6) / 2)
    local reset = Button("Reset size & position", half, function()
        ns:ResetLayout()
    end)
    reset:SetPoint("TOPLEFT", right.x, right.y)
    local clear = Button("Remove all abilities", half, function()
        StaticPopup_Show("ABILITYBAR_CLEAR")
    end)
    clear:SetPoint("TOPLEFT", right.x + half + 6, right.y)
    right.y = right.y - 26

    controls.minimap = Button("", COLUMN, function()
        ns:SetMinimapButtonShown(ns.db.minimap.hide)
    end)
    controls.minimap:SetPoint("TOPLEFT", right.x, right.y)
    right.y = right.y - 26

    window:SetHeight(-math.min(left.y, right.y) + 12)
    window:SetScript("OnShow", function()
        window.warned = false
        ns:RefreshOptions()
    end)
end

StaticPopupDialogs["ABILITYBAR_CLEAR"] = {
    text = "Remove all abilities from AbilityBar for this spec (main bar and nameplate abilities)?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        ns:ClearAllSlots()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

function ns:RefreshOptions()
    if not window or not window:IsShown() then return end
    controls.lock:SetText(Layout().locked and "Unlock the bar (to set it up)" or "Lock the bar (done setting up)")
    for _, row in ipairs(controls.choices) do
        row:Refresh()
    end
    for _, toggle in ipairs(controls.toggles) do
        toggle:Refresh()
    end
    for _, slider in ipairs(controls.sliders) do
        slider:Refresh()
    end
    controls.minimap:SetText(ns.db.minimap.hide and "Show minimap button" or "Hide minimap button")
end

function ns:ToggleOptions()
    if not window then
        CreateWindow()
    end
    if window:IsShown() then
        window:Hide()
    else
        window:Show()
    end
end

function ns:ShowOptions()
    if not window then
        CreateWindow()
    end
    window:Show()
end

-- Entry in the game's Settings > AddOns list that opens the window.
function ns:RegisterSettingsCategory()
    local panel = CreateFrame("Frame")
    panel.name = "AbilityBar"

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("AbilityBar")

    local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    text:SetText("AbilityBar has its own settings window.")

    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(200, 24)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
    open:SetText("Open AbilityBar settings")
    open:SetScript("OnClick", function()
        ns:ShowOptions()
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
