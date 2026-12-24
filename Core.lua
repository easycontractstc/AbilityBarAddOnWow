-- AbilityBarAddOnWow: Core
-- Namespace, saved variables, event handling and the out-of-combat queue.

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

ns.MAX_BUTTONS = 40

-- Account-wide settings. New keys added here are filled in for existing users on load.
ns.defaults = {
    debug = false,
    layout = {
        point = "CENTER",
        relPoint = "CENTER",
        x = 0,
        y = -150,
        scale = 1,
        barWidth = 220,
        barHeight = 18,
        castHeight = 12,
        buttonSize = 36,
        spacing = 4,
        numButtons = 6,
        perLine = 40, -- buttons per row (or column); fewer stacks extra rows/columns
        orientation = "HORIZONTAL", -- HORIZONTAL (rows) or VERTICAL (columns)
        side = "TOP", -- TOP, BOTTOM, LEFT or RIGHT of the enemy bar
        fadeAlpha = 0.35, -- opacity of buttons on cooldown or unusable
        showOn = "hostile", -- "hostile" or "any" target
        locked = false,
        plateButtons = false, -- second set of abilities on enemy nameplates (target + use)
        plateCount = 3, -- how many nameplate abilities
        plateButtonSize = 24,
        plateSide = "RIGHT", -- beside the target's nameplate health bar: RIGHT, LEFT, TOP, BOTTOM
        plateOffset = 0, -- distance from the nameplate (negative = closer / overlapping)
        tooltips = false, -- ability tooltips while locked (always shown while unlocked)
        powerBar = true, -- thin rage/energy/mana bar above the buttons
        powerHeight = 12, -- 8 or more fits the number
        powerText = true, -- current amount written inside the power bar
        stanceIcon = true, -- current stance/form icon at the left end of the buttons
        stanceFrame = true, -- enemy bar border in the stance's color
        stancePowerBorder = true, -- power bar outline in the stance's color
        stanceIndicator = true, -- always-on stance indicator (even when the bar is hidden)
        stanceIndicatorSize = 32,
        stanceIndicatorPos = { point = "CENTER", relPoint = "CENTER", x = -140, y = -40 },
        highlight = true, -- gold glow on the highest-priority ready ability
        highlightRange = true, -- out of range counts as not ready for the glow
        highlightWaitPower = true, -- glow waits for rage on your top ability (doesn't skip ahead)
        hideOnCooldown = false, -- abilities on cooldown disappear (slot stays in place)
        cooldownFadeIn = true, -- faded cooldown icons fill back in as the cooldown runs out
        lingerTime = 8, -- seconds the bar stays after your target dies (0 = hide at once)
        queuedGlow = true, -- steady glow on queued next-swing abilities (Heroic Strike, Cleave)
        interruptAlert = true, -- red glow on ready interrupts while the target casts
        softTarget = true, -- also show for the game's pre-selected ("soft") enemy
        procTimer = true, -- countdown inside proc abilities (Overpower, Revenge, Victory Rush)
    },
    minimap = {
        hide = false,
        angle = 200, -- degrees around the minimap
    },
}

-- Per-character settings: abilities are stored per spec group.
ns.charDefaults = {
    specs = {},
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

local function DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in pairs(value) do
        copy[k] = DeepCopy(v)
    end
    return copy
end
ns.DeepCopy = DeepCopy

local function ApplyDefaults(db, defs)
    for key, value in pairs(defs) do
        if db[key] == nil then
            db[key] = DeepCopy(value)
        elseif type(value) == "table" and type(db[key]) == "table" then
            ApplyDefaults(db[key], value)
        end
    end
end

-- Backups ---------------------------------------------------------------------
-- Your settings (account-wide) and abilities (per character) are copied before anything
-- could change them: the first load of a new add-on version, "Reset size & position",
-- "Remove all abilities", deleting a template and restoring a backup. The last few
-- copies are kept inside the saved variables; /abb backups lists them, /abb restore
-- brings one back.

local MAX_BACKUPS = 5

local function TakeBackup(store, data, reason)
    store.backups = store.backups or {}
    table.insert(store.backups, 1, {
        reason = reason,
        version = ns.version,
        time = date("%Y-%m-%d %H:%M"),
        data = DeepCopy(data),
    })
    while #store.backups > MAX_BACKUPS do
        table.remove(store.backups)
    end
end

local function SettingsData(db)
    return { layout = db.layout, minimap = db.minimap }
end

local function AbilitiesData(charDB)
    return { specs = charDB.specs }
end

-- Backs up both your settings and this character's abilities.
function ns:Backup(reason)
    TakeBackup(self.db, SettingsData(self.db), reason)
    TakeBackup(self.charDB, AbilitiesData(self.charDB), reason)
end

-- First load of a new version: copy what's saved before defaults or one-time fixes run.
local function BackupOnUpdate(store, data)
    if store.lastVersion ~= ns.version then
        if store.lastVersion or next(data) then
            TakeBackup(store, data, "before update from v" .. tostring(store.lastVersion or "older"))
        end
        store.lastVersion = ns.version
    end
end

function ns:Backups()
    return self.db.backups or {}, self.charDB.backups or {}
end

-- Restores backup `n` of "settings" or "abilities", then reloads the UI so everything
-- starts from the restored data. Out of combat (the caller checks).
function ns:RestoreBackup(which, n)
    local store = which == "settings" and self.db or self.charDB
    local entry = store.backups and store.backups[n]
    if not entry then return false end
    local data = DeepCopy(entry.data)
    if which == "settings" then
        TakeBackup(self.db, SettingsData(self.db), "before restoring a backup")
        self.db.layout = data.layout or DeepCopy(self.defaults.layout)
        self.db.minimap = data.minimap or DeepCopy(self.defaults.minimap)
    else
        TakeBackup(self.charDB, AbilitiesData(self.charDB), "before restoring a backup")
        self.charDB.specs = data.specs or {}
    end
    ReloadUI()
    return true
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
    return ns.C.TryRegisterEvent(frame, event)
end

function ns:UnregisterEvent(event)
    frame:UnregisterEvent(event)
end

-- Out-of-combat queue -------------------------------------------------------
-- Clickable buttons can't be changed, moved, shown or hidden during combat.
-- Anything that does that goes through here and waits for combat to end.

local pending = {}

function ns:RunOutOfCombat(key, fn)
    if InCombatLockdown() then
        pending[key] = fn
        return false
    end
    fn()
    return true
end

function ns:PLAYER_REGEN_ENABLED()
    for key, fn in pairs(pending) do
        pending[key] = nil
        fn()
    end
    self:UpdateClickRegistration() -- back to "arranging" clicks if unlocked / Shift held
end

function ns:PLAYER_REGEN_DISABLED()
    self:UpdateClickRegistration(true) -- normal clicks for the fight, even if unlocked
    if not self.db.layout.locked then
        Print("The bar is still unlocked. Type /abb lock after combat.")
    end
end

-- Abilities for the active spec ---------------------------------------------

-- Per spec: bar templates (PvE, Dungeon, PvP...), each with its own main-bar abilities,
-- plus the nameplate abilities (shared by all templates).
local function SpecRecord()
    local key = ns.C.GetSpecKey()
    local specs = ns.charDB.specs
    local rec = specs[key] or {}
    specs[key] = rec
    rec.plateSlots = rec.plateSlots or {} -- nameplate abilities
    if not rec.templates then
        -- First run with templates: the existing bar becomes "PvE".
        rec.templates = { { name = "PvE", slots = rec.slots or {} } }
        rec.active = 1
        rec.slots = nil
    end
    if not rec.templates[rec.active or 1] then
        rec.active = 1
    end
    return rec
end
ns.SpecRecord = SpecRecord

-- The active template's main-bar abilities.
function ns:GetSlots()
    local rec = SpecRecord()
    return rec.templates[rec.active].slots
end

function ns:GetPlateSlots()
    return SpecRecord().plateSlots
end

local function OnSpecChanged()
    ns:RunOutOfCombat("slots", function()
        ns:RefreshSlots()
    end)
end

-- Startup -------------------------------------------------------------------

function ns:ADDON_LOADED(loadedName)
    if loadedName ~= addonName then
        return
    end
    self:UnregisterEvent("ADDON_LOADED")

    AbilityBarAddOnWowDB = AbilityBarAddOnWowDB or {}
    BackupOnUpdate(AbilityBarAddOnWowDB, SettingsData(AbilityBarAddOnWowDB))
    ApplyDefaults(AbilityBarAddOnWowDB, self.defaults)
    self.db = AbilityBarAddOnWowDB

    -- The "Over the nameplate" position was removed (it only existed for a targeting
    -- approach the game refused); setups using it go beside the nameplate instead.
    if self.db.layout.plateSide == "OVER" then
        self.db.layout.plateSide = "RIGHT"
        self.db.layout.plateOffset = 4
    end

    -- The power bar's first default (5) was too thin for the number added later.
    if not self.db.powerHeightUpdated then
        self.db.powerHeightUpdated = true
        if self.db.layout.powerHeight == 5 then
            self.db.layout.powerHeight = self.defaults.layout.powerHeight
        end
    end

    AbilityBarAddOnWowCharDB = AbilityBarAddOnWowCharDB or {}
    BackupOnUpdate(AbilityBarAddOnWowCharDB, AbilitiesData(AbilityBarAddOnWowCharDB))
    ApplyDefaults(AbilityBarAddOnWowCharDB, self.charDefaults)
    self.charDB = AbilityBarAddOnWowCharDB

    -- Secure frames are created here, during the loading screen, where it is always allowed.
    self:CreateEnemyBar()
    self:CreateButtons()
    self:CreateHighlights()
    self:CreateDebuffTracking()
    self:CreateAnyStanceTracking()
    self:CreateTemplateTab()
    self:CreatePowerBar()
    self:CreateStanceIcon()
    self:CreatePlateButtons()

    self:RegisterEvent("PLAYER_LOGIN")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    self:RegisterEvent("UPDATE_MACROS")
    self:RegisterEvent("SPELLS_CHANGED")
    self:RegisterEvent("CVAR_UPDATE")
    self:RegisterEvent("MODIFIER_STATE_CHANGED")

    -- Dual-spec change events differ between clients; register whichever exist.
    self.ACTIVE_TALENT_GROUP_CHANGED = OnSpecChanged
    self.ACTIVE_PLAYER_SPECIALIZATION_CHANGED = OnSpecChanged
    self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
    self:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
end

function ns:PLAYER_LOGIN()
    self:CreateMinimapButton()
    self:RegisterSettingsCategory()
    self:RefreshSlots()

    local hasAbilities = next(self.slots) ~= nil
    if self.db.layout.locked then
        Print(("v%s loaded. Settings: minimap button or /abb."):format(self.version))
    elseif not hasAbilities then
        Print(("v%s loaded. The bar is unlocked in the middle of your screen:"):format(self.version))
        Print("  drag spells, macros or items onto the + slots,")
        Print("  drag the grey enemy bar to move it, then lock it (minimap button or /abb lock).")
    else
        Print(("v%s loaded. The bar is unlocked; lock it when it's set up (minimap button or /abb lock)."):format(self.version))
    end
    self:PlateButtonsHint()
end

-- Macro icons and spell lists can change; the button ticker picks up icons, this
-- re-applies what each button casts (only possible out of combat).
function ns:UPDATE_MACROS()
    OnSpecChanged()
    if self.slots then self:CheckDuplicateMacros() end
end

-- "Cast on key down" decides whether buttons react on mouse-down or mouse-up.
function ns:CVAR_UPDATE()
    self:UpdateClickRegistration()
end

-- Shift on a locked bar means "drag to rearrange or remove": don't cast on mouse-down.
function ns:MODIFIER_STATE_CHANGED(key)
    if (key == "LSHIFT" or key == "RSHIFT") and self.db.layout.locked and not InCombatLockdown() then
        self:UpdateClickRegistration()
    end
end

function ns:SPELLS_CHANGED()
    if self.slots then
        self:UpdateButtons()
    end
end

ns:RegisterEvent("ADDON_LOADED")
