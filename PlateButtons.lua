-- AbilityBarAddOnWow: PlateButtons
-- A second, separate set of abilities (e.g. Charge, Intercept, macros) shown under EVERY
-- enemy nameplate. Clicking one targets that enemy and uses the ability on it, so you can
-- switch targets mid-fight with one click. Your main bar is unaffected.
--
-- How this works with WoW's combat rules:
--   * Each nameplate frame gets its own small group of secure buttons, created out of
--     combat. Buttons are children of the nameplate, so they follow it and hide with it.
--   * Each button runs a macro: "/target nameplateN" + your ability. N is the unit name of
--     that nameplate. Out of combat the add-on refreshes this whenever a nameplate changes
--     mob, so it's always right.
--   * During combat the add-on can't change buttons, so it relies on nameplate frame N
--     keeping unit "nameplateN". If it ever sees that break, it says so once in chat.
--   * Whether a group shows is decided by the game ("is nameplateN a living enemy?"),
--     which keeps working in combat.
--   * Nameplates the game hides from add-ons (some dungeons, PvP) get no buttons.

local _, ns = ...

local MAX_PLATE = 6
local GAP = 2
local TICK = 0.2

local groups = {} -- [nameplate frame] = group of buttons
local allButtons = {} -- every nameplate button (for clicks and display updates)
local setupRow -- + slots under the enemy bar while unlocked, to choose the abilities
local warnedMismatch = false

-- Macro text for a slot on a given nameplate unit: target it, then use the ability.
local function MacroText(slot, token)
    local lines = { "/target " .. token }
    if slot.kind == "spell" then
        lines[2] = "/cast " .. slot.name
    elseif slot.kind == "item" then
        lines[2] = "/use item:" .. slot.id
    elseif slot.kind == "macro" then
        local _, _, body = GetMacroInfo(slot.name)
        if body then
            for line in body:gmatch("[^\r\n]+") do
                if not line:match("^%s*#") then -- skip #showtooltip and similar
                    lines[#lines + 1] = line
                end
            end
        end
    end
    return table.concat(lines, "\n")
end

-- The unit name a nameplate frame uses: "NamePlate7" -> "nameplate7".
local function TokenForPlate(plate, group)
    if group and group.token then return group.token end
    if plate.unitToken then return plate.unitToken end
    local name = plate.GetName and plate:GetName()
    local n = name and name:match("^NamePlate(%d+)$")
    return n and ("nameplate" .. n) or plate.namePlateUnitToken
end

local function IsUsablePlate(plate)
    return plate and not (plate.IsForbidden and plate:IsForbidden())
end

-- Display -------------------------------------------------------------------------

local function OnEnter(self)
    if not ns.db.layout.tooltips then return end
    ns:ShowSlotTooltip(self, self.slot)
    GameTooltip:AddLine("Click: target this enemy and use it.", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function OnLeave(self)
    if GameTooltip:GetOwner() == self then
        GameTooltip:Hide()
    end
end

-- Cooldowns are the same for every nameplate, so work them out once per ability.
local function UpdateGroupCooldowns(group, cache)
    for _, btn in ipairs(group.buttons) do
        if btn.slot then
            local info = cache and cache[btn.slotIndex]
            if not info then
                info = { ns:SlotCooldown(btn.slot) }
                if cache then cache[btn.slotIndex] = info end
            end
            ns:ShowCooldown(btn, info[1], info[2], info[3], info[4])
        end
    end
end

function ns:UpdatePlateCooldowns()
    if not ns.db.layout.plateButtons then return end
    local cache = {}
    for _, group in pairs(groups) do
        if group:IsVisible() then
            UpdateGroupCooldowns(group, cache)
        end
    end
end

-- Groups (created and changed out of combat only) -------------------------------

local function CreateGroup(plate)
    local group = CreateFrame("Frame", nil, plate, "SecureHandlerStateTemplate")
    group:SetSize(1, 1)
    group.buttons = {}
    for i = 1, MAX_PLATE do
        local btn = CreateFrame("Button", nil, group, "SecureActionButtonTemplate")
        btn.isPlate = true
        ns:DecorateButton(btn)
        btn:RegisterForClicks(ns:ClickMode())
        btn:SetScript("OnEnter", OnEnter)
        btn:SetScript("OnLeave", OnLeave)
        btn:Hide()
        group.buttons[i] = btn
        allButtons[#allButtons + 1] = btn
    end
    group:SetScript("OnShow", function(self)
        UpdateGroupCooldowns(self)
    end)
    groups[plate] = group
    return group
end

-- Sets up one nameplate's buttons for the unit it shows. Out of combat only.
local function ApplyGroup(group, token)
    local layout = ns.db.layout
    group.token = token

    if not layout.plateButtons or not token then
        RegisterStateDriver(group, "visibility", "hide")
        return
    end

    -- Keep the buttons the same size whatever the nameplate's own scaling does.
    if group.SetIgnoreParentScale then
        group:SetIgnoreParentScale(true)
        group:SetScale(UIParent:GetEffectiveScale())
    end

    -- Only filled slots get a button, packed together and centered under the nameplate.
    local size = layout.plateButtonSize
    local filled = {}
    for i = 1, layout.plateCount do
        if ns.plateSlots[i] then
            filled[#filled + 1] = i
        end
    end
    local width = math.max(1, #filled * size + math.max(#filled - 1, 0) * GAP)
    group:ClearAllPoints()
    group:SetPoint("TOP", group:GetParent(), "BOTTOM", 0, -layout.plateOffset)
    group:SetSize(width, size)

    for n, btn in ipairs(group.buttons) do
        local index = filled[n]
        if index then
            local slot = ns.plateSlots[index]
            btn.slot = slot
            btn.slotIndex = index
            btn.unit = token -- range is checked against this enemy
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", MacroText(slot, token))
            btn:ClearAllPoints()
            btn:SetSize(size, size)
            btn:SetPoint("LEFT", group, "LEFT", (n - 1) * (size + GAP), 0)
            ns:StyleCountdown(btn, size)
            btn:Show()
        else
            btn.slot = nil
            btn:SetAttribute("type", nil)
            btn:Hide()
        end
    end

    -- Shown only while that nameplate is a living enemy you can attack.
    RegisterStateDriver(group, "visibility", ("[@%s,harm,nodead] show; hide"):format(token))
end

-- Brings every nameplate's buttons up to date. Out of combat only.
local function RefreshAll()
    if not ns.plateSlots then return end -- not logged in yet
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            if IsUsablePlate(plate) and not groups[plate] then
                CreateGroup(plate)
            end
        end
    end
    for plate, group in pairs(groups) do
        ApplyGroup(group, TokenForPlate(plate, group))
    end
    ns:UpdatePlateCooldowns()
end

function ns:RefreshPlateGroups()
    ns:RunOutOfCombat("plates", RefreshAll)
end

function ns:UpdatePlateClickRegistration(mode)
    for _, btn in ipairs(allButtons) do
        btn:RegisterForClicks(mode)
    end
end

local function OnPlateAdded(token)
    if not ns.plateSlots then return end -- not logged in yet
    local plate = C_NamePlate.GetNamePlateForUnit(token)
    if not IsUsablePlate(plate) then return end
    local group = groups[plate]

    if InCombatLockdown() then
        if not group then
            ns:RefreshPlateGroups() -- new nameplate: gets buttons after combat
        elseif group.token ~= token then
            if not warnedMismatch then
                warnedMismatch = true
                ns.Print("A nameplate changed enemies in a way nameplate buttons can't follow during combat; they may target the wrong enemy until combat ends. Please report this.")
            end
            ns:RefreshPlateGroups()
        end
        return
    end

    ApplyGroup(group or CreateGroup(plate), token)
    UpdateGroupCooldowns(groups[plate])
end

local function ChosenCount()
    local n = 0
    for i = 1, ns.db.layout.plateCount do
        if ns.plateSlots and ns.plateSlots[i] then n = n + 1 end
    end
    return n
end

-- Called when the setting is switched on (and at login), to explain how to choose them.
function ns:PlateButtonsHint()
    if not ns.db.layout.plateButtons or ChosenCount() > 0 then return end
    if ns.db.layout.locked then
        ns.Print("Nameplate abilities are on, but none are chosen yet. Unlock the bar (right-click the minimap button): a second row of + slots labeled \"Nameplate abilities\" appears under the enemy bar. Drag abilities onto it, then lock.")
    else
        ns.Print("Nameplate abilities are on, but none are chosen yet. Drag abilities onto the second row of + slots labeled \"Nameplate abilities\" under the enemy bar, then lock.")
    end
end

-- /abb platestatus: what the add-on sees, to track down problems.
function ns:PlateStatus()
    local layout = ns.db.layout
    ns.Print(("Nameplate abilities: %s, %d of %d chosen."):format(layout.plateButtons and "on" or "off", ChosenCount(), layout.plateCount))
    for i = 1, layout.plateCount do
        local slot = ns.plateSlots and ns.plateSlots[i]
        if slot then
            ns.Print(("  %d: %s %s"):format(i, slot.kind, slot.name or tostring(slot.id)))
        end
    end
    local plates, forbidden = 0, 0
    if C_NamePlate and C_NamePlate.GetNamePlates then
        plates = #C_NamePlate.GetNamePlates()
        local withForbidden = C_NamePlate.GetNamePlates(true)
        forbidden = withForbidden and (#withForbidden - plates) or 0
    end
    local made, shown = 0, 0
    for _, group in pairs(groups) do
        made = made + 1
        if group:IsVisible() then shown = shown + 1 end
    end
    ns.Print(("Nameplates on screen: %d (hidden from add-ons: %d). Button groups: %d made, %d showing."):format(plates, forbidden, made, shown))
    local target = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
    if target then
        local group = groups[target]
        ns.Print(("Target's nameplate: %s, unit %s, buttons %s."):format(target:GetName() or "?", tostring(target.unitToken),
            group and (group:IsVisible() and "showing" or "made but hidden") or "not made"))
    else
        ns.Print("Target's nameplate: none found (no target, nameplates off, or hidden from add-ons).")
    end
end

-- Choosing the abilities: + slots under the enemy bar while unlocked -------------

function ns:ClearPlateSlots()
    for i = 1, MAX_PLATE do
        ns.plateSlots[i] = nil
    end
    ns:UpdatePlateSetup()
    ns:RefreshPlateGroups()
end

local function SetPlateSlot(index, slot)
    ns.plateSlots[index] = slot
    ns:UpdatePlateSetup()
    ns:RefreshPlateGroups()
end

local function SetupDrop(self)
    ns:DropInto(ns.plateSlots, self:GetID(), SetPlateSlot)
end

local function CreateSetupRow()
    setupRow = CreateFrame("Frame", "AbilityBarPlateSetup", ns.root)
    setupRow:SetSize(1, 1)
    setupRow.label = setupRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    setupRow.label:SetPoint("BOTTOMLEFT", setupRow, "TOPLEFT", 0, 3)
    setupRow.label:SetText("Nameplate abilities (click on an enemy's nameplate to target + use):")
    setupRow.buttons = {}

    for i = 1, MAX_PLATE do
        local btn = CreateFrame("Button", nil, setupRow)
        btn:SetID(i)
        ns:DecorateButton(btn)
        btn:RegisterForClicks("AnyUp")
        btn:RegisterForDrag("LeftButton")
        btn:SetScript("OnReceiveDrag", SetupDrop)
        btn:SetScript("OnClick", function(self)
            if GetCursorInfo() then SetupDrop(self) end
        end)
        btn:SetScript("OnDragStart", function(self)
            if InCombatLockdown() or not self.slot then return end
            local slot = self.slot
            SetPlateSlot(self:GetID(), nil)
            ns:PickupSlot(slot)
        end)
        btn:SetScript("OnEnter", function(self)
            ns:ShowSlotTooltip(self, self.slot, "Drag a spell, macro or item here. It will show on every enemy nameplate.")
            if self.slot then
                GameTooltip:AddLine("Drag off to remove.", 0.5, 0.8, 1)
            end
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", OnLeave)
        setupRow.buttons[i] = btn
    end
end

function ns:UpdatePlateSetup()
    if not setupRow or not setupRow:IsShown() then return end
    for i, btn in ipairs(setupRow.buttons) do
        btn.slot = ns.plateSlots[i]
        ns:UpdateCooldown(btn)
        ns:UpdateButton(btn)
    end
end

-- Placement of the setup row (called by the layout, out of combat).
function ns:LayoutPlateSetup(layout)
    local show = layout.plateButtons and not layout.locked
    if not show then
        setupRow:Hide()
        return
    end

    local size = math.max(24, layout.plateButtonSize) -- big enough to drop onto
    local count = layout.plateCount
    setupRow:ClearAllPoints()
    setupRow:SetSize(count * size + (count - 1) * GAP, size)
    -- On the side of the enemy bar away from the main buttons.
    if layout.side == "BOTTOM" then
        setupRow:SetPoint("BOTTOM", ns.root, "TOP", 0, 20)
    else
        setupRow:SetPoint("TOP", ns.root, "BOTTOM", 0, -20)
    end
    for i, btn in ipairs(setupRow.buttons) do
        btn:ClearAllPoints()
        btn:SetSize(size, size)
        btn:SetPoint("LEFT", setupRow, "LEFT", (i - 1) * (size + GAP), 0)
        ns:StyleCountdown(btn, size)
        if i <= count then btn:Show() else btn:Hide() end
    end
    setupRow:Show()
    ns:UpdatePlateSetup()
end

-- Startup ---------------------------------------------------------------------------

function ns:CreatePlateButtons()
    CreateSetupRow()

    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event, arg)
        if event == "NAME_PLATE_UNIT_ADDED" then
            if arg then OnPlateAdded(arg) end
        elseif event == "NAME_PLATE_CREATED" then
            ns:RefreshPlateGroups()
        else
            ns:UpdatePlateCooldowns() -- cooldown events
        end
    end)
    for _, event in ipairs({
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_CREATED",
        "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_COOLDOWN",
    }) do
        ns.C.TryRegisterEvent(events, event)
    end

    -- Range, usability and fading for the visible nameplate buttons.
    local elapsed = 0
    events:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < TICK then return end
        elapsed = 0
        if not ns.db.layout.plateButtons then return end
        for _, btn in ipairs(allButtons) do
            if btn.slot and btn:IsVisible() then
                ns:UpdateButton(btn)
            end
        end
    end)
end
