-- ============================================================================
-- ISBlueprintStudyAction.lua
-- Azione a tempo (ISBaseTimedAction) compatibile Build 41 & Build 42 (SP/MP)
-- per studiare strutture del mondo, leggere progetti su carta scambiati e
-- trascrivere schemi imparati su fogli di carta.
-- ============================================================================

require "TimedActions/ISBaseTimedAction"
require "BlueprintLearner_Shared"

ISBlueprintStudyAction = ISBaseTimedAction:derive("ISBlueprintStudyAction")

function ISBlueprintStudyAction:isValid()
    if not self.character or self.character:isDead() then
        return false
    end
    if type(self.schema) ~= "table" then
        return false
    end

    if self.mode == "read_paper" then
        if not self.blueprintItem then
            return false
        end
        local inv = self.character:getInventory()
        return inv ~= nil and inv:contains(self.blueprintItem)
    end

    if self.mode == "transcribe" then
        if not BlueprintLearner.allowTradingBlueprints() then
            return false
        end
        local blankPaper = BlueprintLearner.findBlankSheetPaper(self.character)
        if not blankPaper then
            return false
        end
        if BlueprintLearner.requirePaperAndPen() then
            local _, penItem = BlueprintLearner.findStudyTools(self.character)
            if not penItem then
                return false
            end
        end
        return true
    end

    -- Modalita' default: studio di un oggetto/struttura nel mondo
    if not self.targetSquare then
        return false
    end
    local px, py = self.character:getX(), self.character:getY()
    local sx, sy = self.targetSquare:getX() + 0.5, self.targetSquare:getY() + 0.5
    if IsoUtils and IsoUtils.DistanceTo then
        if IsoUtils.DistanceTo(px, py, sx, sy) > 5.0 then
            return false
        end
    end

    if BlueprintLearner.requirePaperAndPen() and not BlueprintLearner.isBuildCheatActive(self.character) then
        local paperItem, penItem = BlueprintLearner.findStudyTools(self.character)
        if not paperItem or not penItem then
            return false
        end
    end

    return true
end

function ISBlueprintStudyAction:waitToStart()
    if self.mode == "world" then
        if self.targetObject and self.character.faceThisObject then
            pcall(function() self.character:faceThisObject(self.targetObject) end)
        elseif self.targetSquare and self.character.faceLocation then
            pcall(function()
                self.character:faceLocation(self.targetSquare:getX(), self.targetSquare:getY())
            end)
        end
        if self.character.shouldBeTurning then
            return self.character:shouldBeTurning()
        end
    end
    return false
end

function ISBlueprintStudyAction:update()
    if self.mode == "world" then
        if self.targetObject and self.character.faceThisObject then
            pcall(function() self.character:faceThisObject(self.targetObject) end)
        elseif self.targetSquare and self.character.faceLocation then
            pcall(function()
                self.character:faceLocation(self.targetSquare:getX(), self.targetSquare:getY())
            end)
        end
    end

    if self.paperItem and self.paperItem.setJobDelta then
        pcall(function() self.paperItem:setJobDelta(self:getJobDelta()) end)
    end
    if self.blueprintItem and self.blueprintItem.setJobDelta then
        pcall(function() self.blueprintItem:setJobDelta(self:getJobDelta()) end)
    end

    if Metabolics and Metabolics.LightWork and self.character.setMetabolicTarget then
        pcall(function() self.character:setMetabolicTarget(Metabolics.LightWork) end)
    end
end

function ISBlueprintStudyAction:start()
    local paperItem, penItem = BlueprintLearner.findStudyTools(self.character)
    self.paperItem = (self.mode == "transcribe") and BlueprintLearner.findBlankSheetPaper(self.character) or paperItem
    self.penItem = penItem

    local jobLabel = (self.schema and self.schema.displayName) or "Progetto"
    if self.paperItem and self.paperItem.setJobType and self.paperItem.setJobDelta then
        pcall(function()
            self.paperItem:setJobType(jobLabel)
            self.paperItem:setJobDelta(0.0)
        end)
    end
    if self.blueprintItem and self.blueprintItem.setJobType and self.blueprintItem.setJobDelta then
        pcall(function()
            self.blueprintItem:setJobType(jobLabel)
            self.blueprintItem:setJobDelta(0.0)
        end)
    end

    -- Animazione scrittura su taccuino/foglio se presenti, altrimenti ispezione visiva
    local handSecondary = self.blueprintItem or self.paperItem
    if handSecondary then
        self:setActionAnim("Read")
        pcall(function() self:setAnimVariable("ReadType", "book") end)
        pcall(function() self:setOverrideHandModels(self.penItem, handSecondary) end)
    else
        self:setActionAnim("Loot")
        pcall(function() self:setAnimVariable("LootPosition", "Mid") end)
        pcall(function() self:setOverrideHandModels(nil, nil) end)
    end

    -- Effetto sonoro leggero di scrittura/sfoglio carta
    pcall(function()
        local emitter = self.character:getEmitter()
        if emitter then
            if self.mode == "read_paper" then
                self.soundId = emitter:playSound("PageFlipBook")
            else
                self.soundId = emitter:playSound("WriteOnPaper")
                if not self.soundId or self.soundId == 0 then
                    self.soundId = emitter:playSound("PageFlipBook")
                end
            end
        end
    end)
end

function ISBlueprintStudyAction:stop()
    if self.soundId and self.character and self.character.getEmitter then
        pcall(function()
            local emitter = self.character:getEmitter()
            if emitter and emitter:isPlaying(self.soundId) then
                emitter:stopSound(self.soundId)
            end
        end)
    end
    if self.paperItem and self.paperItem.setJobDelta then
        pcall(function() self.paperItem:setJobDelta(0.0) end)
    end
    if self.blueprintItem and self.blueprintItem.setJobDelta then
        pcall(function() self.blueprintItem:setJobDelta(0.0) end)
    end
    ISBaseTimedAction.stop(self)
end

local function createTranscribedPaperItem(schema)
    local newItem = nil
    pcall(function()
        if InventoryItemFactory and InventoryItemFactory.CreateItem then
            newItem = InventoryItemFactory.CreateItem("Base.SheetPaper2")
        elseif type(instanceItem) == "function" then
            newItem = instanceItem("Base.SheetPaper2")
        end
    end)
    if not newItem then
        return nil
    end

    local prefix = BlueprintLearner.tr("UI_BlueprintLearner_PaperItemPrefix", "Progetto: ")
    local customTitle = prefix .. tostring(schema.displayName or "Struttura")

    pcall(function()
        newItem:setName(customTitle)
        if newItem.setCustomName then
            newItem:setCustomName(true)
        end
        local md = newItem:getModData()
        local cleanCopy = BlueprintLearner.deepCopySchema(schema)
        md.BlueprintLearner_Blueprint = cleanCopy
        md.BlueprintLearner_Schema = cleanCopy
    end)

    return newItem
end

function ISBlueprintStudyAction:perform()
    if self.soundId and self.character and self.character.getEmitter then
        pcall(function()
            local emitter = self.character:getEmitter()
            if emitter and emitter:isPlaying(self.soundId) then
                emitter:stopSound(self.soundId)
            end
        end)
    end
    if self.paperItem and self.paperItem.setJobDelta then
        pcall(function() self.paperItem:setJobDelta(0.0) end)
    end
    if self.blueprintItem and self.blueprintItem.setJobDelta then
        pcall(function() self.blueprintItem:setJobDelta(0.0) end)
    end

    if self.mode == "transcribe" then
        local blankSheet, sheetContainer = BlueprintLearner.findBlankSheetPaper(self.character)
        if blankSheet and sheetContainer then
            BlueprintLearner.removeSingleItemSafe(sheetContainer, blankSheet, nil, nil)

            local newBlueprintPaper = createTranscribedPaperItem(self.schema)
            local mainInv = self.character:getInventory()
            if newBlueprintPaper and mainInv then
                mainInv:AddItem(newBlueprintPaper)
                if isClient and isClient() and type(sendAddItemToContainer) == "function" then
                    pcall(sendAddItemToContainer, mainInv, newBlueprintPaper)
                end
                if isClient and isClient() and type(sendClientCommand) == "function" then
                    pcall(sendClientCommand, self.character, BlueprintLearner.MOD_ID, "TranscribeBlueprint", {
                        spriteKey = self.schema.key,
                        displayName = self.schema.displayName,
                    })
                end

                local msg = BlueprintLearner.tr("UI_BlueprintLearner_TranscribedSay", "Ho trascritto il progetto: ")
                    .. tostring(self.schema.displayName)
                pcall(function() self.character:Say(msg) end)
            end
        end
    else
        -- Salva lo schema imparato nel ModData del personaggio e sincronizza col server
        local saved = BlueprintLearner.saveLearnedSchema(self.character, self.schema)
        if saved then
            if isClient and isClient() and type(sendClientCommand) == "function" then
                pcall(sendClientCommand, self.character, BlueprintLearner.MOD_ID, "LearnBlueprint", {
                    spriteKey = self.schema.key,
                    source = self.mode,
                    schema = BlueprintLearner.deepCopySchema(self.schema),
                })
            end

            local msg = BlueprintLearner.tr("UI_BlueprintLearner_LearnedSay", "Ho imparato a costruire: ")
                .. tostring(self.schema.displayName)
            pcall(function() self.character:Say(msg) end)
        end
    end

    ISBaseTimedAction.perform(self)
end

function ISBlueprintStudyAction:getDuration()
    if self.character and self.character.isTimedActionInstant and self.character:isTimedActionInstant() then
        return 1
    end
    return self.durationTicks or 200
end

function ISBlueprintStudyAction:new(character, targetObject, targetSquare, schema, mode, blueprintItem)
    local o = ISBaseTimedAction.new(self, character)
    o.character = character
    o.targetObject = targetObject
    o.targetSquare = targetSquare or (targetObject and targetObject.getSquare and targetObject:getSquare()) or nil
    o.schema = BlueprintLearner.deepCopySchema(schema)
    o.mode = mode or "world"
    o.blueprintItem = blueprintItem
    o.stopOnWalk = (o.mode == "world")
    o.stopOnRun = true

    local ticks = tonumber(schema and schema.studyTime) or 200
    if o.mode == "read_paper" then
        ticks = 150
    elseif o.mode == "transcribe" then
        ticks = 180
    end
    if ticks < 150 then ticks = 150 end
    if ticks > 300 then ticks = 300 end

    o.durationTicks = ticks
    o.maxTime = o:getDuration()
    return o
end

return ISBlueprintStudyAction
