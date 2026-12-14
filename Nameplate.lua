-- AbilityBarAddOnWow: Nameplate (experimental)
-- Optionally attaches the clickable buttons directly under the target's nameplate.
--
-- WoW freezes clickable buttons during combat, so:
--   * Attaching happens only OUT of combat (when you target something, or when combat ends).
--   * During combat the buttons ride along with that nameplate as the mob moves.
--   * Switching targets mid-fight can't move them: they stay under the first mob, while
--     clicks still cast on your current target.
--   * If that nameplate disappears mid-fight (the mob dies or leaves view), a secure
--     script (allowed in combat) moves the buttons back next to the enemy bar.
--
-- How the fallback works: a small secure "tracker" frame is placed inside the nameplate.
-- When the nameplate hides, the tracker hides with it, and its _onhide script re-anchors
-- the button holder to its home spot.

local _, ns = ...

local tracker
local home = { point = "BOTTOM", relPoint = "TOP", x = 0, y = 4 }

local HOME_SCRIPT = [=[
    local holder = self:GetFrameRef("holder")
    if holder then
        holder:ClearAllPoints()
        holder:SetPoint(self:GetAttribute("home-point"), "$parent", self:GetAttribute("home-relpoint"),
            self:GetAttribute("home-x"), self:GetAttribute("home-y"))
    end
]=]

-- Where the buttons sit when not attached to a nameplate: next to the enemy bar.
-- Called by the layout (out of combat).
function ns:SetHolderHome(point, relPoint, x, y)
    home.point, home.relPoint, home.x, home.y = point, relPoint, x, y
    if tracker then
        tracker:SetAttribute("home-point", point)
        tracker:SetAttribute("home-relpoint", relPoint)
        tracker:SetAttribute("home-x", x)
        tracker:SetAttribute("home-y", y)
    end
end

local function PlaceHolderHome()
    ns.holder:ClearAllPoints()
    ns.holder:SetPoint(home.point, ns.root, home.relPoint, home.x, home.y)
end

-- The target's nameplate, if the mode is on and attaching makes sense right now.
local function TargetPlate()
    local layout = ns.db.layout
    if not layout.attachToPlate or not layout.locked then return end
    if not UnitExists("target") or not UnitCanAttack("player", "target") then return end
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end

    -- Nameplates the game hides from add-ons (some dungeons, PvP) come back as nil.
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    if not plate or (plate.IsForbidden and plate:IsForbidden()) or not plate:IsShown() then
        return
    end
    return plate
end

local attachedPlate

local function PlaceUnderPlate(plate)
    ns.holder:ClearAllPoints()
    ns.holder:SetPoint("TOP", plate, "BOTTOM", 0, -ns.db.layout.plateOffset - (ns.powerRoom or 0))
end

local function Attach()
    local plate = TargetPlate()

    -- Same nameplate as before: just (re)place the buttons under it.
    if plate and plate == attachedPlate and tracker:GetParent() == plate then
        tracker:Show()
        PlaceUnderPlate(plate)
        return
    end

    -- Let go of the previous nameplate. Hiding the tracker runs the secure script,
    -- which puts the buttons back home.
    tracker:Hide()
    tracker:ClearAllPoints()
    tracker:SetParent(UIParent)
    attachedPlate = nil
    PlaceHolderHome()

    if not plate then return end

    tracker:SetParent(plate)
    tracker:SetPoint("CENTER", plate, "CENTER")
    tracker:Show()
    attachedPlate = plate
    PlaceUnderPlate(plate)
end

-- Called when the setting is switched on, to explain the one requirement.
function ns:NameplateModeHint()
    if ns.db.layout.attachToPlate and not ns.db.layout.locked then
        ns.Print("Nameplate mode works while the bar is locked. Lock it: right-click the minimap button or /abb lock.")
    end
end

-- Re-evaluates where the buttons should be. Waits for combat to end if needed.
function ns:UpdatePlateAttachment()
    if not tracker then return end
    ns:RunOutOfCombat("plate", Attach)
end

function ns:CreateNameplateTracker()
    tracker = CreateFrame("Frame", "AbilityBarNameplateTracker", UIParent, "SecureHandlerShowHideTemplate")
    tracker:SetSize(1, 1)
    tracker:Hide()
    SecureHandlerSetFrameRef(tracker, "holder", ns.holder)
    tracker:SetAttribute("_onhide", HOME_SCRIPT)
    ns:SetHolderHome(home.point, home.relPoint, home.x, home.y)

    -- Target changes and nameplates coming/going. In combat these just queue a re-check
    -- for when combat ends.
    local events = CreateFrame("Frame")
    events:SetScript("OnEvent", function()
        if ns.db.layout.attachToPlate then
            ns:UpdatePlateAttachment()
        end
    end)
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_ENABLED" }) do
        ns.C.TryRegisterEvent(events, event)
    end
end
