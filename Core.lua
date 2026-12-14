-- AbilityBarAddOnWow: Core
-- Entry point. Sets up the add-on namespace, saved variables, events and slash commands.

local addonName, ns = ...

ns.name = addonName

-- Version comes from the .toc. When loaded straight from the Git repo (not a packaged
-- release) the packager hasn't replaced the token yet, so show "dev" instead.
local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local version = GetMetadata and GetMetadata(addonName, "Version") or "?"
if version:find("@project%-version@") then
    version = "dev"
end
ns.version = version

-- Default settings. New keys added here are filled in for existing users on load.
local defaults = {
    debug = false,
}

local function Print(...)
    print("|cff33ccffAbilityBar|r:", ...)
end
ns.Print = Print

local function Debug(...)
    if ns.db and ns.db.debug then
        Print("|cff999999[debug]|r", ...)
    end
end
ns.Debug = Debug

local function ApplyDefaults(db, defs)
    for key, value in pairs(defs) do
        if db[key] == nil then
            db[key] = value
        elseif type(value) == "table" and type(db[key]) == "table" then
            ApplyDefaults(db[key], value)
        end
    end
end

-- Event handling: register with ns:RegisterEvent("EVENT") and define ns:EVENT(...)
local frame = CreateFrame("Frame")
ns.frame = frame

frame:SetScript("OnEvent", function(_, event, ...)
    local handler = ns[event]
    if handler then
        handler(ns, ...)
    end
end)

function ns:RegisterEvent(event)
    frame:RegisterEvent(event)
end

function ns:UnregisterEvent(event)
    frame:UnregisterEvent(event)
end

function ns:ADDON_LOADED(loadedName)
    if loadedName ~= addonName then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    AbilityBarAddOnWowDB = AbilityBarAddOnWowDB or {}
    ApplyDefaults(AbilityBarAddOnWowDB, defaults)
    self.db = AbilityBarAddOnWowDB

    self:RegisterEvent("PLAYER_LOGIN")
end

function ns:PLAYER_LOGIN()
    Print(("v%s loaded. Type /abb for options."):format(self.version))
end

ns:RegisterEvent("ADDON_LOADED")

-- Slash commands
SLASH_ABILITYBARADDONWOW1 = "/abb"
SLASH_ABILITYBARADDONWOW2 = "/abilitybar"

SlashCmdList.ABILITYBARADDONWOW = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")

    if cmd == "debug" then
        ns.db.debug = not ns.db.debug
        Print("Debug mode", ns.db.debug and "|cff00ff00on|r" or "|cffff0000off|r")
    elseif cmd == "version" then
        Print("Version", ns.version)
    else
        Print("Commands:")
        Print("  /abb version - show the add-on version")
        Print("  /abb debug - toggle debug messages")
    end
end
