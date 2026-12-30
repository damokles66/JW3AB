-- InheritedAggression (Jurassic World Evolution 3)
-- Offspring bred in a nest may only be Aggressive if at least one parent is.
-- The game loads this file itself: it looks for "Database.<PackName>LuaDatabase"
-- in every content pack, so no script loader such as ACSE is needed.

local global  = _G
local api     = global.api
local pairs   = global.pairs
local ipairs  = global.ipairs
local type    = global.type
local pcall   = global.pcall
local require = global.require
local table   = global.table

local InheritedAggression = module(...)

-- false: normal behaviour.
-- true:  TEST ONLY. Eggs without an Aggressive parent always become Aggressive.
local bTestMode = false

local sTrait = "Aggression"

-- Trait lists hold either names ("Aggression") or DCT_ numbers, depending on the source.
local IsAggression = function(_trait, _nTraitID)
    return _trait == sTrait or (_nTraitID ~= nil and _trait == _nTraitID)
end

local HasAggression = function(_tTraits, _nTraitID)
    if type(_tTraits) == "table" then
        for _, trait in ipairs(_tTraits) do
            if IsAggression(trait, _nTraitID) then
                return true
            end
        end
    end
    return false
end

-- A parent that no longer exists, or cannot be read, counts as not aggressive.
local IsParentAggressive = function(_dinosaursAPI, _nUniqueID, _nTraitID)
    if _nUniqueID == nil then
        return false
    end
    local bOk, bAggressive = pcall(function()
        local nEntityID = _dinosaursAPI:GetEntityIDFromUniqueID(_nUniqueID)
        if nEntityID == nil or nEntityID == 0 then
            return false
        end
        local tTraits = _dinosaursAPI:GetDinosaurTraits(nEntityID)
        return tTraits ~= nil and HasAggression(tTraits.negativeTraits, _nTraitID)
    end)
    return bOk and bAggressive == true
end

local FilterClutch = function(_dinosaursAPI, _tClutchData)
    local nTraitID = _dinosaursAPI["DCT_" .. sTrait]
    for _, tEgg in pairs(_tClutchData.tEggs) do
        local bInherited = IsParentAggressive(_dinosaursAPI, tEgg.nMother, nTraitID)
            or IsParentAggressive(_dinosaursAPI, tEgg.nFather, nTraitID)
        local tNegative = tEgg.tNegativeTraits
        if not bInherited and type(tNegative) == "table" then
            if bTestMode then
                if not HasAggression(tNegative, nTraitID) then
                    local bUsesNames = type(tNegative[1] or (tEgg.tPositiveTraits or {})[1]) == "string"
                    table.insert(tNegative, bUsesNames and sTrait or nTraitID)
                end
            else
                for i = #tNegative, 1, -1 do
                    if IsAggression(tNegative[i], nTraitID) then
                        table.remove(tNegative, i)
                    end
                end
            end
        end
    end
end

local fnPatched = nil

local ApplyPatches = function()
    local bOk, tNestingArea = pcall(require, "Components.NestingArea")
    if not bOk or type(tNestingArea) ~= "table" then
        return
    end
    local fnOriginal = tNestingArea.LayEggsInNest
    if type(fnOriginal) ~= "function" or fnOriginal == fnPatched then
        return
    end
    fnPatched = function(self, _nEntity, _nDinoEntityID, _tClutchData, ...)
        -- Whatever goes wrong here, the eggs must still be laid.
        pcall(FilterClutch, self.DinosaursAPI, _tClutchData)
        return fnOriginal(self, _nEntity, _nDinoEntityID, _tClutchData, ...)
    end
    tNestingArea.LayEggsInNest = fnPatched
end

InheritedAggression.AddContentToCall = function(_tContentToCall)
    table.insert(_tContentToCall, InheritedAggression)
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

InheritedAggression.Setup = function()
    pcall(Install)
end

InheritedAggression.AddIsland = function()
    pcall(Install)
end

InheritedAggression.LoadIsland = function()
    pcall(Install)
end
