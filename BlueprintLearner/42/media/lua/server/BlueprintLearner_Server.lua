-- ============================================================================
-- BlueprintLearner_Server.lua
-- Modulo Server-Side (MP Dedicated, Co-op Host & SP, Build 41 & Build 42):
--   - Gestione comandi client (Events.OnClientCommand)
--   - Validazione anti-cheat su sprite, distanza, Safehouse e livelli Skill
--   - Rimozione automatica oggetti illegittimi dal mondo in caso di tampering
--   - Logging amministrativo dettagliato su console e Zomboid/Logs/
-- ============================================================================

if isClient and isClient() and not (isServer and isServer()) then
    return
end

require "BlueprintLearner_Shared"

if BlueprintLearner._SERVER_LOADED then
    return
end
BlueprintLearner._SERVER_LOADED = true

-- ============================================================================
-- LOGGING AMMINISTRATIVO & CONTROLLO PERMESSI STAFF
-- ============================================================================

local function serverLog(tag, message)
    local formatted = string.format("[BlueprintLearner][%s] %s", tostring(tag or "INFO"), tostring(message))
    print(formatted)
    if type(writeLog) == "function" then
        pcall(writeLog, "BlueprintLearner", formatted)
    end
end

local function getPlayerIdentifier(playerObj)
    if not playerObj then
        return "UnknownPlayer"
    end
    local username = "Player"
    local steamId = ""
    pcall(function()
        if playerObj.getUsername then
            username = tostring(playerObj:getUsername() or "Player")
        end
        if playerObj.getSteamID then
            local sid = playerObj:getSteamID()
            if sid and sid ~= 0 and tostring(sid) ~= "0" then
                steamId = " [SteamID:" .. tostring(sid) .. "]"
            end
        end
    end)
    return username .. steamId
end

local function isPrivilegedStaff(playerObj)
    if not playerObj then
        return false
    end
    if BlueprintLearner.isBuildCheatActive(playerObj) then
        return true
    end
    -- In ambiente server MP, verifica i privilegi reali dell'account (Admin / Moderator / GM / Overseer)
    if type(isServer) == "function" and isServer() == true then
        return BlueprintLearner.isPrivilegedPlayer(playerObj)
    end
    -- Fallback SP / host locale
    return BlueprintLearner.isPrivilegedPlayer(playerObj)
end

-- ============================================================================
-- ROLLBACK AUTOMATICO SU VIOLAZIONE ANTI-CHEAT
-- ============================================================================

local function rollbackIllegalObjectOnSquare(x, y, z, spriteName)
    if not getCell or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
        return false
    end
    local removed = false
    pcall(function()
        local cell = getCell()
        local sq = cell and cell:getGridSquare(x, y, z) or nil
        if not sq then return end

        local objs = sq:getObjects()
        if not objs then return end

        for i = objs:size() - 1, 0, -1 do
            local obj = objs:get(i)
            if obj then
                local spr = obj.getSprite and obj:getSprite() or nil
                local name = spr and spr.getName and spr:getName() or nil
                local md = obj.getModData and obj:getModData() or nil
                if name == spriteName and (not sq:getFloor() or obj ~= sq:getFloor()) then
                    if (md and md.BlueprintLearner_Built) or instanceof(obj, "IsoThumpable") then
                        sq:transmitRemoveItemFromSquare(obj)
                        sq:RemoveTileObject(obj)
                        removed = true
                        break
                    end
                end
            end
        end
        if removed then
            sq:RecalcProperties()
            sq:RecalcAllWithNeighbours(true)
        end
    end)
    return removed
end

-- ============================================================================
-- VALIDAZIONE SERVER DEI COMANDI CLIENT
-- ============================================================================

local Commands = {}

function Commands.LearnBlueprint(playerObj, args)
    if type(args) ~= "table" then return end
    local rawSchema = args.schema
    local spriteCandidate = (type(rawSchema) == "table" and (rawSchema.sourceSprite or rawSchema.westSprite or rawSchema.key))
        or args.spriteKey

    if type(spriteCandidate) ~= "string" or spriteCandidate == "" then
        serverLog("ANTICHEAT", getPlayerIdentifier(playerObj) .. " ha inviato LearnBlueprint senza sprite valido.")
        return
    end

    local canonical = BlueprintLearner.analyzeSprite(spriteCandidate)
    if not canonical then
        serverLog("ANTICHEAT", string.format(
            "%s ha tentato di imparare uno sprite non consentito: '%s'",
            getPlayerIdentifier(playerObj), tostring(spriteCandidate)
        ))
        return
    end

    -- Registra copia validata anche lato server sul personaggio
    pcall(function()
        local known = BlueprintLearner.getKnownBlueprints(playerObj)
        known[canonical.key] = canonical
    end)

    serverLog("LEARN", string.format(
        "%s ha studiato il progetto '%s' [key=%s, cat=%s, source=%s]",
        getPlayerIdentifier(playerObj),
        tostring(canonical.displayName),
        tostring(canonical.key),
        tostring(canonical.category),
        tostring(args.source or "world")
    ))
end

function Commands.TranscribeBlueprint(playerObj, args)
    if type(args) ~= "table" then return end

    if not BlueprintLearner.allowTradingBlueprints() and not isPrivilegedStaff(playerObj) then
        serverLog("ANTICHEAT", string.format(
            "%s ha tentato di trascrivere il progetto '%s' mentre AllowTradingBlueprints=false!",
            getPlayerIdentifier(playerObj),
            tostring(args.spriteKey or "?")
        ))
        return
    end

    serverLog("TRADE", string.format(
        "%s ha trascritto su carta il progetto '%s' [key=%s]",
        getPlayerIdentifier(playerObj),
        tostring(args.displayName or "?"),
        tostring(args.spriteKey or "?")
    ))
end

function Commands.BuildStructure(playerObj, args)
    if type(args) ~= "table" then return end

    local x = tonumber(args.x)
    local y = tonumber(args.y)
    local z = tonumber(args.z)
    local spriteName = tostring(args.sprite or "")

    if not x or not y or not z or spriteName == "" then
        serverLog("ANTICHEAT", getPlayerIdentifier(playerObj) .. " ha inviato parametri BuildStructure malformati.")
        return
    end

    local staffBypass = isPrivilegedStaff(playerObj)
    local ignoreSkills = BlueprintLearner.isBuildCheatActive(playerObj)
        or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminIgnoreSkillRequirement")
        or staffBypass
    local ignoreMaterials = BlueprintLearner.isBuildCheatActive(playerObj)
        or BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminNoMaterialsRequired")
    local knowAllRecipes = BlueprintLearner.canUsePrivilegedOption(playerObj, "AdminKnowAllRecipes")

    -- 1. Validazione sprite tramite il motore condiviso server-side
    local canonical = BlueprintLearner.analyzeSprite(spriteName)
    if not canonical and not staffBypass then
        local rolledBack = rollbackIllegalObjectOnSquare(x, y, z, spriteName)
        serverLog("ANTICHEAT", string.format(
            "%s ha tentato di costruire uno sprite vietato/non valido '%s' a (%d,%d,%d) [rollback=%s]",
            getPlayerIdentifier(playerObj), spriteName, x, y, z, tostring(rolledBack)
        ))
        return
    end

    if not staffBypass then
        -- 2. Controllo distanza massima anti-teleport/remote-build
        local px, py, pz = playerObj:getX(), playerObj:getY(), playerObj:getZ()
        local ddx = px - (x + 0.5)
        local ddy = py - (y + 0.5)
        local dist2d = math.sqrt((ddx * ddx) + (ddy * ddy))
        if dist2d > 12.0 or math.abs(pz - z) > 1.5 then
            local rolledBack = rollbackIllegalObjectOnSquare(x, y, z, spriteName)
            serverLog("ANTICHEAT", string.format(
                "%s ha tentato di costruire '%s' troppo lontano (dist=%.1f) a (%d,%d,%d) [rollback=%s]",
                getPlayerIdentifier(playerObj), spriteName, dist2d, x, y, z, tostring(rolledBack)
            ))
            return
        end

        -- 3. Controllo protezione Safehouse altrui lato server
        local cell = getCell and getCell() or nil
        local sq = cell and cell:getGridSquare(x, y, z) or nil
        if sq and BlueprintLearner.isSquareProtectedByOtherSafehouse(sq, playerObj) then
            local rolledBack = rollbackIllegalObjectOnSquare(x, y, z, spriteName)
            serverLog("ANTICHEAT", string.format(
                "%s ha tentato di costruire '%s' dentro una Safehouse protetta a (%d,%d,%d) [rollback=%s]",
                getPlayerIdentifier(playerObj), spriteName, x, y, z, tostring(rolledBack)
            ))
            return
        end
    end

    -- 4. Controllo livelli Skill del personaggio lato server
    --    (saltato solo se BuildCheat, Staff oppure AdminIgnoreSkillRequirement autorizzato)
    if not ignoreSkills and canonical and type(canonical.skills) == "table" then
        for i = 1, #canonical.skills do
            local req = canonical.skills[i]
            local perkObj, resolvedName, reqLvl = BlueprintLearner.resolvePerk(req.perk, req.level)
            if perkObj and playerObj.getPerkLevel then
                local okLvl, pLvl = pcall(function() return playerObj:getPerkLevel(perkObj) end)
                if okLvl and type(pLvl) == "number" and pLvl < reqLvl then
                    local rolledBack = rollbackIllegalObjectOnSquare(x, y, z, spriteName)
                    serverLog("ANTICHEAT", string.format(
                        "%s ha costruito '%s' senza skill sufficiente (%s %d/%d) a (%d,%d,%d) [rollback=%s]",
                        getPlayerIdentifier(playerObj), spriteName, tostring(resolvedName), pLvl, reqLvl, x, y, z, tostring(rolledBack)
                    ))
                    return
                end
            end
        end
    end

    local flagsNote = ""
    if staffBypass or ignoreMaterials or ignoreSkills or knowAllRecipes then
        flagsNote = string.format(
            " [staff=%s, knowAll=%s, noMat=%s, noSkill=%s]",
            tostring(staffBypass),
            tostring(knowAllRecipes),
            tostring(ignoreMaterials),
            tostring(ignoreSkills)
        )
    end

    serverLog("BUILD", string.format(
        "%s ha costruito '%s' [sprite=%s, cat=%s] a (%d,%d,%d)%s",
        getPlayerIdentifier(playerObj),
        tostring((canonical and canonical.displayName) or args.displayName or spriteName),
        spriteName,
        tostring((canonical and canonical.category) or args.category or "?"),
        x, y, z,
        flagsNote
    ))
end

local function onClientCommand(module, command, playerObj, args)
    if module ~= BlueprintLearner.MOD_ID then
        return
    end
    local handler = Commands[command]
    if handler then
        local ok, err = pcall(handler, playerObj, args)
        if not ok then
            serverLog("ERROR", "Errore esecuzione comando '" .. tostring(command) .. "': " .. tostring(err))
        end
    end
end

Events.OnClientCommand.Add(onClientCommand)
serverLog("INIT", "Modulo Server inizializzato con successo (v" .. tostring(BlueprintLearner.VERSION) .. ").")
