-- AbilityBarAddOnWow: Options
-- The settings window (minimap button, /abb, or Settings > AddOns > AbilityBar).
-- Changes made during combat are saved right away and applied when combat ends.

local _, ns = ...

local WIDTH = 360
local PADDING = 20

local window
local controls = {}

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

-- Widgets ------------------------------------------------------------------

local function Header(parent, text, y)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", PADDING, y)
    label:SetText(text)
    return label
end

local function Button(parent, text, width, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, 22)
    btn:SetText(text)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- A row of buttons where one is selected (side of the bar, which targets...).
local function Choice(parent, y, key, options)
    local row = { buttons = {} }
    local width = math.floor((WIDTH - 2 * PADDING - (#options - 1) * 4) / #options)
    for i, option in ipairs(options) do
        local btn = Button(parent, option.text, width, function()
            Layout()[key] = option.value
            Apply()
            row:Refresh()
        end)
        btn:SetPoint("TOPLEFT", PADDING + (i - 1) * (width + 4), y)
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
    return row
end

-- Slider with a label and value. `percent` sliders store 0-1 but show 0-100.
local function Slider(parent, y, label, key, min, max, percent)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", PADDING, y)
    text:SetText(label)

    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", -PADDING, y)

    local slider = CreateFrame("Slider", nil, parent, "UISliderTemplate")
    slider:SetPoint("TOPLEFT", PADDING, y - 14)
    slider:SetPoint("TOPRIGHT", -PADDING, y - 14)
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
    return slider
end

-- Window -------------------------------------------------------------------

local function CreateWindow()
    window = CreateFrame("Frame", "AbilityBarOptionsFrame", UIParent, "BackdropTemplate")
    window:SetSize(WIDTH, 560)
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

    local y = -44

    -- Lock / unlock
    controls.lock = Button(window, "", WIDTH - 2 * PADDING, function()
        ns:SetLocked(not Layout().locked)
    end)
    controls.lock:SetPoint("TOPLEFT", PADDING, y)
    y = y - 26

    local hint = window:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", PADDING, y)
    hint:SetPoint("TOPRIGHT", -PADDING, y)
    hint:SetJustifyH("LEFT")
    hint:SetText("While unlocked: drag spells, macros or items onto the + slots, and drag the grey bar to move it. Shift-drag removes an ability.")
    y = y - 40

    Header(window, "Buttons sit", y)
    y = y - 18
    controls.side = Choice(window, y, "side", {
        { text = "Above", value = "TOP" },
        { text = "Below", value = "BOTTOM" },
        { text = "Left", value = "LEFT" },
        { text = "Right", value = "RIGHT" },
    })
    y = y - 32

    Header(window, "Show the bar for", y)
    y = y - 18
    controls.showOn = Choice(window, y, "showOn", {
        { text = "Enemies", value = "hostile" },
        { text = "Any target", value = "any" },
    })
    y = y - 36

    Header(window, "Size", y)
    y = y - 20
    controls.sliders = {}
    for _, s in ipairs({
        { "Button size", "buttonSize", 16, 80 },
        { "Space between buttons", "spacing", 0, 40 },
        { "Number of buttons", "numButtons", 1, ns.MAX_BUTTONS },
        { "Opacity while on cooldown or unusable", "fadeAlpha", 0, 100, true },
        { "Enemy bar width", "barWidth", 80, 600 },
        { "Enemy bar height", "barHeight", 8, 40 },
        { "Overall scale", "scale", 50, 200, true },
    }) do
        table.insert(controls.sliders, Slider(window, y, s[1], s[2], s[3], s[4], s[5]))
        y = y - 38
    end

    y = y - 4
    local half = math.floor((WIDTH - 2 * PADDING - 6) / 2)
    local reset = Button(window, "Reset size & position", half, function()
        ns:ResetLayout()
    end)
    reset:SetPoint("TOPLEFT", PADDING, y)
    local clear = Button(window, "Remove all abilities", half, function()
        StaticPopup_Show("ABILITYBAR_CLEAR")
    end)
    clear:SetPoint("TOPRIGHT", -PADDING, y)
    y = y - 26

    controls.minimap = Button(window, "", WIDTH - 2 * PADDING, function()
        ns:SetMinimapButtonShown(ns.db.minimap.hide)
    end)
    controls.minimap:SetPoint("TOPLEFT", PADDING, y)
    y = y - 34

    window:SetHeight(-y)
    window:SetScript("OnShow", function()
        window.warned = false
        ns:RefreshOptions()
    end)
end

StaticPopupDialogs["ABILITYBAR_CLEAR"] = {
    text = "Remove all abilities from AbilityBar for this spec?",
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
    controls.side:Refresh()
    controls.showOn:Refresh()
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
