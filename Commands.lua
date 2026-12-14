-- AbilityBarAddOnWow: Commands
-- /abb (or /abilitybar) settings. An options panel comes in a later phase.

local _, ns = ...
local Print = function(...) ns.Print(...) end

local SIDES = { top = "TOP", bottom = "BOTTOM", left = "LEFT", right = "RIGHT" }

-- Number settings: command -> layout key, min, max, and how the value is shown/stored.
local NUMBERS = {
    size = { key = "buttonSize", min = 16, max = 80, label = "Button size" },
    spacing = { key = "spacing", min = 0, max = 40, label = "Button spacing" },
    buttons = { key = "numButtons", min = 1, max = ns.MAX_BUTTONS, label = "Number of buttons" },
    width = { key = "barWidth", min = 80, max = 600, label = "Enemy bar width" },
    height = { key = "barHeight", min = 8, max = 40, label = "Enemy bar height" },
    fade = { key = "fadeAlpha", min = 0, max = 100, percent = true, label = "Opacity while unavailable" },
    scale = { key = "scale", min = 50, max = 200, percent = true, label = "Overall scale" },
}

local function ShowValue(spec)
    local value = ns.db.layout[spec.key]
    if spec.percent then
        return math.floor(value * 100 + 0.5) .. "%"
    end
    return tostring(value)
end

local function Help()
    local layout = ns.db.layout
    Print("Commands (current value in brackets):")
    Print(("  /abb lock | unlock  [%s]"):format(layout.locked and "locked" or "unlocked"))
    Print(("  /abb side top|bottom|left|right  [%s]"):format(layout.side:lower()))
    Print(("  /abb size <16-80>  [%s]"):format(ShowValue(NUMBERS.size)))
    Print(("  /abb spacing <0-40>  [%s]"):format(ShowValue(NUMBERS.spacing)))
    Print(("  /abb buttons <1-%d>  [%s]"):format(ns.MAX_BUTTONS, ShowValue(NUMBERS.buttons)))
    Print(("  /abb fade <0-100>  [%s]  opacity of buttons on cooldown"):format(ShowValue(NUMBERS.fade)))
    Print(("  /abb width <80-600>  [%s]   /abb height <8-40>  [%s]"):format(ShowValue(NUMBERS.width), ShowValue(NUMBERS.height)))
    Print(("  /abb scale <50-200>  [%s]"):format(ShowValue(NUMBERS.scale)))
    Print(("  /abb show hostile|any  [%s]  which targets show the bar"):format(layout.showOn))
    Print("  /abb reset  - default size and position (keeps abilities)")
    Print("  /abb clear  - remove all abilities for this spec")
    Print("  /abb version | debug")
end

local function NeedsOutOfCombat()
    if InCombatLockdown() then
        Print("That can't be changed during combat. Try again after the fight.")
        return true
    end
end

local function SetLocked(locked)
    if NeedsOutOfCombat() then return end
    ns.db.layout.locked = locked
    ns:ApplyLayout()
    if locked then
        Print("Locked. The bar now shows when you target an enemy. Shift-drag removes an ability.")
    else
        Print("Unlocked. Drag the grey enemy bar to move it; drag spells, macros or items onto the + slots.")
    end
end

SLASH_ABILITYBARADDONWOW1 = "/abb"
SLASH_ABILITYBARADDONWOW2 = "/abilitybar"

SlashCmdList.ABILITYBARADDONWOW = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local layout = ns.db.layout

    if cmd == "lock" then
        SetLocked(true)
    elseif cmd == "unlock" then
        SetLocked(false)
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
    elseif cmd == "show" then
        if arg ~= "hostile" and arg ~= "any" then
            return Print("Usage: /abb show hostile|any")
        end
        if NeedsOutOfCombat() then return end
        layout.showOn = arg
        ns:ApplyLayout()
        Print(arg == "any" and "The bar shows for any target." or "The bar shows for enemies you can attack.")
    elseif cmd == "reset" then
        if NeedsOutOfCombat() then return end
        local locked = layout.locked
        ns.db.layout = ns.DeepCopy(ns.defaults.layout)
        ns.db.layout.locked = locked
        ns:ApplyLayout()
        Print("Size and position reset. Your abilities were kept.")
    elseif cmd == "clear" then
        if NeedsOutOfCombat() then return end
        for i = 1, ns.MAX_BUTTONS do
            if ns.slots[i] then
                ns:SetSlot(i, nil)
            end
        end
        Print("All abilities removed for this spec.")
    elseif cmd == "debug" then
        ns.db.debug = not ns.db.debug
        Print("Debug mode", ns.db.debug and "|cff00ff00on|r" or "|cffff0000off|r")
    elseif cmd == "version" then
        Print("Version", ns.version)
    else
        Help()
    end
end
