-- ============================================================================
-- ISBlueprintCatalogWindow.lua
-- Finestra catalogo completa (SP & Admin MP, Build 41 & Build 42) attivabile
-- con AdminKnowAllRecipes: sfoglia tutti gli sprite costruibili vanilla + mod
-- senza modificare player:getModData().BlueprintLearner_Known.
-- ============================================================================

if isServer and isServer() and not (isClient and isClient()) then
    return
end

require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISRichTextPanel"
require "BlueprintLearner_Shared"
require "ISLearnedStructure"

ISBlueprintCatalogWindow = ISCollapsableWindow:derive("ISBlueprintCatalogWindow")
ISBlueprintCatalogWindow.instance = nil

local COLOR_GREEN = "<RGB:0.25,1,0.25>"
local COLOR_RED = "<RGB:1,0.28,0.28>"
local COLOR_GOLD = "<RGB:1,0.85,0.35>"
local COLOR_CYAN = "<RGB:0.4,0.85,1>"
local COLOR_WHITE = "<RGB:0.92,0.92,0.92>"
local COLOR_GRAY = "<RGB:0.68,0.68,0.68>"

local function getSpritePreviewTexture(spriteName)
    if type(spriteName) ~= "string" or spriteName == "" then
        return nil
    end
    local ok, tex = pcall(function()
        if type(getTexture) == "function" then
            local t = getTexture(spriteName)
            if t then return t end
        end
        local spr = getSprite and getSprite(spriteName) or nil
        if spr and spr.getTextureForCurrentFrame and IsoDirections and IsoDirections.N then
            return spr:getTextureForCurrentFrame(IsoDirections.N)
        end
        return nil
    end)
    if ok then return tex end
    return nil
end

function ISBlueprintCatalogWindow:createChildren()
    ISCollapsableWindow.createChildren(self)

    local pad = 10
    local topY = self:titleBarHeight() + 8
    local win = self

    -- Barra pulsanti categoria
    local cats = {
        { id = "ALL", label = BlueprintLearner.tr("UI_BlueprintLearner_CatalogAll", "Tutti") },
        { id = "Walls", label = BlueprintLearner.getCategoryLabel("Walls") },
        { id = "Floors", label = BlueprintLearner.getCategoryLabel("Floors") },
        { id = "Fences", label = BlueprintLearner.getCategoryLabel("Fences") },
        { id = "SignsAndDecor", label = BlueprintLearner.getCategoryLabel("SignsAndDecor") },
    }

    self.catButtons = {}
    local btnX = pad
    local btnH = 24
    for i = 1, #cats do
        local c = cats[i]
        local btnW = (c.id == "SignsAndDecor") and 145 or ((c.id == "ALL") and 72 or 96)
        local btn = ISButton:new(btnX, topY, btnW, btnH, c.label, self, function()
            win.selectedCategory = c.id
            win:updateCategoryButtonColors()
            win:refreshList()
        end)
        btn:initialise()
        btn:instantiate()
        self:addChild(btn)
        self.catButtons[c.id] = btn
        btnX = btnX + btnW + 6
    end

    -- Barra di ricerca
    local searchY = topY + btnH + 8
    local searchW = 300
    self.searchBox = ISTextEntryBox:new("", pad + 56, searchY, searchW, 22)
    self.searchBox:initialise()
    self.searchBox:instantiate()
    self.searchBox.onTextChange = function()
        win:refreshList()
    end
    self:addChild(self.searchBox)

    -- Lista scorrevole a sinistra
    local listY = searchY + 30
    local listW = 370
    local bottomArea = 42
    local listH = self.height - listY - bottomArea

    self.listBox = ISScrollingListBox:new(pad, listY, listW, listH)
    self.listBox:initialise()
    self.listBox:instantiate()
    self.listBox.itemheight = 38
    self.listBox.selected = 0
    self.listBox.font = UIFont.Small
    self.listBox.drawBorder = true
    self.listBox.doDrawItem = function(listbox, y, item, alt)
        if not item or not item.item then
            return y + listbox.itemheight
        end
        local schema = item.item
        local isSelected = (listbox.selected == item.index)
        if isSelected then
            listbox:drawRect(0, y, listbox:getWidth(), listbox.itemheight - 1, 0.35, 0.25, 0.55, 0.85)
        elseif alt then
            listbox:drawRect(0, y, listbox:getWidth(), listbox.itemheight - 1, 0.12, 0.15, 0.15, 0.18)
        end

        local sprName = schema.westSprite or schema.northSprite or schema.sourceSprite
        local tex = getSpritePreviewTexture(sprName)
        if tex then
            pcall(function()
                listbox:drawTextureScaledAspect(tex, 6, y + 3, 30, 30, 1, 1, 1, 1)
            end)
        end

        listbox:drawText(tostring(schema.displayName or "?"), 44, y + 4, 0.95, 0.95, 0.95, 1, UIFont.Small)
        local subLine = string.format("[%s] %s", BlueprintLearner.getCategoryLabel(schema.category), tostring(schema.key or ""))
        listbox:drawText(subLine, 44, y + 19, 0.65, 0.72, 0.8, 1, UIFont.Small)
        return y + listbox.itemheight
    end
    self.listBox.onmousedown = function(listbox, x, y)
        ISScrollingListBox.onmousedown(listbox, x, y)
        win:updateSelectedDetail()
    end
    self.listBox.onMouseDoubleClick = function(listbox, x, y)
        win:updateSelectedDetail()
        win:onClickBuild()
    end
    self:addChild(self.listBox)

    -- Pannello dettagli a destra
    local detX = pad + listW + 10
    local detW = self.width - detX - pad
    local detPreviewOffset = 88
    self.detailPanel = ISRichTextPanel:new(detX, listY + detPreviewOffset, detW, listH - detPreviewOffset)
    self.detailPanel:initialise()
    self.detailPanel:instantiate()
    self.detailPanel.autosetheight = false
    self.detailPanel.clip = true
    self.detailPanel.backgroundColor = { r = 0.05, g = 0.05, b = 0.07, a = 0.65 }
    self.detailPanel.borderColor = { r = 0.4, g = 0.4, b = 0.45, a = 0.8 }
    self:addChild(self.detailPanel)

    -- Pulsanti inferiori
    local footY = self.height - 34
    self.buildBtn = ISButton:new(detX, footY, 130, 24, BlueprintLearner.tr("UI_BlueprintLearner_CatalogBuildBtn", "Costruisci"), self, self.onClickBuild)
    self.buildBtn:initialise()
    self.buildBtn:instantiate()
    self.buildBtn.enable = false
    self:addChild(self.buildBtn)

    self.refreshBtn = ISButton:new(pad, footY, 110, 24, BlueprintLearner.tr("UI_BlueprintLearner_CatalogRefreshBtn", "Aggiorna"), self, function()
        BlueprintLearner.getAdminCatalog(true)
        win:refreshList()
    end)
    self.refreshBtn:initialise()
    self.refreshBtn:instantiate()
    self:addChild(self.refreshBtn)

    self.closeBtn = ISButton:new(self.width - pad - 90, footY, 90, 24, BlueprintLearner.tr("UI_BlueprintLearner_CatalogCloseBtn", "Chiudi"), self, function()
        win:close()
    end)
    self.closeBtn:initialise()
    self.closeBtn:instantiate()
    self:addChild(self.closeBtn)

    self:updateCategoryButtonColors()
    self:refreshList()
end

function ISBlueprintCatalogWindow:updateCategoryButtonColors()
    for id, btn in pairs(self.catButtons or {}) do
        if id == self.selectedCategory then
            btn.backgroundColor = { r = 0.18, g = 0.45, b = 0.25, a = 0.9 }
        else
            btn.backgroundColor = { r = 0.1, g = 0.1, b = 0.12, a = 0.85 }
        end
    end
end

function ISBlueprintCatalogWindow:refreshList()
    if not self.listBox then return end
    self.listBox:clear()

    local playerObj = getSpecificPlayer and getSpecificPlayer(self.playerNum) or nil
    if not playerObj or not BlueprintLearner.canKnowAllRecipes(playerObj) then
        self:close()
        return
    end

    local catalog = BlueprintLearner.getAdminCatalog(false)
    local sourceList = (self.selectedCategory == "ALL")
        and (catalog.all or {})
        or ((catalog.byCategory and catalog.byCategory[self.selectedCategory]) or {})

    local query = ""
    if self.searchBox and self.searchBox.getInternalText then
        query = tostring(self.searchBox:getInternalText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    elseif self.searchBox and self.searchBox.getText then
        query = tostring(self.searchBox:getText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    end

    for i = 1, #sourceList do
        local schema = sourceList[i]
        local matches = true
        if query ~= "" then
            local nameLower = tostring(schema.displayName or ""):lower()
            local keyLower = tostring(schema.key or ""):lower()
            local matLower = tostring(schema.materialKind or ""):lower()
            matches = (nameLower:find(query, 1, true) ~= nil)
                or (keyLower:find(query, 1, true) ~= nil)
                or (matLower:find(query, 1, true) ~= nil)
        end
        if matches then
            self.listBox:addItem(schema.displayName or schema.key, schema)
        end
    end

    if #self.listBox.items > 0 then
        self.listBox.selected = 1
    else
        self.listBox.selected = 0
    end
    self:updateSelectedDetail()
end

function ISBlueprintCatalogWindow:getSelectedSchema()
    if not self.listBox or not self.listBox.items or self.listBox.selected <= 0 then
        return nil
    end
    local entry = self.listBox.items[self.listBox.selected]
    return entry and entry.item or nil
end

function ISBlueprintCatalogWindow:updateSelectedDetail()
    local schema = self:getSelectedSchema()
    local playerObj = getSpecificPlayer and getSpecificPlayer(self.playerNum) or nil
    if not schema or not playerObj or not self.detailPanel then
        self.selectedSchema = nil
        if self.detailPanel then
            self.detailPanel:setText(COLOR_GRAY .. "Seleziona una struttura dalla lista per vedere dettagli e requisiti.")
            self.detailPanel:paginate()
        end
        if self.buildBtn then
            self.buildBtn.enable = false
        end
        return
    end

    self.selectedSchema = schema
    local check = BlueprintLearner.checkBuildRequirements(playerObj, playerObj:getSquare(), schema)
    local known = BlueprintLearner.isSchemaKnown(playerObj, schema)

    local lines = {}
    lines[#lines + 1] = COLOR_GOLD .. tostring(schema.displayName)
    lines[#lines + 1] = COLOR_GRAY .. "Sprite: " .. tostring(schema.key)
    lines[#lines + 1] = COLOR_WHITE .. "Categoria: " .. COLOR_CYAN .. BlueprintLearner.getCategoryLabel(schema.category)
    lines[#lines + 1] = COLOR_WHITE .. "Stato studio: " .. (known and (COLOR_GREEN .. "Gia' imparato") or (COLOR_GOLD .. "Sbloccato (Admin/SP)"))
    lines[#lines + 1] = COLOR_GRAY .. (schema.isRotatable and "Orientamento: Rotabile con [R]" or "Orientamento: Singolo")

    if #check.skillDetails > 0 then
        lines[#lines + 1] = " <LINE> " .. COLOR_GOLD .. "Skill richiesta:"
        local ignTag = BlueprintLearner.tr("UI_BlueprintLearner_AdminIgnoreSkillTag", " [Ignorata - Admin/SP]")
        for i = 1, #check.skillDetails do
            local s = check.skillDetails[i]
            local col = s.satisfied and COLOR_GREEN or COLOR_RED
            local suffix = s.ignoredByAdmin and ignTag or ""
            lines[#lines + 1] = string.format("%s - %s Lv. %d (%d/%d)%s", col, s.displayName, s.required, s.current, s.required, suffix)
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
                lines[#lines + 1] = string.format("%s - %s x%d%s (non consumato)", COLOR_GRAY, m.displayName, m.required, unitLabel)
            end
        else
            for i = 1, #check.materialDetails do
                local m = check.materialDetails[i]
                local col = m.satisfied and COLOR_GREEN or COLOR_RED
                local unitLabel = m.isToolUses and " cariche" or ""
                lines[#lines + 1] = string.format("%s - %s: %d / %d%s", col, m.displayName, m.available, m.required, unitLabel)
            end
        end
    end

    self.detailPanel:setText(table.concat(lines, " <LINE> "))
    self.detailPanel:paginate()
    if self.buildBtn then
        self.buildBtn.enable = (check.canBuild == true)
    end
end

function ISBlueprintCatalogWindow:prerender()
    ISCollapsableWindow.prerender(self)
    local pad = 10
    local searchY = self:titleBarHeight() + 8 + 24 + 8
    self:drawText(BlueprintLearner.tr("UI_BlueprintLearner_CatalogSearch", "Cerca:"), pad, searchY + 3, 0.9, 0.9, 0.9, 1, UIFont.Small)

    local count = (self.listBox and self.listBox.items) and #self.listBox.items or 0
    self:drawText(string.format("(%d)", count), pad + 365, searchY + 3, 0.7, 0.85, 1.0, 1, UIFont.Small)

    if self.selectedSchema and self.detailPanel then
        local detX = self.detailPanel:getX()
        local previewY = self.detailPanel:getY() - 82
        self:drawRect(detX, previewY, 76, 76, 0.6, 0.05, 0.05, 0.08)
        self:drawRectBorder(detX, previewY, 76, 76, 0.8, 0.45, 0.45, 0.5)
        local sprName = self.selectedSchema.westSprite or self.selectedSchema.northSprite or self.selectedSchema.sourceSprite
        local tex = getSpritePreviewTexture(sprName)
        if tex then
            pcall(function()
                self:drawTextureScaledAspect(tex, detX + 6, previewY + 6, 64, 64, 1, 1, 1, 1)
            end)
        end
    end
end

function ISBlueprintCatalogWindow:onClickBuild()
    local schema = self:getSelectedSchema()
    local playerObj = getSpecificPlayer and getSpecificPlayer(self.playerNum) or nil
    if not schema or not playerObj or playerObj:isDead() then
        return
    end
    local check = BlueprintLearner.checkBuildRequirements(playerObj, playerObj:getSquare(), schema)
    if not check.canBuild then
        return
    end
    local cell = getCell and getCell() or nil
    if cell then
        local building = ISLearnedStructure:new(self.playerNum, schema)
        cell:setDrag(building, self.playerNum)
    end
end

function ISBlueprintCatalogWindow:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if ISBlueprintCatalogWindow.instance == self then
        ISBlueprintCatalogWindow.instance = nil
    end
end

function ISBlueprintCatalogWindow:new(x, y, width, height, playerNum)
    local o = ISCollapsableWindow:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.title = BlueprintLearner.tr("UI_BlueprintLearner_CatalogTitle", "BlueprintLearner - Catalogo Schemi (Admin/SP)")
    o.playerNum = playerNum or 0
    o.selectedCategory = "ALL"
    o.selectedSchema = nil
    o:setResizable(false)
    return o
end

function ISBlueprintCatalogWindow.openForPlayer(playerNum)
    local playerObj = getSpecificPlayer and getSpecificPlayer(playerNum or 0) or nil
    if not playerObj or not BlueprintLearner.canKnowAllRecipes(playerObj) then
        return nil
    end
    if ISBlueprintCatalogWindow.instance then
        local win = ISBlueprintCatalogWindow.instance
        win.playerNum = playerNum or 0
        win:setVisible(true)
        win:bringToTop()
        win:refreshList()
        return win
    end

    local core = getCore and getCore() or nil
    local sw = core and core:getScreenWidth() or 1280
    local sh = core and core:getScreenHeight() or 720
    local w = math.min(760, sw - 40)
    local h = math.min(540, sh - 60)
    local x = math.floor((sw - w) / 2)
    local y = math.floor((sh - h) / 2)

    local win = ISBlueprintCatalogWindow:new(x, y, w, h, playerNum or 0)
    win:initialise()
    win:addToUIManager()
    win:setVisible(true)
    ISBlueprintCatalogWindow.instance = win
    return win
end

return ISBlueprintCatalogWindow
