-- AbilityBarAddOnWow: Compat
-- The Forever client mixes classic-style and modern game functions. Every lookup here
-- tries the modern version (C_Spell, C_Item, ...) first and falls back to the old one,
-- so the rest of the add-on never has to care which one exists.

local _, ns = ...

local C = {}
ns.C = C

local function IsTrue(value)
    return value == true or value == 1
end

-- Spells -------------------------------------------------------------------

-- Returns name, icon, spellID.
function C.GetSpellInfo(spell)
    if spell == nil then return end
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spell)
        if info then
            return info.name, info.iconID, info.spellID
        end
        return
    end
    if GetSpellInfo then
        local name, _, icon, _, _, _, spellID = GetSpellInfo(spell)
        return name, icon, spellID
    end
end

-- Old-style functions want a spell name rather than an ID.
local function LegacySpellArg(spell)
    if type(spell) == "number" then
        return (C.GetSpellInfo(spell)) or spell
    end
    return spell
end

-- Returns start, duration, enabled (boolean).
function C.GetSpellCooldown(spell)
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(spell)
        if info then
            return info.startTime, info.duration, info.isEnabled ~= false
        end
        return
    end
    if GetSpellCooldown then
        local start, duration, enabled = GetSpellCooldown(LegacySpellArg(spell))
        return start, duration, enabled == nil or IsTrue(enabled)
    end
end

-- Returns usable, notEnoughPower.
function C.IsSpellUsable(spell)
    if C_Spell and C_Spell.IsSpellUsable then
        return C_Spell.IsSpellUsable(spell)
    end
    if IsUsableSpell then
        return IsUsableSpell(LegacySpellArg(spell))
    end
    return true, false
end

-- True while the spell is queued (Heroic Strike waiting for the next swing) or being cast.
function C.IsCurrentSpell(spell)
    if C_Spell and C_Spell.IsCurrentSpell then
        return C_Spell.IsCurrentSpell(spell)
    end
    if IsCurrentSpell then
        return IsTrue(IsCurrentSpell(LegacySpellArg(spell)))
    end
    return false
end

-- Returns true (in range), false (out of range) or nil (no range / no target).
function C.IsSpellInRange(spell, unit)
    if C_Spell and C_Spell.IsSpellInRange then
        return C_Spell.IsSpellInRange(spell, unit)
    end
    if IsSpellInRange then
        local result = IsSpellInRange(LegacySpellArg(spell), unit)
        if result == nil then return nil end
        return IsTrue(result)
    end
end

-- Returns currentCharges, maxCharges (nil if the spell has no charges).
function C.GetSpellCharges(spell)
    if C_Spell and C_Spell.GetSpellCharges then
        local info = C_Spell.GetSpellCharges(spell)
        if info then
            return info.currentCharges, info.maxCharges
        end
        return
    end
    if GetSpellCharges then
        return GetSpellCharges(LegacySpellArg(spell))
    end
end

-- Number of casts left based on reagents (0 or nil if the spell uses none).
function C.GetSpellCastCount(spell)
    if C_Spell and C_Spell.GetSpellCastCount then
        return C_Spell.GetSpellCastCount(spell)
    end
    if GetSpellCount then
        return GetSpellCount(LegacySpellArg(spell))
    end
end

function C.PickupSpell(spellID)
    if C_Spell and C_Spell.PickupSpell then
        C_Spell.PickupSpell(spellID)
    elseif PickupSpell then
        PickupSpell(spellID)
    end
end

-- Spell ID from a spellbook slot, for clients whose cursor info doesn't include it.
function C.SpellIDFromBook(index, bookType)
    if not index then return end
    if C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
        local bank = (bookType == "pet") and 1 or 0
        if Enum and Enum.SpellBookSpellBank then
            bank = (bookType == "pet") and Enum.SpellBookSpellBank.Pet or Enum.SpellBookSpellBank.Player
        end
        local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, index, bank)
        if ok and type(info) == "table" then
            return info.spellID or info.actionID
        end
    end
    if GetSpellBookItemInfo then
        local _, spellID = GetSpellBookItemInfo(index, bookType)
        return spellID
    end
end

-- Items --------------------------------------------------------------------

function C.GetItemIcon(itemID)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(itemID)
    end
    if GetItemIcon then
        return GetItemIcon(itemID)
    end
    if GetItemInfoInstant then
        return (select(5, GetItemInfoInstant(itemID)))
    end
end

function C.GetItemCooldown(itemID)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if fn then
        local start, duration, enabled = fn(itemID)
        return start, duration, enabled == nil or IsTrue(enabled)
    end
end

function C.IsItemUsable(itemID)
    local fn = (C_Item and C_Item.IsUsableItem) or IsUsableItem
    if fn then
        return fn(itemID)
    end
    return true, false
end

function C.GetItemCount(itemID)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if fn then
        return fn(itemID)
    end
end

function C.PickupItem(itemID)
    if C_Item and C_Item.PickupItem then
        C_Item.PickupItem(itemID)
    elseif PickupItem then
        PickupItem(itemID)
    end
end

-- Macros -------------------------------------------------------------------

-- The spell a macro would cast right now (its #showtooltip spell), as a spell ID.
-- Modern clients return the ID first; classic-style ones return name, rank, ID.
function C.GetMacroSpell(macro)
    if not GetMacroSpell then return end
    local a, _, c = GetMacroSpell(macro)
    if type(a) == "number" then return a end
    if type(c) == "number" then return c end
    if type(a) == "string" then
        local _, _, spellID = C.GetSpellInfo(a)
        return spellID
    end
end

-- The item a macro would use right now, as an item ID.
function C.GetMacroItemID(macro)
    if not GetMacroItem then return end
    local _, link = GetMacroItem(macro)
    if type(link) == "string" then
        local id = link:match("item:(%d+)")
        return id and tonumber(id)
    end
end

-- Units --------------------------------------------------------------------

-- Returns name, text, icon, startMS, endMS, notInterruptible.
-- On the modern engine these may be secret values: display them, don't compare them.
function C.UnitCastingInfo(unit)
    if not UnitCastingInfo then return end
    local name, text, icon, startMS, endMS, _, _, notInterruptible = UnitCastingInfo(unit)
    return name, text, icon, startMS, endMS, notInterruptible
end

-- Returns name, text, icon, startMS, endMS, notInterruptible (same caveat as above).
function C.UnitChannelInfo(unit)
    if not UnitChannelInfo then return end
    local name, text, icon, startMS, endMS, _, notInterruptible = UnitChannelInfo(unit)
    return name, text, icon, startMS, endMS, notInterruptible
end

-- Modern cooldown API: duration objects the game can display even when the numbers
-- are hidden from add-ons (during combat on the Midnight engine).
C.HasDurationAPI = (C_Spell and C_Spell.GetSpellCooldownDuration) and true or false

function C.GetSpellCooldownDuration(spell, ignoreGCD)
    if C.HasDurationAPI then
        return C_Spell.GetSpellCooldownDuration(spell, ignoreGCD and true or false)
    end
end

-- Charges or uses left as display text ("" when the spell has none). May be secret.
function C.GetSpellDisplayCount(spell)
    if C_Spell and C_Spell.GetSpellDisplayCount then
        return C_Spell.GetSpellDisplayCount(spell)
    end
end

-- Specs --------------------------------------------------------------------

-- Which talent/spec group is active (1 or 2 with dual spec; always 1 without).
function C.GetSpecKey()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, group = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and type(group) == "number" then return group end
    end
    if GetActiveTalentGroup then
        local ok, group = pcall(GetActiveTalentGroup)
        if ok and type(group) == "number" then return group end
    end
    return 1
end

-- Events -------------------------------------------------------------------

-- Registers an event without erroring if this client doesn't have it.
function C.TryRegisterEvent(frame, event, unit)
    if unit and frame.RegisterUnitEvent then
        return (pcall(frame.RegisterUnitEvent, frame, event, unit))
    end
    return (pcall(frame.RegisterEvent, frame, event))
end
