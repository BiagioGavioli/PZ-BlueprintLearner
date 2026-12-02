-- ============================================================================
-- BlueprintLearner_Client.lua
-- Menu contestuale del mondo e dell'inventario (SP & MP, Build 41 & Build 42):
--   1. Click destro su strutture/oggetti -> "Studia progetto: [Nome]" + Tooltip
--   2. Click destro sul terreno -> Sottomenu "Progetti Imparati" per categorie
--   3. Trascrizione schemi su Base.SheetPaper2 e lettura progetti scambiati
-- ============================================================================

if isServer and isServer() and not (isClient and isClient()) then
    return
end

require "BlueprintLearner_Shared"
require "ISBlueprintStudyAction"
require "ISLearnedStructure"
require "ISBlueprintCatalogWindow"

if BlueprintLearner._CLIENT_LOADED then
    return
end
BlueprintLearner._CLIENT_LOADED = true

-- ============================================================================
-- COSTRUZIONE TOOLTIP RICCHI CON ANTEPRIMA SPRITE
-- ============================================================================

local COLOR_GREEN = "<RGB:0.2,1,0.2>"
local COLOR_RED = "<RGB:1,0.25,0.25>"
local COLOR_GOLD = "<RGB:1,0.85,0.35>"
local COLOR_CYAN = "<RGB:0.4,0.85,1>"
local COLOR_WHITE = "<RGB:0.92,0.92,0.92>"
local COLOR_GRAY = "<RGB:0.68,0.68,0.68>"

local function createBaseTooltip(title, spriteName)
    local tooltip = ISToolTip:new()
    tooltip:initialise()
    tooltip:setVisible(false)
    tooltip:setName(tostring(title or "Progetto"))
    if spriteName and tooltip.setTexture then
        pcall(function() tooltip:setTexture(spriteName) end)
    end
    return tooltip
end

local function buildStudyTooltip(playerObj, schema, alreadyKnown, hasPaper, hasPen)
    local previewSprite = schema.westSprite or schema.northSprite or schema.sourceSprite
    local tooltip = createBaseTooltip(schema.displayName, previewSprite)
    local check = BlueprintLearner.checkBuildRequirements(playerObj, playerObj:getSquare(), schema)

    local lines = {}

    if alreadyKnown then
        lines[#lines + 1] = COLOR_GREEN .. "Stato: Gia' imparato"
    else
        lines[#lines + 1] = COLOR_CYAN .. "Stato: Nuovo progetto studiabile"
    end

    lines[#lines + 1] = COLOR_WHITE .. "Categoria: " .. COLOR_GOLD .. BlueprintLearner.getCategoryLabel(schema.category)

    if schema.isRotatable then
        lines[#lines + 1] = COLOR_GRAY .. "Orientamento: Rotabile con R (Nord / Ovest)"
    else
        lines[#lines + 1] = COLOR_GRAY .. "Orientamento: Singolo"
    end

    -- Strumenti richiesti per lo studio (se attivo nelle SandboxVars)
    if not alreadyKnown and BlueprintLearner.requirePaperAndPen() and not BlueprintLearner.isBuildCheatActive(playerObj) then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Strumenti per studiare:"
        local paperCol = hasPaper and COLOR_GREEN or COLOR_RED
        local penCol = hasPen and COLOR_GREEN or COLOR_RED
        lines[#lines + 1] = paperCol .. " - Foglio di carta o Quaderno"
        lines[#lines + 1] = penCol .. " - Penna o Matita"
    end

    -- Requisiti di Skill (in verde se soddisfatta, rosso se insufficiente)
    if #check.skillDetails > 0 then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Skill richiesta per costruire:"
        local ignTag = BlueprintLearner.tr("UI_BlueprintLearner_AdminIgnoreSkillTag", " [Ignorata - Admin/SP]")
        for i = 1, #check.skillDetails do
            local s = check.skillDetails[i]
            local col = s.satisfied and COLOR_GREEN or COLOR_RED
            local suffix = s.ignoredByAdmin and ignTag or ""
            lines[#lines + 1] = string.format(
                "%s - %s Lv. %d (%d/%d)%s",
                col, s.displayName, s.required, s.current, s.required, suffix
            )
        end
    end

    -- Materiali dedotti per la costruzione
    if #check.materialDetails > 0 then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Materiali richiesti per costruire:"
        if check.ignoreMaterials then
            lines[#lines + 1] = COLOR_GREEN .. " " .. BlueprintLearner.tr(
                "UI_BlueprintLearner_AdminNoMaterialsNote",
                "[Modalità Creativa/Admin: Nessun materiale richiesto]"
            )
        end
        for i = 1, #check.materialDetails do
            local m = check.materialDetails[i]
            local col = m.satisfied and COLOR_GREEN or COLOR_WHITE
            local unitSuffix = m.isToolUses and " cariche" or ""
            lines[#lines + 1] = string.format(
                "%s - %s x%d%s",
                col, m.displayName, m.required, unitSuffix
            )
        end
    end

    tooltip.description = table.concat(lines, " <LINE> ")
    return tooltip
end

local function buildConstructTooltip(playerObj, square, schema, check)
    local previewSprite = schema.westSprite or schema.northSprite or schema.sourceSprite
    local tooltip = createBaseTooltip(schema.displayName, previewSprite)
    local lines = {}

    lines[#lines + 1] = COLOR_WHITE .. "Categoria: " .. COLOR_GOLD .. BlueprintLearner.getCategoryLabel(schema.category)
    if schema.isRotatable then
        lines[#lines + 1] = COLOR_GRAY .. "Usa il tasto [R] per ruotare durante il piazzamento"
    end

    if #check.skillDetails > 0 then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Skill richiesta:"
        local ignTag = BlueprintLearner.tr("UI_BlueprintLearner_AdminIgnoreSkillTag", " [Ignorata - Admin/SP]")
        for i = 1, #check.skillDetails do
            local s = check.skillDetails[i]
            local col = s.satisfied and COLOR_GREEN or COLOR_RED
            local suffix = s.ignoredByAdmin and ignTag or ""
            lines[#lines + 1] = string.format(
                "%s - %s Lv. %d (%d/%d)%s",
                col, s.displayName, s.required, s.current, s.required, suffix
            )
        end
    end

    if #check.materialDetails > 0 then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Materiali necessari:"
        if check.ignoreMaterials then
            lines[#lines + 1] = COLOR_GREEN .. " " .. BlueprintLearner.tr(
                "UI_BlueprintLearner_AdminNoMaterialsNote",
                "[Modalità Creativa/Admin: Nessun materiale richiesto]"
            )
            for i = 1, #check.materialDetails do
                local m = check.materialDetails[i]
                local unitLabel = m.isToolUses and " cariche" or ""
                lines[#lines + 1] = string.format(
                    "%s - %s x%d%s (non consumato)",
                    COLOR_GRAY, m.displayName, m.required, unitLabel
                )
            end
        else
            for i = 1, #check.materialDetails do
                local m = check.materialDetails[i]
                local col = m.satisfied and COLOR_GREEN or COLOR_RED
                local unitLabel = m.isToolUses and " cariche" or ""
                lines[#lines + 1] = string.format(
                    "%s - %s: %d / %d%s",
                    col, m.displayName, m.available, m.required, unitLabel
                )
            end
        end
    end

    tooltip.description = table.concat(lines, " <LINE> ")
    return tooltip
end

local function buildTranscribeTooltip(schema, hasSheetPaper, hasPen, needPen)
    local previewSprite = schema.westSprite or schema.northSprite or schema.sourceSprite
    local tooltip = createBaseTooltip(schema.displayName, previewSprite)
    local sheetName = BlueprintLearner.getItemDisplayName("Base.SheetPaper2")
    local lines = {
        COLOR_WHITE .. "Trascrive questo progetto su un foglio scambiabile con altri giocatori.",
        " <LINE> " .. COLOR_GOLD .. "Requisiti trascrizione:",
        (hasSheetPaper and COLOR_GREEN or COLOR_RED) .. " - " .. sheetName .. " x1 (consumato)",
    }
    if needPen then
        lines[#lines + 1] = (hasPen and COLOR_GREEN or COLOR_RED) .. " - Penna o Matita"
    end
    tooltip.description = table.concat(lines, " <LINE> ")
    return tooltip
end

-- ============================================================================
-- AVVICINAMENTO INTELLIGENTE ALL'OGGETTO DA STUDIARE & AVVIO AZIONI
-- ============================================================================

local function findNearestWalkableAdjacent(playerObj, targetSq)
    if not playerObj or not targetSq or not getCell then
        return nil
    end
    local cell = getCell()
    if not cell then return nil end

    local tx, ty, tz = targetSq:getX(), targetSq:getY(), targetSq:getZ()
    local px, py = playerObj:getX(), playerObj:getY()
    local bestSq = nil
    local bestDist = 999999

    for radius = 1, 2 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                local cand = cell:getGridSquare(tx + dx, ty + dy, tz)
                if cand then
                    local okFree, walkable = pcall(function()
                        return (cand:getZ() == 0 or cand:TreatAsSolidFloor())
                            and not cand:isSolid()
                            and not cand:isSolidTrans()
                    end)
                    if okFree and walkable then
                        local ddx = (tx + dx + 0.5) - px
                        local ddy = (ty + dy + 0.5) - py
                        local d = (ddx * ddx) + (ddy * ddy)
                        if d < bestDist then
                            bestDist = d
                            bestSq = cand
                        end
                    end
                end
            end
        end
        if bestSq then
            return bestSq
        end
    end
    return nil
end

local function onStudyWorldObject(playerNum, targetObj, targetSq, schema)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() or not schema then
        return
    end

    local sq = targetSq or (targetObj and targetObj.getSquare and targetObj:getSquare()) or nil
    if not sq then
        return
    end

    local dist = 999
    if IsoUtils and IsoUtils.DistanceTo and playerObj:getZ() == sq:getZ() then
        dist = IsoUtils.DistanceTo(playerObj:getX(), playerObj:getY(), sq:getX() + 0.5, sq:getY() + 0.5)
    end

    if dist > 2.3 then
        local walked = false
        if luautils and luautils.walkAdj then
            local okWalk, res = pcall(luautils.walkAdj, playerObj, sq, true)
            walked = okWalk and (res == true)
        end
        if not walked and ISWalkToTimedAction then
            local fallbackSq = findNearestWalkableAdjacent(playerObj, sq)
            if fallbackSq then
                ISTimedActionQueue.add(ISWalkToTimedAction:new(playerObj, fallbackSq))
            end
        end
    end

    ISTimedActionQueue.add(ISBlueprintStudyAction:new(playerObj, targetObj, sq, schema, "world", nil))
end

local function onSelectBuildLearnedStructure(playerNum, schema)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() or not schema then
        return
    end
    local cell = getCell()
    if not cell then
        return
    end
    local building = ISLearnedStructure:new(playerNum, schema)
    cell:setDrag(building, playerNum)
end

local function onTranscribeBlueprint(playerNum, schema)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() or not schema then
        return
    end
    ISTimedActionQueue.add(ISBlueprintStudyAction:new(playerObj, nil, playerObj:getSquare(), schema, "transcribe", nil))
end

local function onReadBlueprintPaper(playerNum, item, schema)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() or not item or not schema then
        return
    end

    local mainInv = playerObj:getInventory()
    local currentContainer = item.getContainer and item:getContainer() or nil
    if mainInv and currentContainer and currentContainer ~= mainInv and ISInventoryTransferAction then
        ISTimedActionQueue.add(ISInventoryTransferAction:new(playerObj, item, currentContainer, mainInv))
    end

    ISTimedActionQueue.add(ISBlueprintStudyAction:new(playerObj, nil, playerObj:getSquare(), schema, "read_paper", item))
end

-- ============================================================================
-- RACCOLTA CANDIDATI STUDIABILI DALLA CASELLA CLICCATA
-- ============================================================================

local CATEGORY_PRIORITY = {
    SignsAndDecor = 1,
    Fences = 2,
    Walls = 3,
    Floors = 4,
}

local function isIgnorableWorldObject(obj)
    if not obj then return true end
    local ok, ignored = pcall(function()
        if instanceof(obj, "IsoMovingObject")
            or instanceof(obj, "IsoWorldInventoryObject")
            or instanceof(obj, "IsoDeadBody")
            or instanceof(obj, "IsoTree") then
            return true
        end
        return false
    end)
    return ok and ignored == true
end

local function collectStudyCandidates(worldobjects)
    local candidates = {}
    local seenKeys = {}
    local seenObjects = {}
    local primarySquare = nil

    local function tryAddSpriteCandidate(spriteName, obj, sq)
        if type(spriteName) ~= "string" or spriteName == "" then
            return
        end
        local schema = BlueprintLearner.analyzeSprite(spriteName)
        if schema and schema.key and not seenKeys[schema.key] then
            seenKeys[schema.key] = true
            candidates[#candidates + 1] = {
                schema = schema,
                object = obj,
                square = sq,
            }
        end
    end

    local function inspectIsoObject(obj)
        if not obj or seenObjects[obj] or isIgnorableWorldObject(obj) then
            return
        end
        seenObjects[obj] = true

        local okSq, sq = pcall(function() return obj.getSquare and obj:getSquare() or nil end)
        if not okSq or not sq then
            return
        end
        if not primarySquare then
            primarySquare = sq
        end

        -- 1. Controlla prima eventuali insegne/poster attaccati come AttachedAnimSprite sul muro!
        pcall(function()
            if obj.getAttachedAnimSprite then
                local animList = obj:getAttachedAnimSprite()
                if animList then
                    for i = 0, animList:size() - 1 do
                        local animInst = animList:get(i)
                        if animInst then
                            local parentSpr = animInst.getParentSprite and animInst:getParentSprite() or nil
                            local sprName = (parentSpr and parentSpr.getName and parentSpr:getName())
                                or (animInst.getName and animInst:getName())
                            if sprName then
                                tryAddSpriteCandidate(sprName, obj, sq)
                            end
                        end
                    end
                end
            end
        end)

        -- 2. Controlla lo sprite principale dell'IsoObject
        local okSpr, mainSprName = pcall(function()
            local spr = obj.getSprite and obj:getSprite() or nil
            return spr and spr.getName and spr:getName() or nil
        end)
        if okSpr and mainSprName then
            tryAddSpriteCandidate(mainSprName, obj, sq)
        end
    end

    if type(worldobjects) == "table" then
        for i = 1, #worldobjects do
            inspectIsoObject(worldobjects[i])
        end
    end

    -- Esamina anche tutti gli oggetti sulla casella primaria cliccata (muri, recinzioni, pavimenti)
    if primarySquare then
        pcall(function()
            local sqObjs = primarySquare:getObjects()
            if sqObjs then
                for i = sqObjs:size() - 1, 0, -1 do
                    inspectIsoObject(sqObjs:get(i))
                end
            end
        end)
    end

    table.sort(candidates, function(a, b)
        local pa = CATEGORY_PRIORITY[a.schema.category] or 99
        local pb = CATEGORY_PRIORITY[b.schema.category] or 99
        if pa ~= pb then
            return pa < pb
        end
        return tostring(a.schema.displayName) < tostring(b.schema.displayName)
    end)

    return candidates, primarySquare
end

-- ============================================================================
-- POPOLAMENTO MENU CONTESTUALE DEL MONDO (OnFillWorldObjectContextMenu)
-- ============================================================================

local function onOpenAdminCatalog(playerNum)
    ISBlueprintCatalogWindow.openForPlayer(playerNum)
end

local function addQuickBuildOptionToMenu(menu, playerNum, playerObj, entry)
    local schema = entry.schema
    local check = BlueprintLearner.checkBuildRequirements(playerObj, entry.square, schema)
    local prefix = BlueprintLearner.tr("UI_BlueprintLearner_QuickBuildPrefix", "Costruisci copia immediata: ")
    local opt = menu:addOption(
        prefix .. tostring(schema.displayName),
        playerNum,
        onSelectBuildLearnedStructure,
        schema
    )
    opt.toolTip = buildConstructTooltip(playerObj, entry.square, schema, check)
    if not check.canBuild then
        opt.notAvailable = true
    end
end

local function addStudyOptionToMenu(menu, playerNum, playerObj, entry, paperItem, penItem)
    local schema = entry.schema
    local alreadyKnown = BlueprintLearner.isSchemaKnown(playerObj, schema)
    local hasPaper = (paperItem ~= nil)
    local hasPen = (penItem ~= nil)
    local needTools = BlueprintLearner.requirePaperAndPen() and not BlueprintLearner.isBuildCheatActive(playerObj)

    local prefix = BlueprintLearner.tr("UI_BlueprintLearner_StudyPrefix", "Studia progetto: ")
    local label = prefix .. tostring(schema.displayName)

    local opt = menu:addOption(label, playerNum, onStudyWorldObject, entry.object, entry.square, schema)
    opt.toolTip = buildStudyTooltip(playerObj, schema, alreadyKnown, hasPaper, hasPen)

    if alreadyKnown then
        opt.notAvailable = true
    elseif needTools and (not hasPaper or not hasPen) then
        opt.notAvailable = true
    end
end

local function populateLearnedBlueprintsMenu(context, playerNum, playerObj, clickedSquare)
    local knownMap = BlueprintLearner.getKnownBlueprints(playerObj)
    local knowAll = BlueprintLearner.canKnowAllRecipes(playerObj)
    local byCategory = {
        Walls = {},
        Floors = {},
        Fences = {},
        SignsAndDecor = {},
    }
    local allLearned = {}

    for _, schema in pairs(knownMap) do
        if type(schema) == "table" and schema.category then
            local bucket = byCategory[schema.category]
            if not bucket then
                bucket = {}
                byCategory[schema.category] = bucket
            end
            bucket[#bucket + 1] = schema
            allLearned[#allLearned + 1] = schema
        end
    end

    local rootTitle = BlueprintLearner.tr("UI_BlueprintLearner_MenuRoot", "Progetti Imparati")
    if #allLearned == 0 and not knowAll then
        local emptyOpt = context:addOption(rootTitle .. " (0)", nil, nil)
        emptyOpt.notAvailable = true
        local tip = createBaseTooltip(rootTitle, nil)
        tip.description = COLOR_GRAY .. "Non hai ancora imparato alcun progetto. <LINE> "
            .. COLOR_WHITE .. "Fai click destro su qualsiasi muro, pavimento, recinzione o insegna nel mondo per studiarlo!"
        emptyOpt.toolTip = tip
        return
    end

    table.sort(allLearned, function(a, b)
        return tostring(a.displayName) < tostring(b.displayName)
    end)

    local rootSuffix = knowAll and string.format(" (%d + Admin)", #allLearned) or string.format(" (%d)", #allLearned)
    local rootOpt = context:addOption(rootTitle .. rootSuffix, nil, nil)
    local rootSubMenu = ISContextMenu:getNew(context)
    context:addSubMenu(rootOpt, rootSubMenu)

    local refSquare = clickedSquare or playerObj:getSquare()

    -- Opzioni rapide Admin/SP quando AdminKnowAllRecipes e' attivo (non altera BlueprintLearner_Known)
    if knowAll then
        local catBtnLabel = BlueprintLearner.tr("UI_BlueprintLearner_AdminOpenCatalog", "Sblocca/Mostra tutti gli schemi (Admin/SP)")
        local catBtnOpt = rootSubMenu:addOption(catBtnLabel, playerNum, onOpenAdminCatalog)
        local catTip = createBaseTooltip(catBtnLabel, nil)
        catTip.description = COLOR_GREEN .. "Modalita' AdminKnowAllRecipes attiva <LINE> "
            .. COLOR_WHITE .. "Apre il catalogo completo ricercabile di tutti gli schemi vanilla e moddati senza modificare i progetti studiati sul personaggio."
        catBtnOpt.toolTip = catTip

        local nearbySchemas = BlueprintLearner.collectNearbyUnstudiedSchemas(playerObj, refSquare, 25)
        local nearbyLabel = string.format("%s (%d)", BlueprintLearner.tr("UI_BlueprintLearner_AdminNearbyMenu", "Schemi nell'area non studiati (Admin/SP)"), #nearbySchemas)
        local nearbyOpt = rootSubMenu:addOption(nearbyLabel, nil, nil)
        if #nearbySchemas == 0 then
            nearbyOpt.notAvailable = true
        else
            local nearbySub = ISContextMenu:getNew(rootSubMenu)
            rootSubMenu:addSubMenu(nearbyOpt, nearbySub)
            for i = 1, #nearbySchemas do
                local uSchema = nearbySchemas[i]
                local check = BlueprintLearner.checkBuildRequirements(playerObj, refSquare, uSchema)
                local uOpt = nearbySub:addOption(
                    tostring(uSchema.displayName),
                    playerNum,
                    onSelectBuildLearnedStructure,
                    uSchema
                )
                uOpt.toolTip = buildConstructTooltip(playerObj, refSquare, uSchema, check)
                if not check.canBuild then
                    uOpt.notAvailable = true
                end
            end
        end
    end

    -- Sottomenu per ciascuna delle 4 categorie (Muri, Pavimenti, Recinzioni, Insegne & Decorazioni)
    for c = 1, #BlueprintLearner.CATEGORY_ORDER do
        local catKey = BlueprintLearner.CATEGORY_ORDER[c]
        local list = byCategory[catKey] or {}
        table.sort(list, function(a, b)
            return tostring(a.displayName) < tostring(b.displayName)
        end)

        local catLabel = string.format("%s (%d)", BlueprintLearner.getCategoryLabel(catKey), #list)
        local catOpt = rootSubMenu:addOption(catLabel, nil, nil)
        if #list == 0 then
            catOpt.notAvailable = true
        else
            local catMenu = ISContextMenu:getNew(rootSubMenu)
            rootSubMenu:addSubMenu(catOpt, catMenu)

            for i = 1, #list do
                local schema = list[i]
                local check = BlueprintLearner.checkBuildRequirements(playerObj, refSquare, schema)
                local buildOpt = catMenu:addOption(
                    tostring(schema.displayName),
                    playerNum,
                    onSelectBuildLearnedStructure,
                    schema
                )
                buildOpt.toolTip = buildConstructTooltip(playerObj, refSquare, schema, check)
                if not check.canBuild then
                    buildOpt.notAvailable = true
                end
            end
        end
    end

    -- Opzione "Trascrivi progetto su carta" (solo per schemi effettivamente studiati, se abilitata in SandboxVars)
    if #allLearned > 0 and BlueprintLearner.allowTradingBlueprints() then
        local transcribeTitle = BlueprintLearner.tr("UI_BlueprintLearner_TranscribeMenu", "Trascrivi progetto su carta")
        local transRootOpt = rootSubMenu:addOption(transcribeTitle, nil, nil)
        local transSubMenu = ISContextMenu:getNew(rootSubMenu)
        rootSubMenu:addSubMenu(transRootOpt, transSubMenu)

        local blankSheet = BlueprintLearner.findBlankSheetPaper(playerObj)
        local _, penItem = BlueprintLearner.findStudyTools(playerObj)
        local needPen = BlueprintLearner.requirePaperAndPen() and not BlueprintLearner.isBuildCheatActive(playerObj)
        local canTranscribeNow = (blankSheet ~= nil) and (not needPen or penItem ~= nil)

        local transPrefix = BlueprintLearner.tr("UI_BlueprintLearner_TranscribePrefix", "Trascrivi: ")
        for i = 1, #allLearned do
            local schema = allLearned[i]
            local tOpt = transSubMenu:addOption(
                transPrefix .. tostring(schema.displayName),
                playerNum,
                onTranscribeBlueprint,
                schema
            )
            tOpt.toolTip = buildTranscribeTooltip(schema, blankSheet ~= nil, penItem ~= nil, needPen)
            if not canTranscribeNow then
                tOpt.notAvailable = true
            end
        end
    end
end

local function onFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test == true then
        return true
    end
    if not context or type(playerNum) ~= "number" then
        return
    end

    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() then
        return
    end

    local ok, err = pcall(function()
        local candidates, primarySquare = collectStudyCandidates(worldobjects)
        local paperItem, penItem = BlueprintLearner.findStudyTools(playerObj)
        local knowAll = BlueprintLearner.canKnowAllRecipes(playerObj)

        -- 1. Opzione "Studia progetto: [Nome Struttura]"
        if #candidates >= 1 then
            addStudyOptionToMenu(context, playerNum, playerObj, candidates[1], paperItem, penItem)

            if #candidates > 1 then
                local moreLabel = BlueprintLearner.tr("UI_BlueprintLearner_StudyMore", "Studia altri progetti qui...")
                local moreOpt = context:addOption(moreLabel, nil, nil)
                local moreSub = ISContextMenu:getNew(context)
                context:addSubMenu(moreOpt, moreSub)
                for i = 2, #candidates do
                    addStudyOptionToMenu(moreSub, playerNum, playerObj, candidates[i], paperItem, penItem)
                end
            end

            -- 1b. Copia immediata senza studio (quando AdminKnowAllRecipes e' attivo per Admin/SP)
            if knowAll then
                addQuickBuildOptionToMenu(context, playerNum, playerObj, candidates[1])

                if #candidates > 1 then
                    local quickMoreLabel = BlueprintLearner.tr("UI_BlueprintLearner_QuickBuildMore", "Costruisci copia immediata (altri qui)...")
                    local quickMoreOpt = context:addOption(quickMoreLabel, nil, nil)
                    local quickMoreSub = ISContextMenu:getNew(context)
                    context:addSubMenu(quickMoreOpt, quickMoreSub)
                    for i = 2, #candidates do
                        addQuickBuildOptionToMenu(quickMoreSub, playerNum, playerObj, candidates[i])
                    end
                end
            end
        end

        -- 2. Sottomenu "Progetti Imparati" sul terreno
        populateLearnedBlueprintsMenu(context, playerNum, playerObj, primarySquare)
    end)

    if not ok then
        print("[BlueprintLearner] Errore OnFillWorldObjectContextMenu: " .. tostring(err))
    end
end

-- ============================================================================
-- MENU INVENTARIO: LETTURA PROGETTI TRASCRITTI SU CARTA (SCAMBIO MP)
-- ============================================================================

local function onFillInventoryObjectContextMenu(playerNum, context, items)
    if not context or type(playerNum) ~= "number" or not items then
        return
    end
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() then
        return
    end

    pcall(function()
        local actualItems = (ISInventoryPane and ISInventoryPane.getActualItems)
            and ISInventoryPane.getActualItems(items)
            or items

        local seenKeys = {}
        for i = 1, #actualItems do
            local item = actualItems[i]
            if item and item.getModData then
                local md = item:getModData()
                local schema = md and (md.BlueprintLearner_Blueprint or md.BlueprintLearner_Schema) or nil
                if type(schema) == "table" and schema.displayName then
                    local key = schema.key or schema.westSprite or tostring(schema.displayName)
                    if not seenKeys[key] then
                        seenKeys[key] = true
                        local alreadyKnown = BlueprintLearner.isSchemaKnown(playerObj, schema)
                        local prefix = BlueprintLearner.tr("UI_BlueprintLearner_ReadBlueprintPrefix", "Impara progetto da carta: ")
                        local opt = context:addOption(
                            prefix .. tostring(schema.displayName),
                            playerNum,
                            onReadBlueprintPaper,
                            item,
                            schema
                        )
                        opt.toolTip = buildStudyTooltip(playerObj, schema, alreadyKnown, true, true)
                        if alreadyKnown then
                            opt.notAvailable = true
                        end
                    end
                end
            end
        end
    end)
end

Events.OnFillWorldObjectContextMenu.Add(onFillWorldObjectContextMenu)
Events.OnFillInventoryObjectContextMenu.Add(onFillInventoryObjectContextMenu)
