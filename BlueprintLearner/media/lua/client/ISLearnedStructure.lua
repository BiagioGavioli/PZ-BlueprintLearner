-- ============================================================================
-- ISLearnedStructure.lua
-- Oggetto di costruzione (eredita da ISBuildingObject) compatibile SP & MP
-- per Build 41 e Build 42: anteprima fantasma verde/rossa, rotazione con R,
-- controllo collisioni/safehouse/materiali e sincronizzazione server nativa.
-- ============================================================================

if not ISBuildingObject then
    pcall(require, "BuildingObjects/ISBuildingObject")
end
if not buildUtil then
    pcall(require, "BuildingObjects/buildUtil")
end
require "BlueprintLearner_Shared"

ISLearnedStructure = ISBuildingObject:derive("ISLearnedStructure")

-- ============================================================================
-- VALIDAZIONE CASELLA, COLLISIONI E MATERIALI (ANTEPRIMA VERDE / ROSSA)
-- ============================================================================

local function resolveEffectiveNorth(spriteName, defaultNorth)
    local _, props = BlueprintLearner.safeGetSprite(spriteName)
    if props then
        local isNW = BlueprintLearner.propIs(props, "WallNW")
        if not isNW then
            local hasN = BlueprintLearner.propIs(props, "WallN")
                or BlueprintLearner.propIs(props, "HoppableN")
                or BlueprintLearner.propIs(props, "HopFenceN")
                or BlueprintLearner.propIs(props, "collideN")
            local hasW = BlueprintLearner.propIs(props, "WallW")
                or BlueprintLearner.propIs(props, "HoppableW")
                or BlueprintLearner.propIs(props, "HopFenceW")
                or BlueprintLearner.propIs(props, "collideW")
            if hasN and not hasW then return true end
            if hasW and not hasN then return false end
        end
    end
    return defaultNorth == true
end

local function squareAlreadyHasSprite(square, targetSpriteName)
    if not square or not targetSpriteName then
        return false
    end
    local ok, exists = pcall(function()
        local objs = square:getObjects()
        if not objs then return false end
        for i = 0, objs:size() - 1 do
            local obj = objs:get(i)
            local spr = obj and obj.getSprite and obj:getSprite() or nil
            if spr and spr.getName and spr:getName() == targetSpriteName then
                return true
            end
        end
        return false
    end)
    return ok and exists == true
end

local function squareAlreadyHasEdgeStructure(square, north, category)
    if not square or (category ~= "Walls" and category ~= "Fences") then
        return false
    end
    local ok, blocked = pcall(function()
        local objs = square:getObjects()
        if not objs then return false end
        for i = 0, objs:size() - 1 do
            local obj = objs:get(i)
            local spr = obj and obj.getSprite and obj:getSprite() or nil
            local props = spr and spr.getProperties and spr:getProperties() or nil
            if props then
                if north then
                    if BlueprintLearner.propIs(props, "WallN")
                        or BlueprintLearner.propIs(props, "DoorWallN")
                        or BlueprintLearner.propIs(props, "WindowN")
                        or BlueprintLearner.propIs(props, "HoppableN")
                        or BlueprintLearner.propIs(props, "HopFenceN") then
                        return true
                    end
                else
                    if BlueprintLearner.propIs(props, "WallW")
                        or BlueprintLearner.propIs(props, "DoorWallW")
                        or BlueprintLearner.propIs(props, "WindowW")
                        or BlueprintLearner.propIs(props, "HoppableW")
                        or BlueprintLearner.propIs(props, "HopFenceW") then
                        return true
                    end
                end
            end
        end
        return false
    end)
    return ok and blocked == true
end

local function hasUpperFloorSupport(square)
    if not square then return false end
    if square:getZ() <= 0 then return true end

    local ok, supported = pcall(function()
        if square.TreatAsSolidFloor and square:TreatAsSolidFloor() then
            return true
        end
        if square.hasSupport and square:hasSupport() then
            return true
        end
        local cell = getCell()
        if not cell then return false end
        local x, y, z = square:getX(), square:getY(), square:getZ()
        for dx = -1, 1 do
            for dy = -1, 1 do
                if not (dx == 0 and dy == 0) then
                    local adj = cell:getGridSquare(x + dx, y + dy, z)
                    if adj and adj.TreatAsSolidFloor and adj:TreatAsSolidFloor() then
                        return true
                    end
                end
            end
        end
        local below = cell:getGridSquare(x, y, z - 1)
        if below and below:getObjects() and below:getObjects():size() > 1 then
            return true
        end
        return false
    end)
    return ok and supported == true
end

function ISLearnedStructure:getPlayerObj()
    if self.character and not self.character:isDead() then
        return self.character
    end
    if type(self.player) == "number" and getSpecificPlayer then
        self.character = getSpecificPlayer(self.player)
        return self.character
    end
    return getPlayer and getPlayer() or nil
end

function ISLearnedStructure:haveMaterial(square)
    local playerObj = self:getPlayerObj()
    if not playerObj or not self.schema then
        return false
    end
    if BlueprintLearner.canIgnoreMaterials(playerObj) then
        return true
    end
    local check = BlueprintLearner.checkBuildRequirements(playerObj, square, self.schema)
    return check.materialsOk == true
end

function ISLearnedStructure:isValid(square)
    if not square or not self.schema then
        return false
    end

    local playerObj = self:getPlayerObj()
    if not playerObj or playerObj:isDead() then
        return false
    end

    -- Protezione Safehouse altrui in Multiplayer (esclusi Admin/Staff in MP)
    local isMpStaff = (type(isClient) == "function" and isClient() == true and BlueprintLearner.isPrivilegedPlayer(playerObj))
    if not BlueprintLearner.isBuildCheatActive(playerObj) and not isMpStaff then
        if BlueprintLearner.isSquareProtectedByOtherSafehouse(square, playerObj) then
            return false
        end
    end

    -- Non costruire sopra veicoli presenti sulla casella
    local okVeh, vehIntersecting = pcall(function()
        return square.isVehicleIntersecting and square:isVehicleIntersecting() or false
    end)
    if okVeh and vehIntersecting then
        return false
    end

    -- Non costruire su scale o acqua profonda
    local okStairs, hasStairs = pcall(function()
        return (square.HasStairs and square:HasStairs()) or false
    end)
    if okStairs and hasStairs then
        return false
    end

    local currentSprite = self:getSprite()
    local cat = self.schema.category

    if cat == "Floors" then
        if squareAlreadyHasSprite(square, currentSprite) then
            return false
        end
        if not BlueprintLearner.canIgnoreMaterials(playerObj) and not hasUpperFloorSupport(square) then
            return false
        end
    elseif cat == "Walls" or cat == "Fences" then
        local okFloor, solidFloor = pcall(function()
            return square:getZ() == 0 or (square.TreatAsSolidFloor and square:TreatAsSolidFloor())
        end)
        if not okFloor or not solidFloor then
            return false
        end
        local effectiveNorth = resolveEffectiveNorth(currentSprite, self.north == true)
        if squareAlreadyHasEdgeStructure(square, effectiveNorth, cat) then
            return false
        end
    else
        -- SignsAndDecor
        if squareAlreadyHasSprite(square, currentSprite) then
            return false
        end
        if not self.schema.isWallAttached then
            local okFloor, solidFloor = pcall(function()
                return square:getZ() == 0 or (square.TreatAsSolidFloor and square:TreatAsSolidFloor())
            end)
            if not okFloor or not solidFloor then
                return false
            end
            if self.schema.hasCollision then
                local okFree, isBlocked = pcall(function()
                    return square:isSolid() or square:isSolidTrans()
                end)
                if okFree and isBlocked then
                    return false
                end
            end
        end
    end

    if not self:haveMaterial(square) then
        return false
    end

    local check = BlueprintLearner.checkBuildRequirements(playerObj, square, self.schema)
    return check.canBuild == true
end

function ISLearnedStructure:render(x, y, z, square)
    ISBuildingObject.render(self, x, y, z, square)
end

-- ============================================================================
-- CALCOLO SALUTE CON BONUS SKILL & EROGAZIONE XP
-- ============================================================================

function ISLearnedStructure:getHealth()
    local base = tonumber(self.schema and self.schema.maxHealth) or 300
    local playerObj = self:getPlayerObj()
    if not playerObj or not self.schema or not self.schema.skills then
        return base
    end

    local bonus = 0
    local primary = self.schema.skills[1]
    if primary then
        local perkObj = BlueprintLearner.resolvePerk(primary.perk, primary.level)
        if perkObj and playerObj.getPerkLevel then
            local okLvl, lvl = pcall(function() return playerObj:getPerkLevel(perkObj) end)
            if okLvl and type(lvl) == "number" then
                bonus = lvl * 50
            end
        end
    end
    return base + bonus
end

local function awardStructureXP(playerObj, schema)
    if not playerObj or not schema or type(schema.skills) ~= "table" then
        return
    end
    for i = 1, #schema.skills do
        local req = schema.skills[i]
        local perkObj = BlueprintLearner.resolvePerk(req.perk, req.level)
        if perkObj then
            local xpAmount = math.max(3, (tonumber(req.level) or 3) * 1.5)
            pcall(function()
                if type(addXp) == "function" and isClient and isClient() then
                    addXp(playerObj, perkObj, xpAmount)
                elseif playerObj.getXp then
                    playerObj:getXp():AddXP(perkObj, xpAmount)
                end
            end)
        end
    end
end

-- ============================================================================
-- CREAZIONE OGGETTO NEL MONDO & SINCRONIZZAZIONE MULTIPLAYER CRITICA
-- ============================================================================

function ISLearnedStructure:create(x, y, z, north, sprite)
    local cell = getCell()
    if not cell or not sprite or not self.schema then
        return
    end

    local sq = cell:getGridSquare(x, y, z)
    if not sq and self.schema.category == "Floors" and cell.createNewGridSquare then
        pcall(function()
            sq = cell:createNewGridSquare(x, y, z, true)
        end)
    end
    if not sq then
        return
    end

    local playerObj = self:getPlayerObj()
    if not playerObj then
        return
    end

    -- Ricontrolla requisiti immediatamente prima della costruzione per evitare race condition
    local check = BlueprintLearner.checkBuildRequirements(playerObj, sq, self.schema)
    if not check.canBuild then
        return
    end

    local isMpStaff = (type(isClient) == "function" and isClient() == true and BlueprintLearner.isPrivilegedPlayer(playerObj))
    if not BlueprintLearner.isBuildCheatActive(playerObj) and not isMpStaff then
        if BlueprintLearner.isSquareProtectedByOtherSafehouse(sq, playerObj) then
            return
        end
    end

    -- Consuma materiali (saltato automaticamente se AdminNoMaterialsRequired o BuildCheat e' attivo)
    BlueprintLearner.consumeBuildMaterials(playerObj, sq, self.schema)

    local cat = self.schema.category
    self.javaObject = nil

    if cat == "Floors" then
        pcall(function()
            if sq.EnsureSurroundNotNull then
                sq:EnsureSurroundNotNull()
            end
        end)

        local okFloor, floorObj = pcall(function()
            return sq:addFloor(sprite)
        end)
        if okFloor and floorObj then
            self.javaObject = floorObj
        else
            local sprObj = getSprite(sprite)
            self.javaObject = IsoObject.new(cell, sq, sprObj)
            sq:AddTileObject(self.javaObject)
        end

        pcall(function()
            local md = self.javaObject:getModData()
            md.BlueprintLearner_Built = true
            md.BlueprintLearner_Key = self.schema.key
        end)

        -- Sincronizzazione Multiplayer: invia il nuovo pavimento al server e agli altri client
        pcall(function()
            self.javaObject:transmitCompleteItemToServer()
        end)

    elseif cat == "SignsAndDecor" and not self.schema.hasCollision then
        -- Insegna murale / poster / tappeto / decorazione senza collisione fisica
        local sprObj = getSprite(sprite)
        self.javaObject = IsoObject.new(cell, sq, sprObj)

        pcall(function()
            if self.javaObject.setName then
                self.javaObject:setName(self.name)
            end
            local md = self.javaObject:getModData()
            md.BlueprintLearner_Built = true
            md.BlueprintLearner_Key = self.schema.key
        end)

        sq:AddTileObject(self.javaObject)

        -- Sincronizzazione Multiplayer critica
        pcall(function()
            self.javaObject:transmitCompleteItemToServer()
        end)

    else
        -- Muri, Recinzioni e Decorazioni/Arredi solidi -> IsoThumpable completo
        local effectiveNorth = resolveEffectiveNorth(sprite, north == true)
        self.javaObject = IsoThumpable.new(cell, sq, sprite, effectiveNorth, self)

        local maxHp = self:getHealth()
        pcall(function()
            self.javaObject:setName(self.name)
            self.javaObject:setMaxHealth(maxHp)
            self.javaObject:setHealth(maxHp)
            self.javaObject:setBreakSound(self.schema.breakSound or "BreakObject")
            self.javaObject:setCanPassThrough(not self.schema.hasCollision)
            self.javaObject:setBlockAllTheSquare(cat == "SignsAndDecor" and self.schema.hasCollision == true)
            self.javaObject:setIsThumpable(self.schema.hasCollision == true)
            self.javaObject:setCanBarricade(cat == "Walls" and not self.schema.isHoppable)
            self.javaObject:setThumpDmg(8)

            if self.javaObject.setIsDismantable then
                self.javaObject:setIsDismantable(true)
            end

            if self.schema.isHoppable then
                if self.javaObject.setHoppable then
                    self.javaObject:setHoppable(true)
                elseif self.javaObject.setIsHoppable then
                    self.javaObject:setIsHoppable(true)
                end
            end

            -- Salva materiali anche nel ModData dell'IsoThumpable per supporto allo smontaggio
            local objModData = self.javaObject:getModData()
            objModData.BlueprintLearner_Built = true
            objModData.BlueprintLearner_Key = self.schema.key
            for k, v in pairs(self.modData) do
                objModData[k] = v
            end
        end)

        sq:AddSpecialObject(self.javaObject)

        -- Sincronizzazione Multiplayer critica: rende permanente l'oggetto sul server
        -- e lo trasmette in tempo reale a tutti i client connessi
        pcall(function()
            self.javaObject:transmitCompleteItemToServer()
        end)

        if cat == "Walls" and buildUtil and buildUtil.checkCorner then
            pcall(function()
                buildUtil.checkCorner(x, y, z, effectiveNorth, self, self.javaObject)
            end)
        end
    end

    -- Ricalcola proprieta' casella, visione (BlockSight), stanze interne e illuminazione
    pcall(function() sq:RecalcProperties() end)
    pcall(function() sq:RecalcAllWithNeighbours(true) end)
    if triggerEvent and self.javaObject then
        pcall(triggerEvent, "OnObjectAdded", self.javaObject)
    end

    -- Conferisci XP al personaggio
    awardStructureXP(playerObj, self.schema)

    -- Notifica il server per validazione anti-cheat e logging amministrativo
    if isClient and isClient() and type(sendClientCommand) == "function" then
        pcall(sendClientCommand, playerObj, BlueprintLearner.MOD_ID, "BuildStructure", {
            x = x,
            y = y,
            z = z,
            north = (north == true),
            sprite = sprite,
            spriteKey = self.schema.key,
            category = self.schema.category,
            displayName = self.schema.displayName,
        })
    end
end

-- ============================================================================
-- COSTRUTTORE ISLearnedStructure:new(playerNum, schema)
-- ============================================================================

function ISLearnedStructure:new(playerNum, schema)
    local o = {}
    setmetatable(o, self)
    self.__index = self
    o:init()

    local cleanSchema = BlueprintLearner.deepCopySchema(schema)
    local westSpr = cleanSchema.westSprite or cleanSchema.northSprite or cleanSchema.sourceSprite
    local northSpr = cleanSchema.northSprite or westSpr

    o.player = playerNum or 0
    o.character = getSpecificPlayer and getSpecificPlayer(o.player) or nil
    o.schema = cleanSchema
    o.name = cleanSchema.displayName or "Struttura"

    o.westSprite = westSpr
    o:setSprite(westSpr)
    o:setNorthSprite(northSpr)

    if cleanSchema.category == "SignsAndDecor" and not cleanSchema.isWallAttached then
        if cleanSchema.eastSprite then
            o:setEastSprite(cleanSchema.eastSprite)
        end
        if cleanSchema.southSprite then
            o:setSouthSprite(cleanSchema.southSprite)
        end
    end

    o.corner = cleanSchema.cornerSprite
    o.isWallLike = (cleanSchema.category == "Walls" or cleanSchema.category == "Fences")
    o.canBarricade = (cleanSchema.category == "Walls" and not cleanSchema.isHoppable)
    o.canPassThrough = not cleanSchema.hasCollision
    o.blockAllTheSquare = (cleanSchema.category == "SignsAndDecor" and cleanSchema.hasCollision == true)
    o.isThumpable = (cleanSchema.hasCollision == true)
    o.hoppable = (cleanSchema.isHoppable == true)
    o.dismantable = true
    o.canBeAlwaysPlaced = (cleanSchema.category == "Floors" or cleanSchema.isWallAttached == true)

    -- Evita blocchi dovuti a ID martelli differenti tra B41, B42 e mod:
    -- tutti i controlli strumenti/materiali sono gestiti dal sistema unificato dello schema
    o.noNeedHammer = true

    if cleanSchema.materialKind == "Metal" then
        o.actionAnim = "BlowTorch"
        o.craftingBank = "BlowTorch"
    else
        o.actionAnim = "Loot"
        o.craftingBank = "Hammering"
    end

    if o.character and BlueprintLearner.canIgnoreMaterials(o.character) then
        o.maxTime = 1
    else
        o.maxTime = 160 + ((cleanSchema.skills and cleanSchema.skills[1] and cleanSchema.skills[1].level or 3) * 20)
    end

    -- Popola modData standard (need:* / use:* / xp:*) per compatibilita' con smontaggio vanilla
    local scaledMats = BlueprintLearner.getScaledMaterials(cleanSchema)
    for i = 1, #scaledMats do
        local m = scaledMats[i]
        if m.isToolUses then
            o.modData["use:" .. m.fullType] = tostring(m.count)
        else
            o.modData["need:" .. m.fullType] = tostring(m.count)
        end
    end
    if cleanSchema.skills then
        for i = 1, #cleanSchema.skills do
            local s = cleanSchema.skills[i]
            local _, resolvedName = BlueprintLearner.resolvePerk(s.perk, s.level)
            o.modData["xp:" .. resolvedName] = 5
        end
    end

    return o
end

return ISLearnedStructure
