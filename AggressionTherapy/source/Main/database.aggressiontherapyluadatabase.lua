-- AggressionTherapy (Jurassic World Evolution 3)
-- Adds a medical centre procedure that removes the Aggressive trait.
-- Switch contraception on for an Aggressive dinosaur to prescribe it, off to cancel it.

local global  = _G
local api     = global.api
local pairs   = global.pairs
local ipairs  = global.ipairs
local type    = global.type
local pcall   = global.pcall
local require = global.require
local table   = global.table

local AggressionTherapy = module(...)

local sTherapy = "AggressionTherapy"
local sTrait   = "Aggression"

-- Both multipliers apply to the species' own treatment cost and duration.
-- For comparison, the game's surgeries use cost 500-2500 and duration 0.5-4.
local tTaskCost = {
    nStaffLimit             = 3,
    nCostMultiplier         = 250,
    nDurationMultiplier     = 36,
    nBaseWelfareProficiency = 2,
}

-- Only "major injuries" are accepted by the medical centre. This one has no causes
-- and no effects, and the immunities keep it out of every random injury pick.
local tTherapyData = {
    bIsMajor     = true,
    tCauses      = {},
    tEffects     = {},
    nSeverity    = 0,
    bLandImmune  = true,
    bWaterImmune = true,
    bAirImmune   = true,
    sIcon        = "JWDB_Injury_Concussion",
    sIconJWDB    = "icons.dinosaur.ailments.concussion",
}

AggressionTherapy.AddContentToCall = function(_tContentToCall)
    table.insert(_tContentToCall, AggressionTherapy)
end

-- Called by the game while it collects injuries from all content packs.
AggressionTherapy.AddInjuryData = function(_fnAddInjuryData, _fnAddTaskCosts, _fnAddPerIslandTaskCostData)
    _fnAddInjuryData("Default", sTherapy, tTherapyData, true)
    -- Maps with their own injury list ignore "Default". Maps without one must not get one.
    local bOk, tC0 = pcall(require, "Database.C0InjuryData")
    if bOk and type(tC0) == "table" and type(tC0.tIslandData) == "table" then
        for sIslandID, tIsland in pairs(tC0.tIslandData) do
            if tIsland.tInjuries ~= nil then
                _fnAddInjuryData(sIslandID, sTherapy, tTherapyData, true)
            end
        end
    end
    _fnAddTaskCosts({ [sTherapy] = tTaskCost })
end

-- Keeps the therapy out of the in-game encyclopedia, where it would have no article.
AggressionTherapy.AddOmittedEntries = function(_fnAddDinosaur, _fnAddGeneticMod, _fnAddDisease)
    _fnAddDisease(sTherapy)
end

local IsAggressive = function(_dinosaursAPI, _nEntityID)
    local tTraits = _dinosaursAPI:GetDinosaurTraits(_nEntityID)
    for _, sName in ipairs(tTraits and tTraits.negativeTraits or {}) do
        if sName == sTrait then
            return true
        end
    end
    return false
end

local HasTherapy = function(_dinosaursAPI, _nEntityID)
    return _dinosaursAPI:IsInjured(_nEntityID) and _dinosaursAPI:GetInjuryName(_nEntityID) == sTherapy
end

local Prescribe = function(_dinosaursAPI, _nEntityID)
    if _dinosaursAPI:IsInjured(_nEntityID) or not IsAggressive(_dinosaursAPI, _nEntityID) then
        return
    end
    local tWorldScript = api.world.GetScript(api.world.GetActive())
    local iInjuryManager = tWorldScript.tEnvironment:RequireInterface("Interfaces.IInjuryManager")
    -- entity, injury, cause, allow wild, is development, from combat, start diagnosed, from trade
    iInjuryManager:InjureDinosaur(_nEntityID, sTherapy, "", false, false, false, true, false)
end

local Cancel = function(_dinosaursAPI, _nEntityID)
    if not HasTherapy(_dinosaursAPI, _nEntityID) then
        return
    end
    -- Also set while the dinosaur is on its way; cancelling then would strand the patient.
    if api.world.GetWorldAPIs().MedicalFacility:GetOccupiedFacility(_nEntityID) ~= nil then
        return
    end
    _dinosaursAPI:RemoveInjury(_nEntityID, false)
end

local OnContraceptionToggled = function(_uiMode, _bEnabled)
    local nEntityID = _uiMode.dinosaur
    if nEntityID == nil then
        return
    end
    if _bEnabled then
        Prescribe(_uiMode.DinosaursAPI, nEntityID)
    else
        Cancel(_uiMode.DinosaursAPI, nEntityID)
    end
end

-- Must run before the game's handler, which clears the task and the injury.
local FindTherapyPatients = function(_facility, _tMessages, _tPatients)
    for _, tMessage in pairs(_tMessages) do
        if tMessage.nType == _facility.EconomyAPI.TaskType_TreatDinosaurInjury then
            local tComponent = _facility.tComponents[tMessage.nClient]
            if tComponent ~= nil and tMessage.nTaskID == tComponent.tCurrentTask.nCurrentTaskID then
                local nPatient = _facility:GetPatientViaDinosaurStorage(tMessage.nClient)
                if nPatient and not _facility.DinosaursAPI:IsDead(nPatient)
                    and HasTherapy(_facility.DinosaursAPI, nPatient) then
                    table.insert(_tPatients, nPatient)
                end
            end
        end
    end
end

-- tWrappers[method][class] is the hook that was put on that class.
local tWrappers = {}

local PatchClass = function(_tClass, _sMethod, _fnMakeWrapper)
    if type(_tClass) ~= "table" or type(_tClass[_sMethod]) ~= "function" then
        return
    end
    local tKnown = tWrappers[_sMethod]
    if tKnown == nil then
        tKnown = {}
        tWrappers[_sMethod] = tKnown
    end
    if tKnown[_tClass] ~= _tClass[_sMethod] then
        local fnWrapper = _fnMakeWrapper(_tClass[_sMethod])
        tKnown[_tClass] = fnWrapper
        _tClass[_sMethod] = fnWrapper
    end
end

local Patch = function(_sModule, _sMethod, _fnMakeWrapper)
    local bOk, tModule = pcall(require, _sModule)
    if bOk then
        PatchClass(tModule, _sMethod, _fnMakeWrapper)
    end
end

local ApplyPatches = function()
    Patch("Editors.Dinosaur.InspectDinosaurUIMode", "_HandleUI_ContraceptivesToggled", function(_fnOriginal)
        return function(self, _bEnabled, ...)
            _fnOriginal(self, _bEnabled, ...)
            pcall(OnContraceptionToggled, self, _bEnabled)
        end
    end)
    Patch("Components.MedicalFacility", "_OnTaskCompleteMessage", function(_fnOriginal)
        return function(self, _tMessages, ...)
            local tPatients = {}
            pcall(FindTherapyPatients, self, _tMessages, tPatients)
            _fnOriginal(self, _tMessages, ...)
            for _, nPatient in ipairs(tPatients) do
                pcall(function()
                    self.DinosaursAPI:RemoveTrait(nPatient, self.DinosaursAPI["DCT_" .. sTrait], false)
                end)
            end
        end
    end)
end

-- The hooks are checked again whenever the game asks for the current career, which it
-- does constantly during play. Each function table is hooked only once, so several
-- mods doing the same do not pile up.
local tHookedFunctions = nil
local bBusy = false

local Install = function()
    ApplyPatches()
    local tFunctions = require("Database.GameDatabase").tDatabaseFunctions
    if type(tFunctions) ~= "table" or tFunctions == tHookedFunctions then
        return
    end
    local fnOriginal = tFunctions.GetCurrentCareer
    if type(fnOriginal) ~= "function" then
        return
    end
    tHookedFunctions = tFunctions
    tFunctions.GetCurrentCareer = function(...)
        if not bBusy then
            bBusy = true
            pcall(ApplyPatches)
            bBusy = false
        end
        return fnOriginal(...)
    end
end

AggressionTherapy.Setup = function()
    pcall(Install)
end

AggressionTherapy.AddIsland = function()
    pcall(Install)
end

AggressionTherapy.LoadIsland = function()
    pcall(Install)
end
