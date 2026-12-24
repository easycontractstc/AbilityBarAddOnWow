-- AbilityBarAddOnWow: PlateButtons
-- A second, separate set of abilities (e.g. Charge, Intercept, interrupt macros) shown
-- beside your TARGET's nameplate. Switching target is two clicks in one spot: click an
-- enemy's nameplate (normal WoW targeting), then click an ability beside it. Your main bar
-- is unaffected.
--
-- Why two clicks: tested in game, this engine won't let an add-on switch your target to a
-- nameplate's enemy by any means (macros refuse "nameplate3", "[@nameplate3]" fails, a
-- "unit" attribute doesn't set mouseover, TargetUnit("nameplate3") from a secure button is
-- refused, hovering through a button doesn't set mouseover, click pass-through is a
-- protected function). Only the player's own click on a nameplate targets it.
--
-- How it works with WoW's combat rules:
--   * Blizzard draws each nameplate with a "unit frame", reused for different enemies.
--     Each unit frame gets a small group of our secure buttons (created out of combat).
--     The buttons are its children, so they follow it wherever the game moves it.
--   * The buttons run your spell or macro unchanged, on your current target. A secure
--     check (allowed in combat) cancels the click if you have no living enemy targeted.
--   * Groups can't be shown or hidden during combat, so the add-on makes every group except
--     your target's fully see-through instead (allowed in combat). Clicking the invisible
--     spot beside another nameplate would still use the ability on your current target.
--   * Unit frames the game creates mid-fight get buttons when combat ends.
--   * Nameplates the game hides from add-ons (some dungeons, PvP) get no buttons.

local _, ns = ...

local MAX_PLATE = 6
local GAP = 2
local TICK = 0.2

local groups = {} -- [nameplate unit frame] = group of buttons
local allButtons = {} -- every nameplate button (for clicks and display updates)
local setupRow -- + slots under the enemy bar while unlocked, to choose the abilities

-- Runs (securely) right before each click: only go ahead if a living enemy is targeted.
local PRE_CLICK = [=[
    if not SecureCmdOptionParse("[@target,harm,nodead] ok") then
        return false
    end
]=]

-- With /abb debug on: what a nameplate click saw, to track down problems.
local function DebugClick(self)
    if not ns.db.debug then return end
    local unit = self:GetParent():GetParent().unit
    local ok, text = pcall(function()
        return ("Nameplate click: beside %s = %s, your target = %s (same enemy: %s)"):format(
            tostring(unit), tostring(unit and UnitName(unit)), tostring(UnitName("target")),
            tostring(unit and UnitIsUnit(unit, "target")))
    end)
    ns.Debug(ok and text or "Nameplate click: (names hidden by the game)")
end

-- The button's macro: your spell or macro, unchanged. It acts on your current target.
local function ActionText(slot)
    if slot.kind == "spell" then
        return "/cast " .. slot.name
    elseif slot.kind == "item" then
        return "/use item:" .. slot.id
    elseif slot.kind == "macro" then
        local _, _, body = GetMacroInfo(slot.name)
        local lines = {}
        if body then
            for line in body:gmatch("[^\r\n]+") do
                if not line:match("^%s*#") then -- skip #showtooltip and similar
                    lines[#lines + 1] = line
                end
            end
        end
        return table.concat(lines, "\n")
    end
    return ""
end


local function UnitFrameOf(plate)
    if not plate or (plate.IsForbidden and plate:IsForbidden()) then return end
    local unitFrame = plate.UnitFrame
    if unitFrame and not (unitFrame.IsForbidden and unitFrame:IsForbidden()) then
        return unitFrame
    end
end

-- The enemy a group's nameplate shows, if it's your living, attackable target (else nil).
local function GroupEnemy(group)
    local unit = group:GetParent().unit
    if unit and UnitExists(unit) and UnitIsUnit(unit, "target")
        and UnitCanAttack("player", unit) and not UnitIsDead(unit) then
        return unit
    end
end

local function ChosenCount()
    local n = 0
    for i = 1, ns.db.layout.plateCount do
        if ns.plateSlots and ns.plateSlots[i] then n = n + 1 end
    end
    return n
end

-- Display -------------------------------------------------------------------------

local function OnEnter(self)
    if not ns.db.layout.tooltips then return end
    ns:ShowSlotTooltip(self, self.slot)
    GameTooltip:AddLine("Click: use it on your target.", 0.5, 0.8, 1)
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

-- See-through unless the nameplate shows your living enemy target; range/usability for it.
local function UpdateGroupDisplay(group)
    local enemy = GroupEnemy(group)
    group:SetAlpha(enemy and 1 or 0)
    if not enemy then return end
    for _, btn in ipairs(group.buttons) do
        if btn.slot then
            btn.unit = enemy -- range is checked against this enemy
            ns:UpdateButton(btn)
            ns:UpdateInterruptAlert(btn)
        end
    end
end

-- Groups (created and changed out of combat only) -------------------------------

local function CreateGroup(unitFrame)
    local group = CreateFrame("Frame", nil, unitFrame, "SecureHandlerStateTemplate")
    group:SetSize(1, 1)
    group.buttons = {}
    for i = 1, MAX_PLATE do
        local btn = CreateFrame("Button", nil, group, "SecureActionButtonTemplate")
        btn.isPlate = true
        ns:DecorateButton(btn)
        ns:AttachInterruptAlert(btn)
        btn:RegisterForClicks(ns:ClickMode())
        btn:SetAttribute("type", "macro")
        btn:SetScript("OnEnter", OnEnter)
        btn:SetScript("OnLeave", OnLeave)
        btn:SetScript("PostClick", DebugClick)
        SecureHandlerWrapScript(btn, "OnClick", group, PRE_CLICK)
        btn:Hide()
        group.buttons[i] = btn
        allButtons[#allButtons + 1] = btn
    end
    group:SetScript("OnShow", function(self)
        UpdateGroupCooldowns(self)
        UpdateGroupDisplay(self)
    end)
    groups[unitFrame] = group
    return group
end

-- Sets up one nameplate's buttons from the chosen abilities and settings. Out of combat.
local function ApplyGroup(group)
    local layout = ns.db.layout
    if not layout.plateButtons or ChosenCount() == 0 then
        group:Hide()
        return
    end

    -- Keep the buttons the same size whatever the nameplate's own scaling does.
    if group.SetIgnoreParentScale then
        group:SetIgnoreParentScale(true)
        group:SetScale(UIParent:GetEffectiveScale())
    end

    -- Only chosen abilities get a button, packed together in a row on the chosen side of
    -- the nameplate. Slot 1 is nearest the nameplate, so on the left the row runs right to left.
    local size = layout.plateButtonSize
    local filled = {}
    for i = 1, layout.plateCount do
        if ns.plateSlots[i] then
            filled[#filled + 1] = i
        end
    end
    -- Placed relative to the nameplate's health bar (the nameplate frame itself is much
    -- wider than the visible bar).
    local plate, offset, side = group:GetParent(), layout.plateOffset, layout.plateSide
    local bar = plate.HealthBarsContainer or plate.healthBar or plate
    group:ClearAllPoints()
    if side == "TOP" then
        group:SetPoint("BOTTOM", bar, "TOP", 0, offset)
    elseif side == "LEFT" then
        group:SetPoint("RIGHT", bar, "LEFT", -offset, 0)
    elseif side == "RIGHT" then
        group:SetPoint("LEFT", bar, "RIGHT", offset, 0)
    else -- BOTTOM
        group:SetPoint("TOP", bar, "BOTTOM", 0, -offset)
    end
    group:SetSize(#filled * size + (#filled - 1) * GAP, size)

    for n, btn in ipairs(group.buttons) do
        local index = filled[n]
        if index then
            local slot = ns.plateSlots[index]
            btn.slot = slot
            btn.slotIndex = index
            btn:SetAttribute("macrotext", ActionText(slot))
            btn:ClearAllPoints()
            btn:SetSize(size, size)
            if side == "LEFT" then
                btn:SetPoint("RIGHT", group, "RIGHT", -(n - 1) * (size + GAP), 0)
            else
                btn:SetPoint("LEFT", group, "LEFT", (n - 1) * (size + GAP), 0)
            end
            ns:StyleCountdown(btn, size)
            btn:Show()
        else
            btn.slot = nil
            btn:SetAttribute("macrotext", nil)
            btn:Hide()
        end
    end

    group:Show()
    UpdateGroupCooldowns(group)
    UpdateGroupDisplay(group)
end

-- Brings every nameplate's buttons up to date. Out of combat only.
local function RefreshAll()
    if not ns.plateSlots then return end -- not logged in yet
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            local unitFrame = UnitFrameOf(plate)
            if unitFrame and not groups[unitFrame] then
                CreateGroup(unitFrame)
            end
        end
    end
    for _, group in pairs(groups) do
        ApplyGroup(group)
    end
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
    local unitFrame = UnitFrameOf(C_NamePlate.GetNamePlateForUnit(token))
    if not unitFrame then return end

    local group = groups[unitFrame]
    if group then
        UpdateGroupDisplay(group) -- works in combat: just the see-through state
        return
    end
    if InCombatLockdown() then
        ns:RefreshPlateGroups() -- a new unit frame: gets buttons when combat ends
        return
    end
    ApplyGroup(CreateGroup(unitFrame))
end

-- Hints and troubleshooting ---------------------------------------------------------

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
            ns.Print(("  %d: %s %s -> %s"):format(i, slot.kind, slot.name or tostring(slot.id),
                (ActionText(slot):gsub("\n", " | "))))
        end
    end
    local plates = (C_NamePlate and C_NamePlate.GetNamePlates) and #C_NamePlate.GetNamePlates() or 0
    local made, shown = 0, 0
    for _, group in pairs(groups) do
        made = made + 1
        if group:IsVisible() and group:GetAlpha() > 0 then shown = shown + 1 end
    end
    ns.Print(("Nameplates on screen: %d. Button groups: %d made, %d showing."):format(plates, made, shown))

    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
    local unitFrame = UnitFrameOf(plate)
    if not unitFrame then
        ns.Print("Target's nameplate: none found (no target, nameplates off, or hidden from add-ons).")
        return
    end
    local group = groups[unitFrame]
    local state = "not made"
    if group then
        if not group:IsShown() then state = "made but hidden"
        elseif group:GetAlpha() == 0 then state = "see-through (not an attackable, living enemy?)"
        elseif group:IsVisible() then state = "showing"
        else state = "made, nameplate hidden" end
    end
    ns.Print(("Target's nameplate: unit %s (attribute %s), protected: %s, buttons: %s."):format(
        tostring(unitFrame.unit), tostring(unitFrame:GetAttribute("unit")), tostring((unitFrame:IsProtected())), state))

    -- Where things sit on screen (left, bottom, width, height in screen pixels), to check
    -- that the buttons really cover the health bar.
    local function Rect(label, region)
        if not region then return end
        local ok, left, bottom, width, height = pcall(region.GetRect, region)
        if ok and left then
            local s = region:GetEffectiveScale()
            ns.Print(("  %s: x %d, y %d, %d x %d"):format(label, left * s, bottom * s, width * s, height * s))
        end
    end
    Rect("nameplate frame", plate)
    Rect("health bar", unitFrame.HealthBarsContainer or unitFrame.healthBar)
    if group then
        Rect("buttons", group)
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
    setupRow.label:SetText("Nameplate abilities (shown beside your target's nameplate):")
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
            ns:ShowSlotTooltip(self, self.slot, "Drag a spell, macro or item here. It will show beside your target's nameplate.")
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
        elseif event == "PLAYER_TARGET_CHANGED" then
            -- Show the buttons beside the new target's nameplate right away.
            for _, group in pairs(groups) do
                if group:IsVisible() then
                    UpdateGroupDisplay(group)
                end
            end
            ns:UpdatePlateCooldowns()
        else
            ns:UpdatePlateCooldowns() -- cooldown events
        end
    end)
    for _, event in ipairs({
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_CREATED", "PLAYER_TARGET_CHANGED",
        "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "BAG_UPDATE_COOLDOWN",
    }) do
        ns.C.TryRegisterEvent(events, event)
    end

    -- See-through state, range, usability and fading for the nameplate buttons.
    local elapsed = 0
    events:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < TICK then return end
        elapsed = 0
        if not ns.db.layout.plateButtons then return end
        for _, group in pairs(groups) do
            if group:IsVisible() then
                UpdateGroupDisplay(group)
            end
        end
    end)
end
