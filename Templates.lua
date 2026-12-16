-- AbilityBarAddOnWow: Templates
-- Bar templates (PvE, Dungeon, PvP...): each holds its own main-bar abilities, order,
-- glow priority, per-ability switches and bar shape (number of buttons, buttons per
-- row/column, rows or columns). A small tab button on the bar switches between them, even in
-- combat. Nameplate abilities are shared by all templates.
--
-- How switching works with WoW's combat rules:
--   * Normal add-on code can't change what a button casts during combat, but a secure
--     script started by a click on a secure button can (bar paging works this way).
--   * Out of combat the add-on stores every template's abilities on the tab button as
--     attributes ("t2-5-type" = "spell", "t2-5-value" = "Revenge"...).
--   * Clicking the tab runs a secure script that copies the next template's abilities onto
--     the main buttons, shows or hides slots and re-arranges the grid for that template's
--     shape (secure scripts may move and resize secure frames in combat). Left-click = next, right-click =
--     previous.
--   * The rest of the add-on (icons, cooldowns, glow, settings) follows when the tab's
--     "active" attribute changes.

local _, ns = ...

local MAX_TEMPLATES = 5
ns.MAX_TEMPLATES = MAX_TEMPLATES
local TAB_NAME = "AbilityBarTemplateTab"

local tab

local SWITCH_SCRIPT = [=[
    local count = self:GetAttribute("count") or 1
    if count < 2 then return end
    local active = self:GetAttribute("active") or 1
    if button == "RightButton" then active = active - 1 else active = active + 1 end
    if active > count then active = 1 elseif active < 1 then active = count end
    local locked = self:GetAttribute("locked")
    local prefix = "t" .. active .. "-"

    -- The template's grid (same arithmetic as Layout.lua, without math.*).
    local num = self:GetAttribute(prefix .. "num") or 1
    local per = self:GetAttribute(prefix .. "perline") or num
    if per > num then per = num end
    if per < 1 then per = 1 end
    local lines = (num + per - 1 - ((num + per - 1) % per)) / per
    local vertical = self:GetAttribute(prefix .. "vertical")
    local cols, rows = per, lines
    if vertical then cols, rows = lines, per end
    local size = self:GetAttribute("size") or 36
    local gap = self:GetAttribute("gap") or 4
    local holder = self:GetFrameRef("holder")
    holder:SetWidth(cols * size + (cols - 1) * gap)
    holder:SetHeight(rows * size + (rows - 1) * gap)

    for i = 1, ]=] .. ns.MAX_BUTTONS .. [=[ do
        local b = self:GetFrameRef("b" .. i)
        if b then
            local pos = (i - 1) % per
            local line = (i - 1 - pos) / per
            local col, row = pos, line
            if vertical then col, row = line, pos end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", holder, "TOPLEFT", col * (size + gap), -row * (size + gap))
            local kind = self:GetAttribute("t" .. active .. "-" .. i .. "-type")
            local value = self:GetAttribute("t" .. active .. "-" .. i .. "-value")
            b:SetAttribute("type", kind)
            b:SetAttribute("spell", kind == "spell" and value or nil)
            b:SetAttribute("macro", kind == "macro" and value or nil)
            b:SetAttribute("item", kind == "item" and value or nil)
            if i <= num and (kind or not locked) then b:Show() else b:Hide() end
        end
    end
    self:SetAttribute("active", active)
]=]

-- What a slot casts, as the (type, value) the secure buttons use.
local function SlotAction(slot)
    if not slot then return nil, nil end
    if slot.kind == "spell" then
        return "spell", slot.name or slot.id
    elseif slot.kind == "macro" then
        return "macro", slot.name
    elseif slot.kind == "item" then
        return "item", "item:" .. slot.id
    end
end

-- Bar shape per template ---------------------------------------------------------------
-- The settings window and commands edit ns.db.layout as before; the active template's shape
-- is copied into it when a template becomes active, and copied back on every layout.

local SHAPE_KEYS = { "numButtons", "perLine", "orientation" }

-- A template's shape (templates from before this get the current settings).
function ns:TemplateShape(template)
    if not template.shape then
        local layout = ns.db.layout
        template.shape = {}
        for _, key in ipairs(SHAPE_KEYS) do template.shape[key] = layout[key] end
    end
    return template.shape
end

-- Active template -> settings (on switching templates).
function ns:LoadTemplateShape()
    local rec = ns.SpecRecord()
    local shape = ns:TemplateShape(rec.templates[rec.active])
    for _, key in ipairs(SHAPE_KEYS) do ns.db.layout[key] = shape[key] end
end

-- Settings -> active template (on every layout).
function ns:SaveTemplateShape()
    local rec = ns.SpecRecord()
    local shape = ns:TemplateShape(rec.templates[rec.active])
    for _, key in ipairs(SHAPE_KEYS) do shape[key] = ns.db.layout[key] end
end

local function ShortName(name)
    name = name or "?"
    return #name > 7 and (name:sub(1, 6) .. ".") or name
end

-- Keeping the add-on in step ----------------------------------------------------------

-- Writes every template onto the tab button for the secure switch. Out of combat only
-- (called by the layout).
function ns:SyncTemplates(layout)
    if not tab then return end
    local rec = ns.SpecRecord()
    tab:SetAttribute("count", #rec.templates)
    tab:SetAttribute("locked", layout.locked and true or false)
    tab:SetAttribute("size", layout.buttonSize)
    tab:SetAttribute("gap", layout.spacing)
    for n = 1, MAX_TEMPLATES do
        local template = rec.templates[n]
        local shape = template and ns:TemplateShape(template)
        tab:SetAttribute("t" .. n .. "-num", shape and shape.numButtons)
        tab:SetAttribute("t" .. n .. "-perline", shape and shape.perLine)
        tab:SetAttribute("t" .. n .. "-vertical", (shape and shape.orientation == "VERTICAL") or nil)
        for i = 1, ns.MAX_BUTTONS do
            local kind, value = SlotAction(template and template.slots[i])
            tab:SetAttribute("t" .. n .. "-" .. i .. "-type", kind)
            tab:SetAttribute("t" .. n .. "-" .. i .. "-value", value)
        end
    end
    tab.syncing = true
    tab:SetAttribute("active", rec.active)
    tab.syncing = false

    tab.label:SetText(ShortName(rec.templates[rec.active].name))
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMRIGHT", ns.holder, "TOPLEFT", -4, 2)
    if #rec.templates > 1 then tab:Show() else tab:Hide() end
end

-- The secure switch changed the active template: follow it.
local function OnSwitched(active)
    local rec = ns.SpecRecord()
    if not rec.templates[active] or active == rec.active then return end
    rec.active = active
    ns.slots = rec.templates[active].slots
    ns:LoadTemplateShape() -- the secure script already arranged the buttons
    ns:PriorityChanged() -- each template has its own priority order
    for i, btn in ipairs(ns.buttons) do
        btn.slot = ns.slots[i]
    end
    tab.label:SetText(ShortName(rec.templates[active].name))
    ns:UpdateCooldowns()
    ns:UpdateButtons()
    ns:RefreshOptions()
    if not InCombatLockdown() then
        ns:ApplyLayout()
    end
end

-- Template actions (settings window; out of combat) ------------------------------------

local function OutOfCombat()
    if InCombatLockdown() then
        ns.Print("Templates can't be edited during combat (switching with the tab button works).")
        return false
    end
    return true
end

function ns:Templates()
    local rec = ns.SpecRecord()
    return rec.templates, rec.active, MAX_TEMPLATES
end

function ns:UseTemplate(n)
    if not OutOfCombat() then return end
    local rec = ns.SpecRecord()
    if not rec.templates[n] then return end
    rec.active = n
    ns:RefreshSlots()
end

function ns:NewTemplate(copyActive)
    if not OutOfCombat() then return end
    local rec = ns.SpecRecord()
    if #rec.templates >= MAX_TEMPLATES then
        ns.Print(("You can have up to %d templates."):format(MAX_TEMPLATES))
        return
    end
    local source = rec.templates[rec.active]
    local slots = copyActive and ns.DeepCopy(source.slots) or {}
    local priority = copyActive and ns.DeepCopy(source.priority) or nil
    local shape = ns.DeepCopy(ns:TemplateShape(source)) -- start with the current shape
    table.insert(rec.templates, { name = "Template " .. (#rec.templates + 1), slots = slots,
        priority = priority, shape = shape })
    rec.active = #rec.templates
    ns:RefreshSlots()
end

function ns:DeleteTemplate(n)
    if not OutOfCombat() then return end
    local rec = ns.SpecRecord()
    if #rec.templates <= 1 or not rec.templates[n] then return end
    ns:Backup("before deleting template " .. tostring(rec.templates[n].name))
    table.remove(rec.templates, n)
    if rec.active >= n then
        rec.active = math.max(1, rec.active - 1)
    end
    ns:RefreshSlots()
end

function ns:RenameTemplate(n, name)
    local rec = ns.SpecRecord()
    name = name and name:match("^%s*(.-)%s*$")
    if not rec.templates[n] or not name or name == "" then return end
    rec.templates[n].name = name
    if not InCombatLockdown() then
        ns:ApplyLayout()
    end
    ns:RefreshOptions()
end

-- Creation -------------------------------------------------------------------------------

function ns:CreateTemplateTab()
    tab = CreateFrame("Button", TAB_NAME, ns.root, "SecureHandlerClickTemplate")
    tab:SetSize(46, 14)
    tab:RegisterForClicks("AnyUp")

    local border = tab:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0.45, 0.45, 0.45, 0.9) -- neutral grey, so it never reads as a stance color
    local inner = tab:CreateTexture(nil, "BORDER")
    inner:SetAllPoints()
    inner:SetColorTexture(0.08, 0.08, 0.08, 0.95)
    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    tab.label = tab:CreateFontString(nil, "OVERLAY")
    tab.label:SetPoint("CENTER", 0, 0)
    tab.label:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")

    for i, btn in ipairs(ns.buttons) do
        SecureHandlerSetFrameRef(tab, "b" .. i, btn)
    end
    SecureHandlerSetFrameRef(tab, "holder", ns.holder)
    tab:SetAttribute("_onclick", SWITCH_SCRIPT)

    tab:HookScript("OnAttributeChanged", function(self, name, value)
        if name == "active" and not self.syncing then
            OnSwitched(value)
        end
    end)

    tab:SetScript("OnEnter", function(self)
        if GameTooltip_SetDefaultAnchor then
            GameTooltip_SetDefaultAnchor(GameTooltip, self)
        else
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
        end
        GameTooltip:SetText("Bar templates")
        local templates, active = ns:Templates()
        for n, template in ipairs(templates) do
            GameTooltip:AddLine((n == active and "> " or "   ") .. template.name, n == active and 1 or 0.7, n == active and 0.82 or 0.7, n == active and 0 or 0.7)
        end
        GameTooltip:AddLine("Left-click: next   Right-click: previous (works in combat)", 0.5, 0.8, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    tab:Hide()
end
