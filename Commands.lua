-- AbilityBarAddOnWow: Commands
-- /abb (or /abilitybar). With no arguments it opens the settings window.
-- Also holds the actions shared by the settings window and the minimap button.

local _, ns = ...
local Print = function(...) ns.Print(...) end

local SIDES = { top = "TOP", bottom = "BOTTOM", left = "LEFT", right = "RIGHT",
    above = "TOP", below = "BOTTOM" }
local PLATE_SIDES = SIDES

-- Number settings: command -> layout key, min, max, and how the value is shown/stored.
local NUMBERS = {
    size = { key = "buttonSize", min = 16, max = 80, label = "Button size" },
    spacing = { key = "spacing", min = 0, max = 40, label = "Button spacing" },
    buttons = { key = "numButtons", min = 1, max = ns.MAX_BUTTONS, label = "Number of buttons" },
    perrow = { key = "perLine", min = 1, max = ns.MAX_BUTTONS, label = "Buttons per row / column" },
    width = { key = "barWidth", min = 80, max = 600, label = "Enemy bar width" },
    height = { key = "barHeight", min = 8, max = 40, label = "Enemy bar height" },
    fade = { key = "fadeAlpha", min = 0, max = 100, percent = true, label = "Opacity while unavailable" },
    scale = { key = "scale", min = 50, max = 200, percent = true, label = "Overall scale" },
    plateoffset = { key = "plateOffset", min = -40, max = 60, label = "Distance from the nameplate" },
    powerheight = { key = "powerHeight", min = 2, max = 24, label = "Power bar height" },
    platecount = { key = "plateCount", min = 1, max = 6, label = "Nameplate abilities" },
    platesize = { key = "plateButtonSize", min = 14, max = 48, label = "Nameplate button size" },
    linger = { key = "lingerTime", min = 0, max = 15, label = "Seconds the bar stays after a kill" },
    indicatorsize = { key = "stanceIndicatorSize", min = 16, max = 80, label = "Stance indicator size" },
}

-- On/off settings: command -> layout key and label.
local TOGGLES = {
    plates = { key = "plateButtons", label = "Abilities beside your target's nameplate" },
    tooltips = { key = "tooltips", label = "Ability tooltips while locked" },
    power = { key = "powerBar", label = "Rage/energy/mana bar above the buttons" },
    powertext = { key = "powerText", label = "Amount shown inside the power bar" },
    stance = { key = "stanceIcon", label = "Stance icon beside the buttons" },
    stanceframe = { key = "stanceFrame", label = "Enemy bar frame in stance color" },
    stanceoutline = { key = "stancePowerBorder", label = "Power bar outline in stance color" },
    indicator = { key = "stanceIndicator", label = "Always-on stance indicator" },
    glow = { key = "highlight", label = "Glow on the highest-priority ready ability" },
    glowrange = { key = "highlightRange", label = "Out of range counts as not ready (glow)" },
    waitrage = { key = "highlightWaitPower", label = "Glow waits for rage (doesn't skip to cheaper abilities)" },
    hidecd = { key = "hideOnCooldown", label = "Hide abilities while on cooldown" },
    fadein = { key = "cooldownFadeIn", label = "Cooldown icons fade back in gradually" },
    queued = { key = "queuedGlow", label = "Hold the glow while queued (Heroic Strike, Cleave)" },
    interrupt = { key = "interruptAlert", label = "Red glow on ready interrupts during enemy casts" },
    soft = { key = "softTarget", label = "Also show for the pre-selected (soft) enemy" },
    proctimer = { key = "procTimer", label = "Countdown on procs (Overpower, Revenge, Victory Rush)" },
}

local function ShowValue(spec)
    local value = ns.db.layout[spec.key]
    if spec.percent then
        return math.floor(value * 100 + 0.5) .. "%"
    end
    return tostring(value)
end

local function NeedsOutOfCombat()
    if InCombatLockdown() then
        Print("That can't be changed during combat. Try again after the fight.")
        return true
    end
end

-- Shared actions -------------------------------------------------------------

function ns:SetLocked(locked)
    if NeedsOutOfCombat() then return end
    ns.db.layout.locked = locked
    ns:ApplyLayout()
    if locked then
        Print("Locked. The bar now shows when you target an enemy. Shift-drag removes an ability.")
    else
        Print("Unlocked. Drag the grey enemy bar to move it; drag spells, macros or items onto the + slots.")
    end
end

-- Only these go back to defaults; every other setting (glow, stance colors, tooltips,
-- nameplate options, button count...) is kept.
local SIZE_AND_POSITION = {
    "point", "relPoint", "x", "y", "scale", "barWidth", "barHeight", "castHeight",
    "buttonSize", "spacing", "powerHeight", "plateButtonSize", "plateOffset",
    "stanceIndicatorSize", "stanceIndicatorPos",
}

function ns:ResetLayout()
    if NeedsOutOfCombat() then return end
    ns:Backup("before Reset size & position")
    for _, key in ipairs(SIZE_AND_POSITION) do
        ns.db.layout[key] = ns.DeepCopy(ns.defaults.layout[key])
    end
    ns:ApplyLayout()
    Print("Size and position reset; other settings and your abilities were kept. Undo: /abb restore settings 1")
end

function ns:ClearAllSlots()
    if NeedsOutOfCombat() then return end
    ns:Backup("before Remove all abilities")
    for i = 1, ns.MAX_BUTTONS do
        if ns.slots[i] then
            ns:SetSlot(i, nil)
        end
    end
    ns:ClearPlateSlots()
    Print("All abilities removed for this spec (main bar and nameplate abilities). Undo: /abb restore abilities 1")
end

-- Chat command ---------------------------------------------------------------

local function Help()
    local layout = ns.db.layout
    Print("/abb opens the settings window. Commands (current value in brackets):")
    Print(("  /abb lock | unlock  [%s]"):format(layout.locked and "locked" or "unlocked"))
    Print(("  /abb side top|bottom|left|right  [%s]"):format(layout.side:lower()))
    Print(("  /abb size <16-80>  [%s]"):format(ShowValue(NUMBERS.size)))
    Print(("  /abb spacing <0-40>  [%s]"):format(ShowValue(NUMBERS.spacing)))
    Print(("  /abb buttons <1-%d>  [%s]"):format(ns.MAX_BUTTONS, ShowValue(NUMBERS.buttons)))
    Print(("  /abb perrow <1-%d>  [%s]   /abb orientation rows|columns"):format(ns.MAX_BUTTONS, ShowValue(NUMBERS.perrow)))
    Print(("  /abb fade <0-100>  [%s]  opacity of buttons on cooldown"):format(ShowValue(NUMBERS.fade)))
    Print(("  /abb width <80-600>  [%s]   /abb height <8-40>  [%s]"):format(ShowValue(NUMBERS.width), ShowValue(NUMBERS.height)))
    Print(("  /abb scale <50-200>  [%s]"):format(ShowValue(NUMBERS.scale)))
    Print(("  /abb show hostile|any  [%s]  which targets show the bar"):format(layout.showOn))
    Print(("  /abb linger <0-15>  [%s]  seconds the bar stays after a kill   /abb interrupt on|off  [%s]  interrupt alert"):format(
        ShowValue(NUMBERS.linger), layout.interruptAlert and "on" or "off"))
    Print(("  /abb soft on|off  [%s]  also show for the game's pre-selected (soft) enemy"):format(layout.softTarget and "on" or "off"))
    Print(("  /abb queued on|off  [%s]  hold the glow while Heroic Strike/Cleave is queued"):format(layout.queuedGlow and "on" or "off"))
    Print(("  /abb proctimer on|off  [%s]  countdown on procs (Overpower, Revenge, Victory Rush)"):format(layout.procTimer and "on" or "off"))
    Print(("  /abb tooltips on|off  [%s]   /abb stance on|off  [%s]"):format(
        layout.tooltips and "on" or "off", layout.stanceIcon and "on" or "off"))
    Print("  /abb stanceframe | stanceoutline | indicator on|off   /abb indicatorsize <16-80>")
    Print(("  /abb glow on|off  [%s]   /abb glowrange on|off  [%s]   /abb waitrage on|off  [%s]  (order: Priority tab)"):format(
        layout.highlight and "on" or "off", layout.highlightRange and "on" or "off", layout.highlightWaitPower and "on" or "off"))
    Print(("  /abb hidecd on|off  [%s]  hide abilities while on cooldown   /abb fadein on|off  [%s]  fade back in gradually"):format(
        layout.hideOnCooldown and "on" or "off", layout.cooldownFadeIn and "on" or "off"))
    Print(("  /abb power on|off  [%s]   /abb powertext on|off  [%s]   /abb powerheight <2-24>  [%s]"):format(
        layout.powerBar and "on" or "off", layout.powerText and "on" or "off", ShowValue(NUMBERS.powerheight)))
    Print(("  /abb plates on|off  [%s]  second set beside your target's nameplate"):format(layout.plateButtons and "on" or "off"))
    Print(("  /abb platecount <1-6>  [%s]   /abb platesize <14-48>  [%s]   /abb plateoffset <-40-60>  [%s]"):format(
        ShowValue(NUMBERS.platecount), ShowValue(NUMBERS.platesize), ShowValue(NUMBERS.plateoffset)))
    Print(("  /abb plateside right|left|below|above  [%s]"):format(layout.plateSide:lower()))
    Print("  /abb auras  - for \"Only if missing\" abilities: is your debuff on the target?")
    Print("  /abb platestatus  - what the nameplate abilities see (for troubleshooting)")
    Print("  /abb minimap  - show or hide the minimap button")
    Print("  /abb reset  - default size and position (keeps abilities)")
    Print("  /abb clear  - remove all abilities for this spec")
    Print("  /abb backups  - list automatic backups;  /abb restore settings|abilities <n>")
    Print("  /abb version | debug")
end

SLASH_ABILITYBARADDONWOW1 = "/abb"
SLASH_ABILITYBARADDONWOW2 = "/abilitybar"

SlashCmdList.ABILITYBARADDONWOW = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local layout = ns.db.layout

    if cmd == "" then
        ns:ToggleOptions()
    elseif cmd == "lock" then
        ns:SetLocked(true)
    elseif cmd == "unlock" then
        ns:SetLocked(false)
    elseif cmd == "side" then
        local side = SIDES[arg]
        if not side then
            return Print("Usage: /abb side top|bottom|left|right")
        end
        if NeedsOutOfCombat() then return end
        layout.side = side
        ns:ApplyLayout()
        Print("Buttons now sit on the " .. arg .. " of the enemy bar.")
    elseif NUMBERS[cmd] then
        local spec = NUMBERS[cmd]
        local value = tonumber(arg)
        if not value then
            return Print(("%s is %s. Usage: /abb %s <%d-%d>"):format(spec.label, ShowValue(spec), cmd, spec.min, spec.max))
        end
        if NeedsOutOfCombat() then return end
        value = math.min(spec.max, math.max(spec.min, math.floor(value + 0.5)))
        layout[spec.key] = spec.percent and (value / 100) or value
        ns:ApplyLayout()
        Print(("%s set to %s."):format(spec.label, ShowValue(spec)))
    elseif TOGGLES[cmd] then
        local toggle = TOGGLES[cmd]
        if arg ~= "on" and arg ~= "off" then
            return Print(("%s is %s. Usage: /abb %s on|off"):format(toggle.label, layout[toggle.key] and "on" or "off", cmd))
        end
        layout[toggle.key] = (arg == "on")
        ns:UpdateStanceIcon() -- stance visuals apply at once, even in combat
        if not ns:ApplyLayout() then
            Print("This will apply when combat ends.")
        end
        Print(("%s: %s."):format(toggle.label, arg))
        if toggle.key == "plateButtons" then
            ns:PlateButtonsHint()
        end
    elseif cmd == "orientation" then
        if arg ~= "rows" and arg ~= "columns" then
            return Print("Usage: /abb orientation rows|columns")
        end
        if NeedsOutOfCombat() then return end
        layout.orientation = (arg == "columns") and "VERTICAL" or "HORIZONTAL"
        ns:ApplyLayout()
        Print("Buttons are now arranged in " .. arg .. ".")
    elseif cmd == "show" then
        if arg ~= "hostile" and arg ~= "any" then
            return Print("Usage: /abb show hostile|any")
        end
        if NeedsOutOfCombat() then return end
        layout.showOn = arg
        ns:ApplyLayout()
        Print(arg == "any" and "The bar shows for any target." or "The bar shows for enemies you can attack.")
    elseif cmd == "plateside" then
        local side = PLATE_SIDES[arg]
        if not side then
            return Print("Usage: /abb plateside right|left|below|above")
        end
        layout.plateSide = side
        if not ns:ApplyLayout() then
            Print("This will apply when combat ends.")
        end
        local where = (side == "TOP" and "above") or (side == "BOTTOM" and "below")
            or ("to the " .. arg .. " of")
        Print("Nameplate abilities now sit " .. where .. " the nameplate.")
    elseif cmd == "auras" then
        ns:AuraStatus()
    elseif cmd == "platestatus" then
        ns:PlateStatus()
    elseif cmd == "minimap" then
        ns:SetMinimapButtonShown(ns.db.minimap.hide)
    elseif cmd == "reset" then
        ns:ResetLayout()
    elseif cmd == "clear" then
        ns:ClearAllSlots()
    elseif cmd == "backups" then
        local settings, abilities = ns:Backups()
        Print("Settings backups (all characters):")
        if #settings == 0 then Print("  none yet") end
        for n, entry in ipairs(settings) do
            Print(("  %d. %s  (%s)"):format(n, entry.reason, entry.time))
        end
        Print("Ability backups (this character):")
        if #abilities == 0 then Print("  none yet") end
        for n, entry in ipairs(abilities) do
            Print(("  %d. %s  (%s)"):format(n, entry.reason, entry.time))
        end
        Print("Restore one: /abb restore settings <n>  or  /abb restore abilities <n>  (reloads the UI)")
    elseif cmd == "restore" then
        local which, n = arg:match("^(%a+)%s+(%d+)$")
        if which ~= "settings" and which ~= "abilities" then
            return Print("Usage: /abb restore settings <n>  or  /abb restore abilities <n>  (see /abb backups)")
        end
        if NeedsOutOfCombat() then return end
        if not ns:RestoreBackup(which, tonumber(n)) then
            Print("No such backup. See /abb backups.")
        end
    elseif cmd == "debug" then
        ns.db.debug = not ns.db.debug
        Print("Debug mode", ns.db.debug and "|cff00ff00on|r" or "|cffff0000off|r")
    elseif cmd == "version" then
        Print("Version", ns.version)
    else
        Help()
    end
end
