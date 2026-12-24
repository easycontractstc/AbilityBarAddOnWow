-- AbilityBarAddOnWow: Options
-- The settings window (minimap button, /abb, or Settings > AddOns > AbilityBar), in tabs:
--   General    - lock/unlock, where the buttons sit, which targets show the bar
--   Appearance - sizes, opacity, power bar, stance icon, tooltips
--   Priority   - order of your main-bar abilities and the "next ability" glow
--   Nameplate  - the second ability set beside your target's nameplate
-- Changes made during combat are saved right away and applied when combat ends.

local _, ns = ...

local COLUMN = 300 -- column width
local GAP = 24 -- space between columns
local PADDING = 20
local WIDTH = PADDING * 2 + COLUMN * 2 + GAP
local TOP = -76 -- where tab content starts (below the title and tab buttons)
local TAB_COUNT = 5

local window
local controls = { sliders = {}, toggles = {}, choices = {}, refreshers = {} }
local tabs = {}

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

-- A column places widgets top to bottom inside a tab page.
local function Column(page, x)
    return { page = page, x = x, y = TOP }
end

-- Widgets ------------------------------------------------------------------

local function Header(col, text)
    local label = col.page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", col.x, col.y)
    label:SetText(text)
    col.y = col.y - 18
end

local function Hint(col, text, height)
    local hint = col.page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", col.x, col.y)
    hint:SetWidth(COLUMN)
    hint:SetJustifyH("LEFT")
    hint:SetText(text)
    col.y = col.y - height
end

local function Button(parent, text, width, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(width, 22)
    btn:SetText(text)
    btn:SetScript("OnClick", onClick)
    return btn
end

local function ColumnButton(col, text, width, onClick)
    local btn = Button(col.page, text, width or COLUMN, onClick)
    btn:SetPoint("TOPLEFT", col.x, col.y)
    col.y = col.y - 26
    return btn
end

-- A row of buttons where one is selected (side of the bar, which targets...).
local function Choice(col, key, options)
    local row = { buttons = {} }
    local width = math.floor((COLUMN - (#options - 1) * 4) / #options)
    for i, option in ipairs(options) do
        local btn = Button(col.page, option.text, width, function()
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
local function Toggle(col, label, key, onChange)
    local btn = Button(col.page, "", COLUMN, function(self)
        Layout()[key] = not Layout()[key]
        Apply()
        self:Refresh()
        if onChange then onChange() end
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
    local text = col.page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", col.x, col.y)
    text:SetText(label)

    local value = col.page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", col.page, "TOPLEFT", col.x + COLUMN, col.y)

    local slider = CreateFrame("Slider", nil, col.page, "UISliderTemplate")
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

-- Tabs -----------------------------------------------------------------------

local function SelectTab(index)
    for i, tab in ipairs(tabs) do
        if i == index then
            tab.page:Show()
            tab.button:LockHighlight()
        else
            tab.page:Hide()
            tab.button:UnlockHighlight()
        end
    end
    window.selectedTab = index
end

local function AddTab(name)
    local index = #tabs + 1
    local page = CreateFrame("Frame", nil, window)
    page:SetAllPoints()
    page:Hide()

    local width = math.floor((WIDTH - 2 * PADDING - (TAB_COUNT - 1) * 4) / TAB_COUNT)
    local button = Button(window, name, width, function()
        SelectTab(index)
    end)
    button:SetPoint("TOPLEFT", PADDING + (index - 1) * (width + 4), -40)

    tabs[index] = { page = page, button = button }
    return page
end

-- Tab pages --------------------------------------------------------------------

local function BuildGeneral(page)
    local left = Column(page, PADDING)
    controls.lock = ColumnButton(left, "", nil, function()
        ns:SetLocked(not Layout().locked)
    end)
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
    Slider(left, "Keep the bar after a kill (seconds)", "lingerTime", 0, 15)
    Toggle(left, "Also show for the pre-selected (soft) enemy", "softTarget")

    local right = Column(page, PADDING + COLUMN + GAP)
    Header(right, "Bar")
    local half = math.floor((COLUMN - 6) / 2)
    local reset = Button(page, "Reset size & position", half, function()
        ns:ResetLayout()
    end)
    reset:SetPoint("TOPLEFT", right.x, right.y)
    local clear = Button(page, "Remove all abilities", half, function()
        StaticPopup_Show("ABILITYBAR_CLEAR")
    end)
    clear:SetPoint("TOPLEFT", right.x + half + 6, right.y)
    right.y = right.y - 26

    controls.minimap = ColumnButton(right, "", nil, function()
        ns:SetMinimapButtonShown(ns.db.minimap.hide)
    end)

    -- Stance visuals are display-only: apply at once, even in combat.
    local function StanceChanged() ns:UpdateStanceIcon() end
    right.y = right.y - 6
    Header(right, "Stance colors")
    Toggle(right, "Stance icon beside the buttons", "stanceIcon", StanceChanged)
    Toggle(right, "Enemy bar frame in stance color", "stanceFrame", StanceChanged)
    Toggle(right, "Power bar outline in stance color", "stancePowerBorder", StanceChanged)
    Toggle(right, "Always-on stance indicator", "stanceIndicator", StanceChanged)
    Slider(right, "Indicator size", "stanceIndicatorSize", 16, 80)
    Hint(right, "Battle yellow, Defensive blue, Berserker red. The indicator stays on screen even when the bar is hidden; unlock the bar to drag it.", 40)
    return math.min(left.y, right.y)
end

local function BuildAppearance(page)
    local left = Column(page, PADDING)
    Header(left, "Buttons")
    Slider(left, "Button size", "buttonSize", 16, 80)
    Slider(left, "Space between buttons", "spacing", 0, 40)
    Slider(left, "Number of buttons (this template)", "numButtons", 1, ns.MAX_BUTTONS)
    Slider(left, "Buttons per row / column (this template)", "perLine", 1, ns.MAX_BUTTONS)
    Header(left, "Arrange buttons in (this template)")
    Choice(left, "orientation", {
        { text = "Rows", value = "HORIZONTAL" },
        { text = "Columns", value = "VERTICAL" },
    })
    Slider(left, "Opacity while on cooldown or unusable", "fadeAlpha", 0, 100, true)
    Toggle(left, "Cooldown icons fade back in gradually", "cooldownFadeIn")
    Toggle(left, "Countdown on procs (Overpower, Revenge...)", "procTimer")
    Toggle(left, "Hide abilities while on cooldown", "hideOnCooldown")
    Toggle(left, "Ability tooltips while locked", "tooltips")

    local right = Column(page, PADDING + COLUMN + GAP)
    Header(right, "Enemy bar")
    Slider(right, "Enemy bar width", "barWidth", 80, 600)
    Slider(right, "Enemy bar height", "barHeight", 8, 40)
    Slider(right, "Overall scale", "scale", 50, 200, true)
    right.y = right.y - 6
    Header(right, "Power bar")
    Toggle(right, "Rage / energy / mana bar above the buttons", "powerBar")
    Toggle(right, "Amount shown inside the power bar", "powerText")
    Slider(right, "Power bar height (8+ shows the amount)", "powerHeight", 2, 24)
    return math.min(left.y, right.y)
end

local function BuildPriority(page)
    -- The list spans the full width (each row has a name, "Only if missing", Up and Down).
    local top = Column(page, PADDING)
    local fullWidth = WIDTH - 2 * PADDING

    -- Template picker: edit any template's priority and per-ability switches without
    -- switching the bar to it. Starts on (and follows) the active template.
    Header(top, "Template")
    local picker = { buttons = {} }
    local MAX_SHOWN = ns.MAX_TEMPLATES
    local pickWidth = math.floor((fullWidth - (MAX_SHOWN - 1) * 4) / MAX_SHOWN)
    for n = 1, MAX_SHOWN do
        local btn = Button(page, "", pickWidth, function()
            local _, active = ns:Templates()
            picker.list:SetTemplate(n ~= active and n or nil)
            picker:Refresh()
        end)
        btn:SetPoint("TOPLEFT", top.x + (n - 1) * (pickWidth + 4), top.y)
        picker.buttons[n] = btn
    end
    top.y = top.y - 28
    function picker:Refresh()
        if not ns.slots then return end -- not logged in yet
        local templates, active = ns:Templates()
        local shown = (self.list.selected and templates[self.list.selected]) and self.list.selected or active
        for n, btn in ipairs(self.buttons) do
            local template = templates[n]
            if template then
                btn:SetText(template.name .. (n == active and " |cff00ff00(active)|r" or ""))
                if n == shown then btn:LockHighlight() else btn:UnlockHighlight() end
                btn:Show()
            else
                btn:Hide()
            end
        end
    end

    Header(top, "Glow priority (top = most important; separate from the bar order)")
    local list = ns:CreatePriorityList(page, top.x, top.y, fullWidth)
    picker.list = list
    table.insert(controls.refreshers, list)
    table.insert(controls.refreshers, picker)
    local below = top.y - list:GetHeight() - 10

    local left = Column(page, PADDING)
    left.y = below
    Header(left, "Next-ability glow")
    Toggle(left, "Glow on the highest-priority ready ability", "highlight")
    Toggle(left, "Out of range counts as not ready", "highlightRange")
    Toggle(left, "Wait for rage (don't skip to cheaper abilities)", "highlightWaitPower")
    Toggle(left, "Hold glow while queued (Heroic Strike, Cleave)", "queuedGlow")
    Toggle(left, "Red glow on ready interrupts during enemy casts", "interruptAlert")

    local right = Column(page, PADDING + COLUMN + GAP)
    right.y = below
    Hint(right, "Glow: the first ability in your list that is off cooldown and usable glows gold. \"Only if missing\": counts only while your debuff from it (e.g. Rend) isn't on the target (/abb auras). \"Pop-in\": invisible until usable (Overpower, Revenge, Execute). \"Any stance\": for stance-dance macros; never greyed for the stance, glows on the real trigger (Overpower after a dodge, Revenge after a block/dodge/parry, Execute below 20%).\n\nPick a template above to edit its own priority and switches without switching to it. This order only decides the glow; it can change even in combat. Where buttons sit is separate: rearrange them by dragging on the bar while it's unlocked (out of combat).", 185)
    return math.min(left.y, right.y)
end

local function BuildNameplate(page)
    local left = Column(page, PADDING)
    Header(left, "Nameplate abilities")
    Toggle(left, "Abilities beside your target's nameplate", "plateButtons", function()
        ns:PlateButtonsHint()
    end)
    Hint(left, "A second set (e.g. Charge, Intercept, interrupts). To switch target: click an enemy's nameplate, then the ability beside it. Choose them while unlocked: + slots appear under the enemy bar.", 52)
    Header(left, "Position on the nameplate")
    Choice(left, "plateSide", {
        { text = "Right", value = "RIGHT" },
        { text = "Left", value = "LEFT" },
        { text = "Below", value = "BOTTOM" },
        { text = "Above", value = "TOP" },
    })

    local right = Column(page, PADDING + COLUMN + GAP)
    Header(right, "Size")
    Slider(right, "How many", "plateCount", 1, 6)
    Slider(right, "Button size", "plateButtonSize", 14, 48)
    Slider(right, "Distance from the nameplate", "plateOffset", -40, 60)
    return math.min(left.y, right.y)
end

local function BuildTemplates(page)
    local left = Column(page, PADDING)
    Header(left, "Bar templates (for this spec)")
    Hint(left, "Each template has its own main-bar abilities, order and per-ability switches. Switch in game with the small tab above the left end of the bar: left-click next, right-click previous. It works in combat. Nameplate abilities are shared by all templates.", 64)

    local rows = {}
    for n = 1, 5 do
        local y = left.y
        local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
        box:SetSize(150, 20)
        box:SetPoint("TOPLEFT", left.x + 6, y)
        box:SetAutoFocus(false)
        box:SetMaxLetters(24)
        box:SetScript("OnEnterPressed", function(self)
            ns:RenameTemplate(n, self:GetText())
            self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            ns:RefreshOptions()
        end)
        box:SetScript("OnEditFocusLost", function(self)
            ns:RenameTemplate(n, self:GetText())
        end)

        local use = Button(page, "Use", 64, function()
            ns:UseTemplate(n)
        end)
        use:SetPoint("TOPLEFT", left.x + 164, y + 1)

        local delete = Button(page, "Delete", 64, function()
            local templates = ns:Templates()
            if templates[n] then
                StaticPopup_Show("ABILITYBAR_DELETE_TEMPLATE", templates[n].name, nil, n)
            end
        end)
        delete:SetPoint("TOPLEFT", left.x + 232, y + 1)

        rows[n] = { box = box, use = use, delete = delete }
        left.y = left.y - 26
    end

    left.y = left.y - 6
    ColumnButton(left, "New template (copy of the current one)", nil, function()
        ns:NewTemplate(true)
    end)
    ColumnButton(left, "New template (empty)", nil, function()
        ns:NewTemplate(false)
    end)

    table.insert(controls.refreshers, {
        Refresh = function()
            local templates, active = ns:Templates()
            for n, row in ipairs(rows) do
                local template = templates[n]
                if template then
                    if not row.box:HasFocus() then
                        row.box:SetText(template.name)
                    end
                    row.use:SetText(n == active and "Active" or "Use")
                    row.use:SetEnabled(n ~= active)
                    row.delete:SetEnabled(#templates > 1)
                    row.box:Show(); row.use:Show(); row.delete:Show()
                else
                    row.box:Hide(); row.use:Hide(); row.delete:Hide()
                end
            end
        end,
    })
    return left.y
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

    local lowest = 0
    for _, build in ipairs({
        { "General", BuildGeneral },
        { "Appearance", BuildAppearance },
        { "Priority", BuildPriority },
        { "Nameplate", BuildNameplate },
        { "Templates", BuildTemplates },
    }) do
        lowest = math.min(lowest, build[2](AddTab(build[1])))
    end

    window:SetHeight(-lowest + 12)
    window:SetScript("OnShow", function()
        window.warned = false
        ns:RefreshOptions()
    end)
    SelectTab(1)
end

StaticPopupDialogs["ABILITYBAR_DELETE_TEMPLATE"] = {
    text = "Delete the bar template \"%s\"?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, index)
        ns:DeleteTemplate(index)
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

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
    for _, refresher in ipairs(controls.refreshers) do
        refresher:Refresh()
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
