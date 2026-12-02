-- ============================================================================
-- BlueprintLearner_Shared.lua
-- Motore condiviso Client/Server (SP & MP, Build 41 & Build 42) per analisi
-- data-driven degli sprite, deduzione skill/materiali, opzioni Sandbox e
-- utilita' di validazione/consumo materiali.
-- ============================================================================

BlueprintLearner = BlueprintLearner or {}
if BlueprintLearner._SHARED_LOADED then
    return BlueprintLearner
end
BlueprintLearner._SHARED_LOADED = true

BlueprintLearner.MOD_ID = "BlueprintLearner"
BlueprintLearner.VERSION = "1.0.0"

BlueprintLearner.CATEGORIES = {
    WALLS = "Walls",
    FLOORS = "Floors",
    FENCES = "Fences",
    SIGNS_DECOR = "SignsAndDecor",
}

BlueprintLearner.CATEGORY_ORDER = {
    "Walls",
    "Floors",
    "Fences",
    "SignsAndDecor",
}

BlueprintLearner._analysisCache = {}

-- Liste di item supportati per studio e scrittura (B41 + B42)
BlueprintLearner.PAPER_TYPES = {
    "Base.SheetPaper2",
    "Base.Notebook",
    "Base.Journal",
}

BlueprintLearner.PEN_TYPES = {
    "Base.Pen",
    "Base.BluePen",
    "Base.RedPen",
    "Base.GreenPen",
    "Base.Pencil",
    "Base.PenMultiColor",
    "Base.PenFancy",
    "Base.PenSpiffo",
}

-- ============================================================================
-- RILEVAMENTO BUILD & TRADUZIONI SICURE
-- ============================================================================

function BlueprintLearner.isBuild42()
    local ok, res = pcall(function()
        if getCore and getCore() and getCore().getGameVersion then
            local ver = getCore():getGameVersion()
            if ver and ver.getMajor then
                return ver:getMajor() >= 42
            end
        end
        return false
    end)
    return ok and res == true
end

function BlueprintLearner.tr(key, fallback)
    if type(getTextOrNull) == "function" then
        local ok, txt = pcall(getTextOrNull, key)
        if ok and txt and txt ~= "" and txt ~= key then
            return txt
        end
    end
    return fallback or key
end

function BlueprintLearner.getCategoryLabel(category)
    if category == "Walls" then
        return BlueprintLearner.tr("UI_BlueprintLearner_Cat_Walls", "Muri")
    elseif category == "Floors" then
        return BlueprintLearner.tr("UI_BlueprintLearner_Cat_Floors", "Pavimenti")
    elseif category == "Fences" then
        return BlueprintLearner.tr("UI_BlueprintLearner_Cat_Fences", "Recinzioni")
    elseif category == "SignsAndDecor" then
        return BlueprintLearner.tr("UI_BlueprintLearner_Cat_SignsAndDecor", "Insegne & Decorazioni")
    end
    return tostring(category or "Altro")
end

-- ============================================================================
-- OPZIONI SANDBOX
-- ============================================================================

function BlueprintLearner.requirePaperAndPen()
    local ok, val = pcall(function()
        if SandboxVars and SandboxVars.BlueprintLearner and SandboxVars.BlueprintLearner.RequirePaperAndPen ~= nil then
            return SandboxVars.BlueprintLearner.RequirePaperAndPen == true
        end
        return true
    end)
    if ok then return val end
    return true
end

function BlueprintLearner.getMaterialMultiplier()
    local ok, val = pcall(function()
        if SandboxVars and SandboxVars.BlueprintLearner and type(SandboxVars.BlueprintLearner.MaterialMultiplier) == "number" then
            local m = SandboxVars.BlueprintLearner.MaterialMultiplier
            if m < 0.1 then m = 0.1 end
            if m > 10.0 then m = 10.0 end
            return m
        end
        return 1.0
    end)
    if ok and type(val) == "number" then return val end
    return 1.0
end

function BlueprintLearner.allowTradingBlueprints()
    local ok, val = pcall(function()
        if SandboxVars and SandboxVars.BlueprintLearner and SandboxVars.BlueprintLearner.AllowTradingBlueprints ~= nil then
            return SandboxVars.BlueprintLearner.AllowTradingBlueprints == true
        end
        return true
    end)
    if ok then return val end
    return true
end

function BlueprintLearner.getSandboxOptionBool(optionName, defaultValue)
    if type(optionName) ~= "string" or optionName == "" then
        return defaultValue == true
    end
    local ok, val = pcall(function()
        if SandboxVars and SandboxVars.BlueprintLearner and SandboxVars.BlueprintLearner[optionName] ~= nil then
            return SandboxVars.BlueprintLearner[optionName] == true
        end
        return defaultValue == true
    end)
    if ok then return val end
    return defaultValue == true
end

function BlueprintLearner.isPrivilegedPlayer(playerObj)
    local onClient = (type(isClient) == "function" and isClient() == true)
    local onServer = (type(isServer) == "function" and isServer() == true)

    -- Singleplayer puro: sempre consentito al giocatore locale
    if not onClient and not onServer then
        return true
    end

    -- Client locale in Multiplayer / Co-op Host
    if onClient then
        local isLocal = (playerObj == nil)
        if playerObj and playerObj.isLocalPlayer then
            local okLoc, resLoc = pcall(function() return playerObj:isLocalPlayer() == true end)
            if okLoc then isLocal = resLoc end
        end

        if isLocal then
            if type(isAdmin) == "function" then
                local okAdm, adm = pcall(isAdmin)
                if okAdm and adm == true then
                    return true
                end
            end
            if type(isCoopHost) == "function" then
                local okHost, host = pcall(isCoopHost)
                if okHost and host == true then
                    return true
                end
            end
        end
    end

    if not playerObj then
        return false
    end

    local okStaff, isStaff = pcall(function()
        if playerObj.getAccessLevel then
            local lvl = tostring(playerObj:getAccessLevel() or ""):lower()
            if lvl == "admin" or lvl == "moderator" or lvl == "overseer" or lvl == "gm" then
                return true
            end
        end
        if playerObj.isAccessLevel then
            if playerObj:isAccessLevel("Admin") or playerObj:isAccessLevel("admin")
                or playerObj:isAccessLevel("Moderator") or playerObj:isAccessLevel("moderator")
                or playerObj:isAccessLevel("GM") or playerObj:isAccessLevel("gm")
                or playerObj:isAccessLevel("Overseer") or playerObj:isAccessLevel("overseer") then
                return true
            end
        end
        -- Supporto sistema Role di Build 42
        if playerObj.getRole then
            local role = playerObj:getRole()
            if role and role.getName then
                local rName = tostring(role:getName() or ""):lower()
                if rName == "admin" or rName == "moderator" or rName == "overseer" or rName == "gm" then
                    return true
                end
            end
        end
        return false
    end)

    return okStaff and isStaff == true
end

function BlueprintLearner.canUsePrivilegedOption(player, optionName)
    if not BlueprintLearner.getSandboxOptionBool(optionName, false) then
        return false
    end
    return BlueprintLearner.isPrivilegedPlayer(player)
end

function BlueprintLearner.canKnowAllRecipes(playerObj)
    return BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminKnowAllRecipes")
end

function BlueprintLearner.canIgnoreMaterials(playerObj)
    return BlueprintLearner.isBuildCheatActive(playerObj)
        or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminNoMaterialsRequired")
end

function BlueprintLearner.canIgnoreSkills(playerObj)
    return BlueprintLearner.isBuildCheatActive(playerObj)
        or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminIgnoreSkillRequirement")
end

-- ============================================================================
-- INTROSPEZIONE DIFENSIVA SPRITE & PROPERTYCONTAINER
-- ============================================================================

local function safeGetSprite(spriteName)
    if type(spriteName) ~= "string" or spriteName == "" then
        return nil, nil
    end
    if type(getSprite) ~= "function" then
        return nil, nil
    end

    local ok, sprite = pcall(getSprite, spriteName)
    if not ok or not sprite then
        return nil, nil
    end

    local okName, actualName = pcall(function() return sprite:getName() end)
    if not okName or actualName ~= spriteName then
        return nil, nil
    end

    local okId, spriteId = pcall(function()
        return sprite.getID and sprite:getID() or 0
    end)
    if okId and type(spriteId) == "number" and spriteId < 0 then
        return nil, nil
    end

    local okProps, props = pcall(function() return sprite:getProperties() end)
    if not okProps or not props then
        return nil, nil
    end

    -- Verifica che lo sprite esista realmente nel tileset (texture o proprieta' registrate)
    local hasRealBacking = false
    local okBacking, backingRes = pcall(function()
        if props.getPropertyNames then
            local names = props:getPropertyNames()
            if names and names:size() > 0 then
                return true
            end
        end
        if sprite.getTextureForCurrentFrame and IsoDirections and IsoDirections.N then
            if sprite:getTextureForCurrentFrame(IsoDirections.N) ~= nil then
                return true
            end
        end
        return false
    end)
    if okBacking and backingRes then
        hasRealBacking = true
    end

    if not hasRealBacking then
        return nil, nil
    end

    return sprite, props
end

local function propIs(props, flagName)
    if not props or type(flagName) ~= "string" then
        return false
    end
    local ok, res = pcall(function()
        if IsoFlagType and IsoFlagType[flagName] ~= nil then
            if props:Is(IsoFlagType[flagName]) then
                return true
            end
        end
        return props:Is(flagName) == true
    end)
    return ok and res == true
end

local function propVal(props, key)
    if not props or type(key) ~= "string" then
        return nil
    end
    local ok, val = pcall(function()
        return props:Val(key)
    end)
    if ok and type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

BlueprintLearner.safeGetSprite = safeGetSprite
BlueprintLearner.propIs = propIs
BlueprintLearner.propVal = propVal

-- ============================================================================
-- RISOLUZIONE DINAMICA ITEM & PERK (COMPATIBILITA' B41 / B42 / MODS)
-- ============================================================================

function BlueprintLearner.itemExistsInScripts(fullType)
    if type(fullType) ~= "string" or fullType == "" then
        return false
    end
    local ok, found = pcall(function()
        local sm = (ScriptManager and ScriptManager.instance) or (getScriptManager and getScriptManager())
        if not sm then return true end
        if sm.FindItem then
            return sm:FindItem(fullType) ~= nil
        elseif sm.getItem then
            return sm:getItem(fullType) ~= nil
        end
        return true
    end)
    return ok and found == true
end

function BlueprintLearner.resolveExistingItem(candidates, defaultFallback)
    if type(candidates) == "table" then
        for i = 1, #candidates do
            local candidate = candidates[i]
            if BlueprintLearner.itemExistsInScripts(candidate) then
                return candidate
            end
        end
    end
    return defaultFallback or (type(candidates) == "table" and candidates[1]) or "Base.Plank"
end

function BlueprintLearner.hasValidPerk(perkName)
    if type(perkName) ~= "string" or not Perks then
        return false
    end
    local ok, valid = pcall(function()
        local p = Perks[perkName]
        if not p and Perks.FromString then
            p = Perks.FromString(perkName)
        end
        if not p then
            return false
        end
        if Perks.MAX and p == Perks.MAX then
            return false
        end
        return true
    end)
    return ok and valid == true
end

function BlueprintLearner.resolvePerk(perkName, requestedLevel)
    local lvl = tonumber(requestedLevel) or 1
    if perkName == "Masonry" and not BlueprintLearner.hasValidPerk("Masonry") then
        -- Fallback Build 41: Masonry -> Woodwork liv. 7 (o superiore)
        local fallbackLvl = math.max(7, lvl)
        return Perks and Perks.Woodwork or nil, "Woodwork", fallbackLvl
    end

    local ok, perkObj = pcall(function()
        if not Perks then return nil end
        local p = Perks[perkName]
        if not p and Perks.FromString then
            p = Perks.FromString(perkName)
        end
        if Perks.MAX and p == Perks.MAX then
            return nil
        end
        return p
    end)
    if ok and perkObj then
        return perkObj, perkName, lvl
    end
    return Perks and Perks.Woodwork or nil, "Woodwork", lvl
end

function BlueprintLearner.getPerkDisplayName(perkName)
    local perkObj, resolvedName = BlueprintLearner.resolvePerk(perkName, 1)
    if perkObj and PerkFactory and PerkFactory.getPerk then
        local ok, label = pcall(function()
            local pf = PerkFactory.getPerk(perkObj)
            return pf and pf:getName() or nil
        end)
        if ok and label and label ~= "" then
            return label
        end
    end
    if resolvedName == "Woodwork" then return "Carpenteria" end
    if resolvedName == "MetalWelding" then return "Lavorazione Metalli" end
    if resolvedName == "Electricity" then return "Elettricita'" end
    if resolvedName == "Masonry" then return "Muratura" end
    return tostring(resolvedName or perkName)
end

function BlueprintLearner.getItemDisplayName(fullType)
    if type(fullType) ~= "string" then
        return "Oggetto"
    end
    local ok, name = pcall(function()
        if getItemNameFromFullType then
            local n = getItemNameFromFullType(fullType)
            if n and n ~= "" and n ~= fullType then
                return n
            end
        end
        local sm = (ScriptManager and ScriptManager.instance) or (getScriptManager and getScriptManager())
        if sm and sm.FindItem then
            local scriptItem = sm:FindItem(fullType)
            if scriptItem and scriptItem.getDisplayName then
                return scriptItem:getDisplayName()
            end
        end
        return nil
    end)
    if ok and name and name ~= "" then
        return name
    end
    return fullType:gsub("^Base%.", "")
end

-- ============================================================================
-- CLASSIFICAZIONE CATEGORIA & FILTRI DI ESCLUSIONE SPRITE
-- ============================================================================

local EXCLUDED_PREFIXES = {
    "invisible_",
    "blends_natural_",
    "blends_grassoverlays",
    "blends_streetoverlays",
    "d_wallcracks_",
    "d_floorleaves_",
    "d_generic_",
    "d_plants_",
    "e_newgrass_",
    "vegetation_",
    "floors_burnt_",
    "walls_burnt_",
    "overlay_blood_",
    "overlay_grime_",
    "overlay_messages_",
    "brokenglass_",
    "trash_",
    "fire_",
    "water_",
    "camping_01_4",
    "camping_01_5",
    "camping_01_6",
}

local EXCLUDED_KEYWORDS = {
    "bedrock",
    "corpse",
    "skeleton",
    "blood",
    "rubble",
    "shattered",
    "destroyed",
    "damaged",
    "burnt",
    "cobweb",
    "graffiti_damage",
}

local COMPLEX_APPLIANCE_KEYWORDS = {
    "appliances_refrigeration",
    "appliances_cooking",
    "appliances_laundry",
    "appliances_ television",
    "appliances_television",
    "appliances_radio",
    "fixtures_sinks",
    "fixtures_bathroom",
    "furniture_bedding",
    "vehicles_",
    "iso_cursor",
}

local function containsAny(haystack, list)
    if not haystack then return false end
    for i = 1, #list do
        if haystack:find(list[i], 1, true) then
            return true
        end
    end
    return false
end

local function startsWithAny(haystack, prefixes)
    if not haystack then return false end
    for i = 1, #prefixes do
        local p = prefixes[i]
        if haystack:sub(1, #p) == p then
            return true
        end
    end
    return false
end

local function isExcludedSprite(sprite, props, lowerName)
    if startsWithAny(lowerName, EXCLUDED_PREFIXES) then
        return true
    end
    if containsAny(lowerName, EXCLUDED_KEYWORDS) then
        return true
    end
    if containsAny(lowerName, COMPLEX_APPLIANCE_KEYWORDS) then
        return true
    end

    -- Escludi bedrock / oggetti indistruttibili
    if propIs(props, "unbreakable") or propIs(props, "immortal") or propIs(props, "Bedrock") then
        return true
    end

    -- Escludi porte incernierate, porte garage e finestre apribili complesse
    if propIs(props, "doorN") or propIs(props, "doorW")
        or propIs(props, "DoorWallN") or propIs(props, "DoorWallW")
        or propIs(props, "GarageDoor") or propIs(props, "open") then
        return true
    end
    if (propIs(props, "WindowN") or propIs(props, "WindowW"))
        and not (lowerName:find("railing", 1, true) or lowerName:find("fence", 1, true) or lowerName:find("half", 1, true)) then
        return true
    end

    -- Escludi scale / tetti inclinati complessi / alberi / acqua
    if propIs(props, "StairsBN") or propIs(props, "StairsMN") or propIs(props, "StairsTN")
        or propIs(props, "StairsBW") or propIs(props, "StairsMW") or propIs(props, "StairsTW")
        or propIs(props, "water") or propIs(props, "tree") or propIs(props, "vegitation") then
        return true
    end

    local isoType = propVal(props, "IsoType")
    if isoType and (isoType == "IsoDoor" or isoType == "IsoWindow" or isoType == "IsoTree"
        or isoType == "IsoStove" or isoType == "IsoTelevision" or isoType == "IsoRadio"
        or isoType == "IsoJukebox" or isoType == "IsoGenerator") then
        return true
    end

    -- Se e' un arredo solido multi-tile (es. divano 2x1, bancone multiplo con container),
    -- escludilo per evitare meta'-mobili rotti, lasciando pero' passare insegne/banner murali!
    local isWallAttached = propIs(props, "attachedN") or propIs(props, "attachedW")
        or (propVal(props, "MoveType") == "WallObject")
    if not isWallAttached then
        local okGrid, isMultiTile = pcall(function()
            if sprite.getSpriteGrid then
                local grid = sprite:getSpriteGrid()
                if grid and (grid:getWidth() > 1 or grid:getHeight() > 1) then
                    return true
                end
            end
            return false
        end)
        if okGrid and isMultiTile then
            return true
        end
        -- Escludi contenitori funzionali complessi se non semplici decorazioni
        if propIs(props, "container") then
            return true
        end
    end

    return false
end

local function classifySpriteCategory(sprite, props, lowerName)
    if isExcludedSprite(sprite, props, lowerName) then
        return nil
    end

    local isSolidFloor = propIs(props, "solidfloor")
    local startsFloors = (lowerName:sub(1, 7) == "floors_")
    local isRug = lowerName:find("floors_rugs", 1, true) or (propVal(props, "MoveType") == "Rug")

    -- 1. FLOORS (Pavimenti solidi)
    if isSolidFloor or (startsFloors and not isRug and not lowerName:find("overlay", 1, true)) then
        return BlueprintLearner.CATEGORIES.FLOORS
    end

    -- 2. FENCES (Recinzioni basse scavalcabili, ringhiere, reti e recinzioni alte)
    local isHoppable = propIs(props, "HoppableN") or propIs(props, "HoppableW")
        or propIs(props, "HopFenceN") or propIs(props, "HopFenceW")
        or (propVal(props, "FenceTypeLow") ~= nil)
    local isFenceHigh = (propVal(props, "FenceTypeHigh") ~= nil)
    local hasFenceName = lowerName:find("fencing", 1, true)
        or lowerName:find("railing", 1, true)
        or lowerName:find("handrail", 1, true)
        or lowerName:find("guardrail", 1, true)
        or lowerName:find("balustrade", 1, true)
        or lowerName:find("_fence", 1, true)
        or lowerName:find("fence_", 1, true)
    local hasEdgeCollide = propIs(props, "collideN") or propIs(props, "collideW")
        or propIs(props, "WallN") or propIs(props, "WallW")
        or propIs(props, "WallNW") or propIs(props, "WallSE")

    if isHoppable or isFenceHigh or (hasFenceName and (hasEdgeCollide or propIs(props, "solidtrans"))) then
        return BlueprintLearner.CATEGORIES.FENCES
    end

    -- 3. WALLS (Muri pieni, mezze pareti, colonne d'angolo)
    local isWall = propIs(props, "WallN") or propIs(props, "WallW")
        or propIs(props, "WallNW") or propIs(props, "WallSE")
    if isWall then
        return BlueprintLearner.CATEGORIES.WALLS
    end

    -- 4. SIGNS & DECOR (Insegne murali/stradali, poster, quadri, tappeti, statue, decorazioni)
    local moveType = propVal(props, "MoveType")
    local customName = (propVal(props, "CustomName") or ""):lower()
    local groupName = (propVal(props, "GroupName") or ""):lower()

    local isAttached = propIs(props, "attachedN") or propIs(props, "attachedW")
    local isWallObj = (moveType == "WallObject")
    local isSimpleMoveable = (moveType == "SimpleObject" or moveType == "FloorObject" or moveType == "Rug")
    local hasDecorKeywords = isRug
        or lowerName:find("sign", 1, true)
        or lowerName:find("poster", 1, true)
        or lowerName:find("banner", 1, true)
        or lowerName:find("painting", 1, true)
        or lowerName:find("walls_decoration", 1, true)
        or lowerName:find("street_decoration", 1, true)
        or lowerName:find("location_shop", 1, true)
        or lowerName:find("location_restaurant", 1, true)
        or lowerName:find("location_entertainment", 1, true)
        or lowerName:find("location_community", 1, true)
        or lowerName:find("location_business", 1, true)
        or lowerName:find("furniture_decorative", 1, true)
        or lowerName:find("lighting_outdoor", 1, true)
        or lowerName:find("lighting_indoor", 1, true)
        or lowerName:find("recreation_", 1, true)
        or customName:find("sign", 1, true)
        or customName:find("poster", 1, true)
        or customName:find("painting", 1, true)
        or customName:find("banner", 1, true)
        or customName:find("plaque", 1, true)
        or customName:find("clock", 1, true)
        or customName:find("flag", 1, true)
        or customName:find("decoration", 1, true)
        or customName:find("statue", 1, true)
        or customName:find("ornament", 1, true)
        or customName:find("neon", 1, true)
        or groupName:find("sign", 1, true)

    if isAttached or isWallObj or isSimpleMoveable or hasDecorKeywords then
        return BlueprintLearner.CATEGORIES.SIGNS_DECOR
    end

    return nil
end

-- ============================================================================
-- RILEVAMENTO AUTOMATICO ORIENTAMENTO (WEST / NORTH + 4 DIREZIONI)
-- ============================================================================

local function detectSpriteAxis(props, category)
    local facing = propVal(props, "Facing")
    if category == "Walls" or category == "Fences" then
        local hasN = propIs(props, "WallN") or propIs(props, "collideN")
            or propIs(props, "HoppableN") or propIs(props, "HopFenceN")
        local hasW = propIs(props, "WallW") or propIs(props, "collideW")
            or propIs(props, "HoppableW") or propIs(props, "HopFenceW")
        local isNW = propIs(props, "WallNW") or (hasN and hasW)
        local isSE = propIs(props, "WallSE")
        if isNW then return "NW" end
        if isSE then return "SE" end
        if hasW and not hasN then return "W" end
        if hasN and not hasW then return "N" end
    end

    if propIs(props, "attachedW") and not propIs(props, "attachedN") then
        return "W"
    end
    if propIs(props, "attachedN") and not propIs(props, "attachedW") then
        return "N"
    end

    if facing == "W" or facing == "N" or facing == "E" or facing == "S" then
        return facing
    end

    if propIs(props, "collideW") and not propIs(props, "collideN") then
        return "W"
    end
    if propIs(props, "collideN") and not propIs(props, "collideW") then
        return "N"
    end

    return nil
end

local function areSpritesCompatiblePair(propsA, propsB, catA, catB)
    if catA ~= catB then
        return false
    end
    -- Se entrambi definiscono GroupName o Material, assicurati che appartengano allo stesso stile
    local grpA = propVal(propsA, "GroupName")
    local grpB = propVal(propsB, "GroupName")
    if grpA and grpB and grpA ~= grpB then
        return false
    end
    local matA = propVal(propsA, "Material")
    local matB = propVal(propsB, "Material")
    if matA and matB and matA ~= matB then
        return false
    end
    return true
end

local function detectOrientationPair(spriteName, props, category)
    local westSprite = spriteName
    local northSprite = spriteName
    local eastSprite = nil
    local southSprite = nil
    local cornerSprite = nil

    if category == "Floors" then
        return westSprite, northSprite, nil, nil, nil
    end

    local baseName, idxStr = spriteName:match("^(.*)_(-?%d+)$")
    local idx = tonumber(idxStr)
    if not baseName or idx == nil then
        return westSprite, northSprite, nil, nil, nil
    end

    local axis = detectSpriteAxis(props, category)

    local function inspectNeighbor(offset)
        local nIdx = idx + offset
        if nIdx < 0 then return nil, nil, nil end
        local candName = baseName .. "_" .. tostring(nIdx)
        local candSprite, candProps = safeGetSprite(candName)
        if not candSprite or not candProps then
            return nil, nil, nil
        end
        local candCat = classifySpriteCategory(candSprite, candProps, candName:lower())
        if not areSpritesCompatiblePair(props, candProps, category, candCat) then
            return nil, nil, nil
        end
        local candAxis = detectSpriteAxis(candProps, candCat)
        return candName, candProps, candAxis
    end

    -- Caso speciale: il giocatore ha cliccato l'angolo NW di un muro (tipicamente idx = W+2, N+1)
    if axis == "NW" and (category == "Walls" or category == "Fences") then
        local candWName, _, candWAxis = inspectNeighbor(-2)
        local candNName, _, candNAxis = inspectNeighbor(-1)
        if candWName and candNName and candWAxis == "W" and candNAxis == "N" then
            cornerSprite = spriteName
            return candWName, candNName, nil, nil, cornerSprite
        end
    end

    if axis == "W" then
        westSprite = spriteName
        -- Nei tileset PZ standard, se W e' a idx, N e' quasi sempre a idx + 1 (altrimenti idx - 1)
        local offsets = { 1, -1 }
        for _, off in ipairs(offsets) do
            local candName, _, candAxis = inspectNeighbor(off)
            if candName and candAxis == "N" then
                northSprite = candName
                break
            end
        end
        -- Controlla se esiste il pilastro d'angolo NW a idx + 2
        if category == "Walls" then
            local nwName, _, nwAxis = inspectNeighbor(2)
            if nwName and nwAxis == "NW" then
                cornerSprite = nwName
            end
        end
    elseif axis == "N" then
        northSprite = spriteName
        -- Nei tileset PZ standard, se N e' a idx, W e' quasi sempre a idx - 1 (altrimenti idx + 1)
        local offsets = { -1, 1 }
        for _, off in ipairs(offsets) do
            local candName, _, candAxis = inspectNeighbor(off)
            if candName and candAxis == "W" then
                westSprite = candName
                break
            end
        end
        if category == "Walls" then
            local nwName, _, nwAxis = inspectNeighbor(1)
            if nwName and nwAxis == "NW" then
                cornerSprite = nwName
            end
        end
    end

    -- Per arredi / insegne a 4 direzioni (Facing = W/N/E/S, non attaccati al bordo muro)
    local isWallEdge = propIs(props, "attachedN") or propIs(props, "attachedW")
        or category == "Walls" or category == "Fences"
    if not isWallEdge and (axis == "W" or axis == "N" or axis == "E" or axis == "S") then
        local foundDirs = { [axis] = spriteName }
        for off = -3, 3 do
            if off ~= 0 then
                local candName, _, candAxis = inspectNeighbor(off)
                if candName and candAxis and not foundDirs[candAxis] then
                    foundDirs[candAxis] = candName
                end
            end
        end
        westSprite = foundDirs["W"] or foundDirs["S"] or foundDirs["N"] or foundDirs["E"] or spriteName
        northSprite = foundDirs["N"] or foundDirs["E"] or westSprite
        if foundDirs["E"] and foundDirs["E"] ~= northSprite then
            eastSprite = foundDirs["E"]
        end
        if foundDirs["S"] and foundDirs["S"] ~= westSprite then
            southSprite = foundDirs["S"]
        end
    end

    return westSprite, northSprite, eastSprite, southSprite, cornerSprite
end

-- ============================================================================
-- GENERAZIONE NOME LEGGIBILE E DEDUZIONE SKILL + MATERIALI
-- ============================================================================

local GENERIC_CUSTOM_NAMES = {
    ["wall"] = true,
    ["floor"] = true,
    ["fence"] = true,
    ["object"] = true,
    ["moveable object"] = true,
    ["sign"] = true,
    ["decoration"] = true,
}

local function titleCaseClean(raw)
    if not raw or raw == "" then return "Struttura" end
    local s = raw:gsub("_", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local words = {}
    for w in s:gmatch("%S+") do
        -- Ignora codici numerici di indice tilesheet tipo "01", "02"
        if not w:match("^0%d$") then
            local first = w:sub(1, 1):upper()
            local rest = w:sub(2):lower()
            words[#words + 1] = first .. rest
        end
    end
    if #words == 0 then
        return "Struttura"
    end
    return table.concat(words, " ")
end

local function buildReadableDisplayName(canonicalSprite, props, category)
    local groupName = propVal(props, "GroupName")
    local customName = propVal(props, "CustomName")
    local baseName, idxStr = canonicalSprite:match("^(.*)_(-?%d+)$")
    local suffixVariant = idxStr and (" (#" .. idxStr .. ")") or ""

    if groupName and customName then
        local combined = groupName .. " " .. customName
        if GENERIC_CUSTOM_NAMES[combined:lower()] then
            return titleCaseClean(baseName or canonicalSprite) .. suffixVariant
        end
        return combined .. suffixVariant
    elseif customName and not GENERIC_CUSTOM_NAMES[customName:lower()] then
        return customName .. suffixVariant
    elseif groupName and not GENERIC_CUSTOM_NAMES[groupName:lower()] then
        local catLabel = BlueprintLearner.getCategoryLabel(category)
        return groupName .. " - " .. catLabel .. suffixVariant
    end

    local cleaned = (baseName or canonicalSprite)
        :gsub("^location_", "")
        :gsub("^walls_", "")
        :gsub("^floors_", "")
        :gsub("^fencing_", "")
        :gsub("^fixtures_", "")
        :gsub("^street_decoration_", "")
        :gsub("^walls_decoration_", "")

    local catPrefix = ""
    if category == "Walls" then catPrefix = "Muro "
    elseif category == "Floors" then catPrefix = "Pavimento "
    elseif category == "Fences" then catPrefix = "Recinzione "
    elseif category == "SignsAndDecor" then catPrefix = "Decorazione "
    end

    return catPrefix .. titleCaseClean(cleaned) .. suffixVariant
end

local function deduceMaterialAndSkills(spriteName, props, category)
    local tokens = table.concat({
        spriteName:lower(),
        (propVal(props, "Material") or ""):lower(),
        (propVal(props, "Material2") or ""):lower(),
        (propVal(props, "Material3") or ""):lower(),
        (propVal(props, "WallType") or ""):lower(),
        (propVal(props, "FloorMaterial") or ""):lower(),
        (propVal(props, "FootstepMaterial") or ""):lower(),
        (propVal(props, "CustomName") or ""):lower(),
        (propVal(props, "GroupName") or ""):lower(),
    }, " ")

    local isMetal = containsAny(tokens, {
        "metal", "steel", "iron", "chainlink", "wire", "corrugated",
        "wrought", "hangar", "industrial", "pole", "roadsign", "traffic",
        "chrome", "aluminum", "aluminium", "locker", "trailer",
    })

    local isMasonry = not isMetal and containsAny(tokens, {
        "brick", "stone", "concrete", "cinderblock", "masonry", "marble",
        "cobble", "granite", "cement", "pavement", "asphalt", "slate",
        "terracotta", "ceramic", "tilesandstone",
    })

    local isPlastered = containsAny(tokens, {
        "plaster", "drywall", "painted", "wallpaper", "interior_house",
        "commercial", "hospital", "diner", "office", "stucco",
    })

    local isLit = propIs(props, "light")
        or (propVal(props, "LightR") ~= nil)
        or (propVal(props, "lightR") ~= nil)
        or containsAny(tokens, {
            "neon", "light", "lamp", "lantern", "illuminated",
            "open_sign", "electronic", "led", "arcade", "jukebox",
        })

    local skills = {}
    local materials = {}
    local materialKind = "Wood"
    local baseHealth = 300
    local breakSound = "BreakObject"

    local function addMaterial(fullType, count, isToolUses)
        if not fullType or count <= 0 then return end
        for i = 1, #materials do
            if materials[i].fullType == fullType and materials[i].isToolUses == (isToolUses == true) then
                materials[i].count = materials[i].count + count
                return
            end
        end
        materials[#materials + 1] = {
            fullType = fullType,
            count = count,
            isToolUses = (isToolUses == true),
        }
    end

    if isMetal then
        materialKind = "Metal"
        breakSound = "MetalBarBreak"
        if category == "Walls" then
            skills[#skills + 1] = { perk = "MetalWelding", level = 5 }
            addMaterial("Base.SheetMetal", 2, false)
            addMaterial(BlueprintLearner.resolveExistingItem({ "Base.MetalPipe", "Base.MetalBar" }, "Base.MetalPipe"), 2, false)
            addMaterial("Base.Screws", 3, false)
            addMaterial("Base.BlowTorch", 4, true)
            baseHealth = 650
        elseif category == "Fences" then
            local isHigh = (propVal(props, "FenceTypeHigh") ~= nil) or (not propIs(props, "HoppableN") and not propIs(props, "HoppableW") and tokens:find("high", 1, true))
            skills[#skills + 1] = { perk = "MetalWelding", level = isHigh and 5 or 3 }
            if tokens:find("wire", 1, true) or tokens:find("chainlink", 1, true) then
                addMaterial(BlueprintLearner.resolveExistingItem({ "Base.Wire", "Base.SmallSheetMetal" }, "Base.SmallSheetMetal"), 2, false)
                addMaterial(BlueprintLearner.resolveExistingItem({ "Base.MetalPipe", "Base.MetalBar" }, "Base.MetalPipe"), 2, false)
            else
                addMaterial("Base.SmallSheetMetal", 2, false)
                addMaterial(BlueprintLearner.resolveExistingItem({ "Base.MetalBar", "Base.MetalPipe" }, "Base.MetalBar"), 2, false)
            end
            addMaterial("Base.Screws", 2, false)
            addMaterial("Base.BlowTorch", 3, true)
            baseHealth = isHigh and 550 or 350
        elseif category == "Floors" then
            skills[#skills + 1] = { perk = "MetalWelding", level = 3 }
            addMaterial("Base.SmallSheetMetal", 2, false)
            addMaterial("Base.Screws", 2, false)
            addMaterial("Base.BlowTorch", 2, true)
            baseHealth = 450
        else
            -- SignsAndDecor metalliche
            skills[#skills + 1] = { perk = "MetalWelding", level = isLit and 4 or 3 }
            addMaterial("Base.SmallSheetMetal", 2, false)
            addMaterial(BlueprintLearner.resolveExistingItem({ "Base.MetalBar", "Base.MetalPipe" }, "Base.MetalBar"), 1, false)
            addMaterial("Base.Screws", 2, false)
            addMaterial("Base.BlowTorch", 2, true)
            baseHealth = 300
        end

    elseif isMasonry then
        materialKind = "Masonry"
        breakSound = "StoneBreak"
        local stoneOrBrick = BlueprintLearner.resolveExistingItem({
            "Base.ClayBrick",
            "Base.Brick",
            "Base.Stone2",
            "Base.Stone",
        }, "Base.Stone")
        local concreteItem = BlueprintLearner.resolveExistingItem({
            "Base.ConcretePowder",
            "Base.Stone",
        }, "Base.Stone")

        if category == "Walls" then
            skills[#skills + 1] = { perk = "Masonry", level = 5 }
            addMaterial(stoneOrBrick, 4, false)
            if concreteItem ~= stoneOrBrick then
                addMaterial(concreteItem, 1, false)
            end
            addMaterial("Base.Plank", 2, false)
            baseHealth = 800
        elseif category == "Fences" then
            skills[#skills + 1] = { perk = "Masonry", level = 4 }
            addMaterial(stoneOrBrick, 3, false)
            addMaterial("Base.Plank", 1, false)
            baseHealth = 550
        elseif category == "Floors" then
            skills[#skills + 1] = { perk = "Masonry", level = 3 }
            addMaterial(stoneOrBrick, 2, false)
            addMaterial("Base.Plank", 1, false)
            baseHealth = 500
        else
            skills[#skills + 1] = { perk = "Masonry", level = 3 }
            addMaterial(stoneOrBrick, 2, false)
            addMaterial("Base.Plank", 1, false)
            baseHealth = 400
        end

    else
        -- Legno / Cartongesso / Intonaco / Decorazioni standard
        materialKind = "Wood"
        breakSound = "WoodDoorBreak"
        if category == "Walls" then
            local lvl = isPlastered and 5 or 4
            skills[#skills + 1] = { perk = "Woodwork", level = lvl }
            addMaterial("Base.Plank", isPlastered and 4 or 3, false)
            addMaterial("Base.Nails", isPlastered and 4 or 3, false)
            if isPlastered then
                local plasterItem = BlueprintLearner.resolveExistingItem({
                    "Base.PlasterPowder",
                    "Base.Paintbucket",
                }, "Base.PlasterPowder")
                addMaterial(plasterItem, 1, false)
            end
            baseHealth = isPlastered and 450 or 400
        elseif category == "Fences" then
            skills[#skills + 1] = { perk = "Woodwork", level = 3 }
            addMaterial("Base.Plank", 2, false)
            addMaterial("Base.Nails", 3, false)
            baseHealth = 250
        elseif category == "Floors" then
            skills[#skills + 1] = { perk = "Woodwork", level = 3 }
            addMaterial("Base.Plank", 2, false)
            addMaterial("Base.Nails", 2, false)
            baseHealth = 300
        else
            -- SignsAndDecor in legno / tessuto / carta / plastica
            skills[#skills + 1] = { perk = "Woodwork", level = 3 }
            addMaterial("Base.Plank", 2, false)
            addMaterial("Base.Nails", 2, false)
            baseHealth = 200
        end
    end

    -- Requisiti aggiuntivi per insegne luminose / elettroniche
    if isLit then
        local elecLevel = tokens:find("neon", 1, true) and 3 or 2
        skills[#skills + 1] = { perk = "Electricity", level = elecLevel }
        addMaterial("Base.ElectronicsScrap", 2, false)
        if BlueprintLearner.itemExistsInScripts("Base.ElectricWire") then
            addMaterial("Base.ElectricWire", 1, false)
        end
        if BlueprintLearner.itemExistsInScripts("Base.LightBulb") then
            addMaterial("Base.LightBulb", 1, false)
        end
    end

    -- Durata di studio proporzionale alla complessita' (150 - 300 tick)
    local primaryLvl = (skills[1] and skills[1].level) or 3
    local studyTime = 150 + math.min(150, (primaryLvl - 2) * 25 + (isLit and 35 or 0))
    if studyTime < 150 then studyTime = 150 end
    if studyTime > 300 then studyTime = 300 end

    return skills, materials, materialKind, isLit, baseHealth, breakSound, studyTime
end

-- ============================================================================
-- API PRINCIPALE: BlueprintLearner.analyzeSprite(spriteName)
-- ============================================================================

function BlueprintLearner.analyzeSprite(spriteName)
    if type(spriteName) ~= "string" or spriteName == "" then
        return nil
    end

    local cached = BlueprintLearner._analysisCache[spriteName]
    if cached ~= nil then
        if cached == false then return nil end
        return BlueprintLearner.deepCopySchema(cached)
    end

    local sprite, props = safeGetSprite(spriteName)
    if not sprite or not props then
        return nil
    end

    local lowerName = spriteName:lower()
    local category = classifySpriteCategory(sprite, props, lowerName)
    if not category then
        BlueprintLearner._analysisCache[spriteName] = false
        return nil
    end

    local westSprite, northSprite, eastSprite, southSprite, cornerSprite =
        detectOrientationPair(spriteName, props, category)

    -- Usa le proprieta' dello sprite canonico (westSprite) per generare sempre
    -- la stessa chiave e gli stessi requisiti indipendentemente dal lato cliccato
    local canonSpriteName = westSprite or northSprite or spriteName
    local _, canonProps = safeGetSprite(canonSpriteName)
    canonProps = canonProps or props

    local displayName = buildReadableDisplayName(canonSpriteName, canonProps, category)
    local skills, materials, materialKind, isLit, baseHealth, breakSound, studyTime =
        deduceMaterialAndSkills(canonSpriteName, canonProps, category)

    local isHoppable = propIs(canonProps, "HoppableN") or propIs(canonProps, "HoppableW")
        or propIs(canonProps, "HopFenceN") or propIs(canonProps, "HopFenceW")
        or (propVal(canonProps, "FenceTypeLow") ~= nil)

    local isWallAttached = propIs(canonProps, "attachedN") or propIs(canonProps, "attachedW")
        or (propVal(canonProps, "MoveType") == "WallObject")

    local hasSolidCollision = propIs(canonProps, "solid") or propIs(canonProps, "solidtrans")
        or propIs(canonProps, "collideN") or propIs(canonProps, "collideW")
        or category == "Walls" or category == "Fences"

    local blocksSight = (category == "Walls")
        and not propIs(canonProps, "WindowN")
        and not propIs(canonProps, "WindowW")
        and not propIs(canonProps, "transparentW")
        and not propIs(canonProps, "transparentN")

    local schema = {
        key = canonSpriteName,
        sourceSprite = spriteName,
        category = category,
        displayName = displayName,
        materialKind = materialKind,
        westSprite = westSprite,
        northSprite = northSprite,
        eastSprite = eastSprite,
        southSprite = southSprite,
        cornerSprite = cornerSprite,
        isRotatable = (westSprite ~= northSprite) or (eastSprite ~= nil) or (southSprite ~= nil),
        isLit = (isLit == true),
        isHoppable = (isHoppable == true),
        isWallAttached = (isWallAttached == true),
        hasCollision = (hasSolidCollision == true) and not isWallAttached,
        blocksSight = (blocksSight == true),
        maxHealth = baseHealth,
        breakSound = breakSound,
        studyTime = studyTime,
        skills = skills,
        materials = materials,
    }

    BlueprintLearner._analysisCache[spriteName] = schema
    if canonSpriteName ~= spriteName and BlueprintLearner._analysisCache[canonSpriteName] == nil then
        BlueprintLearner._analysisCache[canonSpriteName] = schema
    end

    return BlueprintLearner.deepCopySchema(schema)
end

-- ============================================================================
-- SERIALIZZAZIONE PURA & GESTIONE MODDATA DEL GIOCATORE
-- ============================================================================

function BlueprintLearner.deepCopySchema(tbl)
    if type(tbl) ~= "table" then
        return tbl
    end
    local copy = {}
    for k, v in pairs(tbl) do
        local kt = type(k)
        local vt = type(v)
        if kt == "string" or kt == "number" then
            if vt == "table" then
                copy[k] = BlueprintLearner.deepCopySchema(v)
            elseif vt == "string" or vt == "number" or vt == "boolean" then
                copy[k] = v
            end
        end
    end
    return copy
end

function BlueprintLearner.getKnownBlueprints(playerObj)
    if not playerObj or not playerObj.getModData then
        return {}
    end
    local ok, modData = pcall(function() return playerObj:getModData() end)
    if not ok or not modData then
        return {}
    end
    if type(modData.BlueprintLearner_Known) ~= "table" then
        modData.BlueprintLearner_Known = {}
    end
    return modData.BlueprintLearner_Known
end

function BlueprintLearner.isSchemaKnown(playerObj, schemaOrKey)
    if not playerObj or not schemaOrKey then
        return false
    end
    local known = BlueprintLearner.getKnownBlueprints(playerObj)
    if type(schemaOrKey) == "string" then
        return known[schemaOrKey] ~= nil
    end
    if type(schemaOrKey) == "table" then
        if schemaOrKey.key and known[schemaOrKey.key] ~= nil then
            return true
        end
        if schemaOrKey.westSprite and known[schemaOrKey.westSprite] ~= nil then
            return true
        end
        if schemaOrKey.northSprite and known[schemaOrKey.northSprite] ~= nil then
            return true
        end
    end
    return false
end

function BlueprintLearner.saveLearnedSchema(playerObj, schema)
    if not playerObj or type(schema) ~= "table" then
        return false
    end
    local key = schema.key or schema.westSprite or schema.northSprite
    if type(key) ~= "string" or key == "" then
        return false
    end
    local cleanSchema = BlueprintLearner.deepCopySchema(schema)
    cleanSchema.key = key

    local known = BlueprintLearner.getKnownBlueprints(playerObj)
    known[key] = cleanSchema

    if isClient and isClient() and playerObj.transmitModData then
        pcall(function() playerObj:transmitModData() end)
    end
    return true
end

-- ============================================================================
-- VERIFICA STRUMENTI DI STUDIO (CARTA & PENNA)
-- ============================================================================

local function collectPlayerContainers(playerObj)
    local containers = {}
    if not playerObj then return containers end

    local okMain, mainInv = pcall(function() return playerObj:getInventory() end)
    if okMain and mainInv then
        containers[#containers + 1] = mainInv
        -- Cerca anche negli zaini equipaggiati
        local okItems, items = pcall(function() return mainInv:getItems() end)
        if okItems and items then
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                if it and instanceof(it, "InventoryContainer") and it.getInventory then
                    local okEquipped, isEquipped = pcall(function()
                        return playerObj:isEquipped(it) or (it.isEquipped and it:isEquipped())
                    end)
                    if okEquipped and isEquipped then
                        local subInv = it:getInventory()
                        if subInv then
                            containers[#containers + 1] = subInv
                        end
                    end
                end
            end
        end
    end
    return containers
end

local function findFirstMatchingItem(containers, fullTypesList, tagNames)
    local typeLookup = {}
    for i = 1, #fullTypesList do
        typeLookup[fullTypesList[i]] = true
    end

    for c = 1, #containers do
        local container = containers[c]
        local okItems, items = pcall(function() return container:getItems() end)
        if okItems and items then
            for i = 0, items:size() - 1 do
                local item = items:get(i)
                if item then
                    local ft = item:getFullType()
                    -- Ignora fogli che sono gia' progetti trascritti!
                    local md = item.getModData and item:getModData() or nil
                    local isAlreadyBlueprint = md and md.BlueprintLearner_Blueprint ~= nil
                    if not isAlreadyBlueprint then
                        if typeLookup[ft] then
                            return item, container
                        end
                        if tagNames and item.hasTag then
                            for t = 1, #tagNames do
                                local okTag, hasTag = pcall(function() return item:hasTag(tagNames[t]) end)
                                if okTag and hasTag then
                                    return item, container
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

function BlueprintLearner.findStudyTools(playerObj)
    local containers = collectPlayerContainers(playerObj)
    local paperItem, paperContainer = findFirstMatchingItem(
        containers,
        BlueprintLearner.PAPER_TYPES,
        nil
    )
    local penItem, penContainer = findFirstMatchingItem(
        containers,
        BlueprintLearner.PEN_TYPES,
        { "Write", "Pen", "Pencil" }
    )
    return paperItem, penItem, paperContainer, penContainer
end

function BlueprintLearner.findBlankSheetPaper(playerObj)
    local containers = collectPlayerContainers(playerObj)
    return findFirstMatchingItem(containers, { "Base.SheetPaper2" }, nil)
end

-- ============================================================================
-- CALCOLO, CONTROLLO E CONSUMO MATERIALI (SP + MP B41 & B42)
-- ============================================================================

function BlueprintLearner.getScaledMaterials(schema)
    local result = {}
    if type(schema) ~= "table" or type(schema.materials) ~= "table" then
        return result
    end
    local mult = BlueprintLearner.getMaterialMultiplier()
    for i = 1, #schema.materials do
        local m = schema.materials[i]
        if m and m.fullType then
            local raw = (tonumber(m.count) or 1) * mult
            local scaled = math.max(1, math.floor(raw + 0.5))
            result[#result + 1] = {
                fullType = m.fullType,
                count = scaled,
                isToolUses = (m.isToolUses == true),
            }
        end
    end
    return result
end

function BlueprintLearner.getDrainableUses(item)
    if not item then return 0 end
    local ok, uses = pcall(function()
        if item.getCurrentUses then
            local u = item:getCurrentUses()
            if type(u) == "number" then return u end
        end
        if item.getDrainableUsesInt then
            local u = item:getDrainableUsesInt()
            if type(u) == "number" then return u end
        end
        if item.getUsedDelta and item.getUseDelta then
            local delta = item:getUseDelta()
            if delta and delta > 0 then
                return math.floor((item:getUsedDelta() + 0.0001) / delta)
            end
        end
        return 1
    end)
    if ok and type(uses) == "number" then
        return math.max(0, uses)
    end
    return 1
end

local function gatherCandidateMaterialSources(playerObj, square)
    local sources = {}
    local playerContainers = collectPlayerContainers(playerObj)
    for i = 1, #playerContainers do
        sources[#sources + 1] = { kind = "container", container = playerContainers[i] }
    end

    -- Raccogli anche oggetti a terra nel quadrato target e nei quadrati adiacenti (raggio 1)
    local centerSq = square or (playerObj and playerObj.getSquare and playerObj:getSquare()) or nil
    if centerSq and getCell then
        local cell = getCell()
        local cx, cy, cz = centerSq:getX(), centerSq:getY(), centerSq:getZ()
        if cell then
            for dx = -1, 1 do
                for dy = -1, 1 do
                    local sq = cell:getGridSquare(cx + dx, cy + dy, cz)
                    if sq then
                        sources[#sources + 1] = { kind = "ground", square = sq }
                    end
                end
            end
        end
    end
    return sources
end

function BlueprintLearner.isBuildCheatActive(playerObj)
    if ISBuildMenu and ISBuildMenu.cheat == true then
        return true
    end
    if playerObj and playerObj.isBuildCheat then
        local ok, cheat = pcall(function() return playerObj:isBuildCheat() end)
        if ok and cheat == true then
            return true
        end
    end
    return false
end

function BlueprintLearner.checkBuildRequirements(playerObj, square, schema)
    local report = {
        canBuild = false,
        skillsOk = true,
        materialsOk = true,
        ignoreSkills = false,
        ignoreMaterials = false,
        skillDetails = {},
        materialDetails = {},
    }
    if not playerObj or type(schema) ~= "table" then
        return report
    end

    local buildCheat = BlueprintLearner.isBuildCheatActive(playerObj)
    local ignoreSkills = buildCheat or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminIgnoreSkillRequirement")
    local ignoreMaterials = buildCheat or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminNoMaterialsRequired")
    report.ignoreSkills = ignoreSkills
    report.ignoreMaterials = ignoreMaterials

    -- 1. Controllo Skill
    local skills = schema.skills or {}
    for i = 1, #skills do
        local req = skills[i]
        local perkObj, resolvedPerkName, reqLevel = BlueprintLearner.resolvePerk(req.perk, req.level)
        local playerLevel = 0
        if perkObj and playerObj.getPerkLevel then
            local okLvl, lvl = pcall(function() return playerObj:getPerkLevel(perkObj) end)
            if okLvl and type(lvl) == "number" then
                playerLevel = lvl
            end
        end
        local satisfied = ignoreSkills or (playerLevel >= reqLevel)
        if not satisfied then
            report.skillsOk = false
        end
        report.skillDetails[#report.skillDetails + 1] = {
            perkName = resolvedPerkName,
            displayName = BlueprintLearner.getPerkDisplayName(resolvedPerkName),
            required = reqLevel,
            current = playerLevel,
            satisfied = satisfied,
            ignoredByAdmin = ignoreSkills,
        }
    end

    -- 2. Controllo Materiali (saltato completamente se AdminNoMaterialsRequired o BuildCheat e' attivo)
    local scaledMats = BlueprintLearner.getScaledMaterials(schema)
    if ignoreMaterials then
        report.materialsOk = true
        for m = 1, #scaledMats do
            local mat = scaledMats[m]
            report.materialDetails[#report.materialDetails + 1] = {
                fullType = mat.fullType,
                displayName = BlueprintLearner.getItemDisplayName(mat.fullType),
                required = mat.count,
                available = 0,
                isToolUses = mat.isToolUses,
                satisfied = true,
                ignoredByAdmin = true,
            }
        end
        report.canBuild = report.skillsOk and report.materialsOk
        return report
    end

    local sources = gatherCandidateMaterialSources(playerObj, square)

    for m = 1, #scaledMats do
        local mat = scaledMats[m]
        local available = 0

        for s = 1, #sources do
            local src = sources[s]
            if src.kind == "container" and src.container then
                local okItems, items = pcall(function() return src.container:getItems() end)
                if okItems and items then
                    for idx = 0, items:size() - 1 do
                        local item = items:get(idx)
                        if item and item:getFullType() == mat.fullType then
                            local md = item.getModData and item:getModData() or nil
                            if not (md and md.BlueprintLearner_Blueprint) then
                                if mat.isToolUses then
                                    available = available + BlueprintLearner.getDrainableUses(item)
                                else
                                    available = available + 1
                                end
                            end
                        end
                    end
                end
            elseif src.kind == "ground" and src.square then
                local okWobs, wobs = pcall(function() return src.square:getWorldObjects() end)
                if okWobs and wobs then
                    for idx = 0, wobs:size() - 1 do
                        local wob = wobs:get(idx)
                        local item = wob and wob.getItem and wob:getItem() or nil
                        if item and item:getFullType() == mat.fullType then
                            local md = item.getModData and item:getModData() or nil
                            if not (md and md.BlueprintLearner_Blueprint) then
                                if mat.isToolUses then
                                    available = available + BlueprintLearner.getDrainableUses(item)
                                else
                                    available = available + 1
                                end
                            end
                        end
                    end
                end
            end
        end

        local satisfied = (available >= mat.count)
        if not satisfied then
            report.materialsOk = false
        end
        report.materialDetails[#report.materialDetails + 1] = {
            fullType = mat.fullType,
            displayName = BlueprintLearner.getItemDisplayName(mat.fullType),
            required = mat.count,
            available = available,
            isToolUses = mat.isToolUses,
            satisfied = satisfied,
            ignoredByAdmin = false,
        }
    end

    report.canBuild = report.skillsOk and report.materialsOk
    return report
end

function BlueprintLearner.removeSingleItemSafe(container, item, worldObj, groundSquare)
    if worldObj and groundSquare then
        pcall(function()
            groundSquare:transmitRemoveItemFromSquare(worldObj)
            worldObj:removeFromWorld()
            worldObj:removeFromSquare()
            worldObj:setSquare(nil)
            if triggerEvent then
                triggerEvent("OnContainerUpdate")
            end
        end)
        return true
    end

    if not container or not item then
        return false
    end

    -- Se il giocatore aveva l'oggetto equipaggiato in mano, rimuovilo dalle mani prima
    pcall(function()
        local parent = container.getParent and container:getParent() or nil
        if parent and instanceof(parent, "IsoPlayer") then
            if parent:getPrimaryHandItem() == item then
                parent:setPrimaryHandItem(nil)
            end
            if parent:getSecondaryHandItem() == item then
                parent:setSecondaryHandItem(nil)
            end
        end
    end)

    pcall(function() container:Remove(item) end)

    if isClient and isClient() then
        if type(sendRemoveItemFromContainer) == "function" then
            pcall(sendRemoveItemFromContainer, container, item)
        elseif container.removeItemOnServer then
            local okParent, parent = pcall(function() return container:getParent() end)
            if okParent and not (parent and instanceof(parent, "IsoPlayer")) then
                pcall(function() container:removeItemOnServer(item) end)
            end
        end
    end
    return true
end

function BlueprintLearner.consumeBuildMaterials(playerObj, square, schema)
    if not playerObj or type(schema) ~= "table" then
        return false
    end
    if BlueprintLearner.canIgnoreMaterials(playerObj) then
        return true
    end

    local scaledMats = BlueprintLearner.getScaledMaterials(schema)
    local sources = gatherCandidateMaterialSources(playerObj, square)

    for m = 1, #scaledMats do
        local mat = scaledMats[m]
        local remaining = mat.count

        for s = 1, #sources do
            if remaining <= 0 then break end
            local src = sources[s]

            if src.kind == "container" and src.container then
                local okItems, items = pcall(function() return src.container:getItems() end)
                if okItems and items then
                    local toRemove = {}
                    for idx = 0, items:size() - 1 do
                        if remaining <= 0 then break end
                        local item = items:get(idx)
                        if item and item:getFullType() == mat.fullType then
                            local md = item.getModData and item:getModData() or nil
                            if not (md and md.BlueprintLearner_Blueprint) then
                                if mat.isToolUses then
                                    local uses = BlueprintLearner.getDrainableUses(item)
                                    local take = math.min(remaining, uses)
                                    for _ = 1, take do
                                        pcall(function() item:Use() end)
                                    end
                                    remaining = remaining - take
                                else
                                    toRemove[#toRemove + 1] = item
                                    remaining = remaining - 1
                                end
                            end
                        end
                    end
                    for r = 1, #toRemove do
                        BlueprintLearner.removeSingleItemSafe(src.container, toRemove[r], nil, nil)
                    end
                end

            elseif src.kind == "ground" and src.square then
                local okWobs, wobs = pcall(function() return src.square:getWorldObjects() end)
                if okWobs and wobs then
                    local toRemoveWorld = {}
                    for idx = 0, wobs:size() - 1 do
                        if remaining <= 0 then break end
                        local wob = wobs:get(idx)
                        local item = wob and wob.getItem and wob:getItem() or nil
                        if item and item:getFullType() == mat.fullType then
                            local md = item.getModData and item:getModData() or nil
                            if not (md and md.BlueprintLearner_Blueprint) then
                                if mat.isToolUses then
                                    local uses = BlueprintLearner.getDrainableUses(item)
                                    local take = math.min(remaining, uses)
                                    for _ = 1, take do
                                        pcall(function() item:Use() end)
                                    end
                                    remaining = remaining - take
                                else
                                    toRemoveWorld[#toRemoveWorld + 1] = { wob = wob, item = item }
                                    remaining = remaining - 1
                                end
                            end
                        end
                    end
                    for r = 1, #toRemoveWorld do
                        BlueprintLearner.removeSingleItemSafe(nil, toRemoveWorld[r].item, toRemoveWorld[r].wob, src.square)
                    end
                end
            end
        end
    end

    return true
end

function BlueprintLearner.isSquareProtectedByOtherSafehouse(square, playerObj)
    if not square or not playerObj or not SafeHouse then
        return false
    end
    local ok, blocked = pcall(function()
        if SafeHouse.isSafeHouse then
            local username = playerObj.getUsername and playerObj:getUsername() or ""
            local sh = SafeHouse.isSafeHouse(square, username, true)
            return sh ~= nil
        end
        return false
    end)
    return ok and blocked == true
end

-- ============================================================================
-- CATALOGO COMPLETO ADMIN / SP (SENZA ALTERARE BlueprintLearner_Known)
-- ============================================================================

BlueprintLearner._adminCatalogCache = nil

function BlueprintLearner.getAdminCatalog(forceRebuild)
    if BlueprintLearner._adminCatalogCache and not forceRebuild then
        return BlueprintLearner._adminCatalogCache
    end

    local catalog = {
        all = {},
        byCategory = {
            Walls = {},
            Floors = {},
            Fences = {},
            SignsAndDecor = {},
        },
    }
    local seenKeys = {}

    local function registerSpriteName(spriteName)
        if type(spriteName) ~= "string" or spriteName == "" then
            return
        end
        local schema = BlueprintLearner.analyzeSprite(spriteName)
        if schema and schema.key and not seenKeys[schema.key] then
            seenKeys[schema.key] = true
            catalog.all[#catalog.all + 1] = schema
            local bucket = catalog.byCategory[schema.category]
            if bucket then
                bucket[#bucket + 1] = schema
            end
        end
    end

    pcall(function()
        local mgr = IsoSpriteManager and IsoSpriteManager.instance
        if mgr and mgr.NamedMap then
            local keySet = mgr.NamedMap:keySet()
            if keySet then
                local iter = keySet:iterator()
                while iter:hasNext() do
                    local spriteName = iter:next()
                    registerSpriteName(spriteName)
                end
            end
        end
    end)

    local function sortByName(a, b)
        return tostring(a.displayName) < tostring(b.displayName)
    end
    table.sort(catalog.all, sortByName)
    for _, list in pairs(catalog.byCategory) do
        table.sort(list, sortByName)
    end

    if #catalog.all > 0 then
        BlueprintLearner._adminCatalogCache = catalog
    end
    return catalog
end

function BlueprintLearner.collectNearbyUnstudiedSchemas(playerObj, centerSquare, maxCount)
    local result = {}
    if not playerObj then
        return result
    end
    local limit = tonumber(maxCount) or 25
    local known = BlueprintLearner.getKnownBlueprints(playerObj)
    local seen = {}

    local function tryAdd(spriteName)
        if #result >= limit or type(spriteName) ~= "string" or spriteName == "" then
            return
        end
        local schema = BlueprintLearner.analyzeSprite(spriteName)
        if schema and schema.key and not known[schema.key] and not seen[schema.key] then
            seen[schema.key] = true
            result[#result + 1] = schema
        end
    end

    -- 1. Scansione veloce intorno alla casella cliccata / giocatore (raggio 2)
    local sqCenter = centerSquare or (playerObj.getSquare and playerObj:getSquare()) or nil
    if sqCenter and getCell then
        pcall(function()
            local cell = getCell()
            if not cell then return end
            local cx, cy, cz = sqCenter:getX(), sqCenter:getY(), sqCenter:getZ()
            for dx = -2, 2 do
                for dy = -2, 2 do
                    if #result >= limit then break end
                    local sq = cell:getGridSquare(cx + dx, cy + dy, cz)
                    if sq then
                        local objs = sq:getObjects()
                        if objs then
                            for i = objs:size() - 1, 0, -1 do
                                if #result >= limit then break end
                                local obj = objs:get(i)
                                if obj then
                                    if obj.getAttachedAnimSprite then
                                        local anims = obj:getAttachedAnimSprite()
                                        if anims then
                                            for j = 0, anims:size() - 1 do
                                                local anim = anims:get(j)
                                                local pSpr = anim and anim.getParentSprite and anim:getParentSprite() or nil
                                                local sName = (pSpr and pSpr.getName and pSpr:getName()) or (anim and anim.getName and anim:getName())
                                                tryAdd(sName)
                                            end
                                        end
                                    end
                                    local spr = obj.getSprite and obj:getSprite() or nil
                                    local sprName = spr and spr.getName and spr:getName() or nil
                                    tryAdd(sprName)
                                end
                            end
                        end
                    end
                end
            end
        end)
    end

    -- 2. Integra eventuali altri schemi gia' analizzati nella sessione corrente
    if #result < limit then
        for _, cached in pairs(BlueprintLearner._analysisCache) do
            if #result >= limit then break end
            if type(cached) == "table" and cached.key and not known[cached.key] and not seen[cached.key] then
                seen[cached.key] = true
                result[#result + 1] = BlueprintLearner.deepCopySchema(cached)
            end
        end
    end

    table.sort(result, function(a, b)
        return tostring(a.displayName) < tostring(b.displayName)
    end)
    return result
end

return BlueprintLearner
