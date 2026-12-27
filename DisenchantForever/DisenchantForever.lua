-- Disenchant Forever
-- Boton que apunta al siguiente objeto desencantable de las bolsas.
-- El juego no deja desencantar en automatico, asi que toca un clic por objeto.

local ADDON, ns = ...

local PREFIX = "|cffa335eeDisenchant Forever|r: "
local DISENCHANT_SPELL = 13262
local SKILL_ENCHANTING = 333    -- linea de habilidad de Encantamiento en GetProfessionInfo

local QUALITY_UNCOMMON, QUALITY_RARE, QUALITY_EPIC = 2, 3, 4

-- OwnLoot.lua es nuevo: con un /reload sin reiniciar el juego aun no esta cargado
local OWN_LOOT = ns.ownLoot or {}
local CLASS_WEAPON, CLASS_ARMOR = 2, 4
-- lo mismo con Learn.lua
local Learn = ns.learn

local DEFAULTS = {
    epicos     = false,     -- epicos fuera por defecto
    raros      = true,
    materiales = true,      -- lo que da al desencantar, en las ventanitas de objetos y del boton
    salvager   = false,     -- contar el Arcane Salvager en lo que da y lo que vale
    mando      = false,     -- modo mando: oculto sigue apuntando, para pulsarlo con una macro
    locked     = false,
    point      = "CENTER",
    relPoint   = "CENTER",
    x          = 200,
    y          = 0,
    -- hidden: true/false si el jugador eligio ocultarlo o mostrarlo; sin elegir (nil)
    -- se ve solo si el personaje sabe desencantar. No va aqui: el nil es un valor.
}

local db
local button, banButton, optionsButton, salvagerButton, icon, countText, nameText
local options
local spellName
local current           -- enlace del objeto al que apunta el boton
local currentBound      -- si ese objeto esta ligado
local pending           -- refresco pendiente hasta salir de combate
local positionPending   -- recolocar pendiente hasta salir de combate
local tooltipError      -- ultimo fallo al escribir en una ventanita, para /dis status

-- se llaman entre ellas
local Refresh, RefreshOptions, PrintState

-- La clave es el ingles. Idioma sin traducir -> se ve la clave.
local L = setmetatable({}, { __index = function(_, key) return key end })

for key, value in pairs(ns.L[(GetLocale and GetLocale()) or "enUS"] or {}) do
    L[key] = value
end

local S = ns.style

-- traducir antes de formatear, que el orden cambia segun el idioma
local function Say(text, ...)
    local message = L[text]
    if select("#", ...) > 0 then
        message = string.format(message, ...)
    end
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- en este cliente unas estan en C_Item/C_Container y otras sueltas
local NumSlots       = (C_Container and C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
local ContainerInfo  = (C_Container and C_Container.GetContainerItemInfo) or _G.GetContainerItemInfo
local GetInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
local GetInfo        = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo

local function SpellName(spellID)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(spellID)
        if type(info) == "table" then return info.name end
        return info
    end
    if _G.GetSpellInfo then
        return (_G.GetSpellInfo(spellID))
    end
    return nil
end

local function InCombat()
    return InCombatLockdown and InCombatLockdown()
end

-- nil si la funcion no existe, falla o da un valor secreto
local function Ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(value)) then return nil end
    return value
end

local function HasEnchanting()
    local first, second = GetProfessions()
    for _, index in pairs({ first, second }) do
        if select(7, GetProfessionInfo(index)) == SKILL_ENCHANTING then return true end
    end
    return false
end

-- el hechizo aprendido o la profesion. Si nada responde se da por sabido:
-- mejor que sobre el boton a que se le esconda a un encantador.
local function KnowsDisenchant()
    local spellbook = C_SpellBook and C_SpellBook.IsSpellKnown
    local checks = {
        function() return Ask(_G.IsPlayerSpell, DISENCHANT_SPELL) end,
        function() return Ask(spellbook, DISENCHANT_SPELL) end,
        function() return Ask(_G.IsSpellKnown, DISENCHANT_SPELL) end,
        function() return Ask(HasEnchanting) end,
    }
    local answered = false
    for _, check in ipairs(checks) do
        local known = check()
        if known == true then return true end
        if known ~= nil then answered = true end
    end
    return not answered
end

-- dos firmas posibles segun la version
-- enlace, calidad, icono y si esta ligado
local function SlotContents(bag, slot)
    if not ContainerInfo then return nil end

    local info = ContainerInfo(bag, slot)
    if type(info) == "table" then
        return info.hyperlink, info.quality, info.iconFileID, info.isBound
    end

    -- firma antigua
    local texture, _, _, quality, _, _, link, _, _, _, bound = ContainerInfo(bag, slot)
    return link, quality, texture, bound
end

local function ClassOf(link)
    if GetInfoInstant then
        local _, _, _, _, _, classID = GetInfoInstant(link)
        return classID
    end
    if GetInfo then
        local _, _, _, _, _, _, _, _, _, _, _, classID = GetInfo(link)
        return classID
    end
    return nil
end

local function MaxQuality()
    if db.epicos then return QUALITY_EPIC end
    if db.raros then return QUALITY_RARE end
    return QUALITY_UNCOMMON
end

-- el veto va por itemID, asi vale para todos los iguales
local function ItemIDOf(link)
    if not link then return nil end

    if GetInfoInstant then
        local itemID = GetInfoInstant(link)
        if itemID then return itemID end
    end

    -- del enlace, por si acaso
    return tonumber(string.match(tostring(link), "item:(%d+)"))
end

local function IsBanned(link)
    local itemID = ItemIDOf(link)
    return itemID ~= nil and db.baneados[itemID] ~= nil
end

-- lo blanco y lo gris no se puede desencantar
local function IsCandidate(link, quality)
    if not link or not quality then return false end
    if quality < QUALITY_UNCOMMON or quality > MaxQuality() then return false end
    if IsBanned(link) then return false end
    -- lo que el juego no deja desencantar: el hechizo falla y el boton se quedaba parado ahi
    local itemID = ItemIDOf(link)
    if itemID and ns.noDisenchant[itemID] then return false end
    -- los que se desencantan en su propio botin pueden ser de otra clase, como las efigies de cera
    if itemID and OWN_LOOT[itemID] then return true end
    local classID = ClassOf(link)
    return classID == CLASS_WEAPON or classID == CLASS_ARMOR
end

local function FindNext()
    if not NumSlots then return nil, 0 end

    local first, total = nil, 0
    for bag = 0, 4 do
        for slot = 1, (NumSlots(bag) or 0) do
            local link, quality, texture, bound = SlotContents(bag, slot)
            if IsCandidate(link, quality) then
                total = total + 1
                if not first then
                    first = { bag = bag, slot = slot, link = link, texture = texture, bound = bound }
                end
            end
        end
    end
    return first, total
end

-- ------------------------------------------------------------- materiales

local M = ns.materials
local SALVAGER_ITEM, SALVAGER_ICON = 279985, 986482
local SALVAGER_BUFF = 1283701
local AFTER_CUT = 0.95            -- la casa de subastas se queda un 5%
local CALLER = "Disenchant Forever"     -- Auctionator pide el nombre de quien pregunta

local DetailedLevel = (C_Item and C_Item.GetDetailedItemLevelInfo) or _G.GetDetailedItemLevelInfo
local NameByID      = C_Item and C_Item.GetItemNameByID
local IconByID      = (C_Item and C_Item.GetItemIconByID) or _G.GetItemIcon

local function Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    if GetMoneyString then return GetMoneyString(copper, true) end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function MaterialName(itemID)
    return (NameByID and NameByID(itemID)) or M.names[itemID]
end

local function SalvagerName()
    return (NameByID and NameByID(SALVAGER_ITEM)) or "Arcane Salvager"
end

-- los precios de subasta salen de Auctionator; sin el, solo los materiales
local function AuctionAPI()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

-- objeto por id o por enlace; nil si no lo sabe
local function AuctionPrice(item)
    local api = AuctionAPI()
    if not api then return nil end
    local get = type(item) == "number" and api.GetAuctionPriceByItemID or api.GetAuctionPriceByItemLink
    if not get then return nil end
    local ok, price = pcall(get, CALLER, item)
    if ok and type(price) == "number" and price > 0 then return price end
    return nil
end

local function MaterialPrice(itemID)
    local price = AuctionPrice(itemID)
    if price then return price end
    local pair = M.pairs[itemID]
    local other = pair and AuctionPrice(pair[1])
    return other and other * pair[2]
end

-- tramo de un objeto (enlace o id) y su precio de tienda
local function DisenchantOf(item)
    if not item or not GetInfo then return nil end
    local itemID = type(item) == "number" and item or ItemIDOf(item)
    if itemID and ns.noDisenchant[itemID] then return nil end
    local _, _, quality, level, _, _, _, _, _, _, sellPrice, classID = GetInfo(item)
    -- lo que no se vende en la tienda casi nunca se deja desencantar
    if not quality or not sellPrice or sellPrice <= 0 then return nil end
    if DetailedLevel then level = DetailedLevel(item) or level end
    local row, key = M.Find(classID, quality, level, itemID, db.salvager)
    if row and Learn then row = Learn.Row(row, key) end
    return row, sellPrice
end

-- 75, 0.5, 99.5
local function Percent(chance)
    if chance < 1 or chance > 99 then return string.format("%.1f%%", chance):gsub("%.0%%", "%%") .. "" end
    return string.format("%.0f%%", chance)
end

-- de donde salen los numeros, si hay desencantados propios
local function OwnLine(row)
    if not row.own then return nil end
    if row.unconfirmed then
        return string.format(L["Your own disenchants so far: %d of %d"], row.own, Learn.ENOUGH)
    end
    if row.blend then
        return row.own >= Learn.ENOUGH and string.format(L["Counts %d disenchants of your own"], row.own)
    end
    return string.format(L[row.few and "From %d disenchants of your own, too few for advice"
        or "From %d disenchants of your own"], row.own)
end

-- los textos del juego para lo que no se puede subastar; no todos existen en cada cliente
local BOUND_TEXTS = {}
for _, name in ipairs({ "ITEM_SOULBOUND", "ITEM_BIND_ON_PICKUP", "ITEM_BIND_QUEST", "ITEM_ACCOUNTBOUND",
    "ITEM_BIND_TO_ACCOUNT", "ITEM_BNETACCOUNTBOUND", "ITEM_BIND_TO_BNETACCOUNT" }) do
    if _G[name] then BOUND_TEXTS[_G[name]] = true end
end

-- si la ventanita dice que esta ligado; el enlace solo no lo dice
local function TooltipSaysBound(tooltip)
    local name = tooltip:GetName()
    if not name then return false end
    for i = 2, tooltip:NumLines() or 0 do
        local line = _G[name .. "TextLeft" .. i]
        local text = line and line:GetText()
        -- en combate puede llegar un valor secreto
        if text and not (issecretvalue and issecretvalue(text)) and BOUND_TEXTS[text] then return true end
    end
    return false
end

-- lo que sale y si compensa; false si el objeto no se desencanta.
-- Lo ligado no se compara con la subasta
local function AddDisenchantLines(tooltip, item, bound)
    local gold, text = S.colors.gold, S.colors.text

    -- su botin lo decide el servidor: no hay tramo ni precio que dar
    local itemID = type(item) == "number" and item or ItemIDOf(item)
    if itemID and OWN_LOOT[itemID] then
        tooltip:AddLine(" ")
        tooltip:AddLine(spellName or L["Disenchant"], gold[1], gold[2], gold[3])
        tooltip:AddLine("  " .. L["Gives its own items, not the usual materials"], text[1], text[2], text[3])
        return true
    end

    local row, sellPrice = DisenchantOf(item)
    if not row then return false end

    local priced = AuctionAPI() ~= nil
    local total, complete = M.Value(row, MaterialPrice)

    -- media de lo que se saca; "+?" si falta algun precio
    local value = ""
    if total > 0 then
        value = Money(total) .. (complete and "" or " +?")
    elseif priced then
        value = "?"
    end

    local title = spellName or L["Disenchant"]
    if row.salvager then title = title .. " (" .. SalvagerName() .. ")" end

    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(title, value,
        gold[1], gold[2], gold[3], text[1], text[2], text[3])

    for i = 3, #row do
        local chance, low, high, itemID = unpack(row[i])
        local icon = IconByID and IconByID(itemID)
        local left = string.format("  %s  %s  %s%s",
            row.unconfirmed and "?" or Percent(chance),
            low == high and low or (low .. "-" .. high),
            icon and ("|T" .. icon .. ":0|t ") or "",
            MaterialName(itemID) or "?")
        if row.unconfirmed then
            left = left .. " |cff999999(" .. L["unconfirmed"] .. ")|r"
        end

        local right = ""
        if priced then
            local each = MaterialPrice(itemID)
            right = each and Money(each) or "?"
        end
        tooltip:AddDoubleLine(left, right, text[1], text[2], text[3], text[1], text[2], text[3])
    end

    local own = OwnLine(row)
    if own then tooltip:AddLine("  " .. own, 0.6, 0.6, 0.6) end

    -- con precios a medias solo se puede decir si ya gana desencantar
    if total > 0 and not row.few then
        local best, where = sellPrice, "Better to sell to a vendor"
        local auction = bound and 0 or (AuctionPrice(item) or 0) * AFTER_CUT
        if auction > best then
            best, where = auction, "Better to sell at the auction house"
        end
        -- los materiales tambien se venden en la subasta
        if total * AFTER_CUT > best then
            tooltip:AddLine(L["Better to disenchant"], 0.3, 1, 0.3)
        elseif complete then
            tooltip:AddLine(L[where], 1, 0.6, 0.2)
        end
    end
    return true
end

-- un fallo aqui no puede romper la ventanita de los objetos
local function SafeDisenchantLines(tooltip, item, bound)
    local ok, added = pcall(AddDisenchantLines, tooltip, item, bound)
    if not ok then
        tooltipError = added
        return false
    end
    return added
end

local function OnItemTooltip(tooltip, data)
    if not db or not db.materiales then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end

    local ok, err = pcall(function()
        local _, link = tooltip:GetItem()
        -- en combate puede llegar un valor secreto
        if issecretvalue and issecretvalue(link) then return end
        local item = link or (data and data.id)
        if item and AddDisenchantLines(tooltip, item, TooltipSaysBound(tooltip)) then tooltip:Show() end
    end)
    if not ok then tooltipError = err end
end

local function HookTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
    else
        for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
            tooltip:HookScript("OnTooltipSetItem", function(self) OnItemTooltip(self) end)
        end
    end
end

-- ------------------------------------------------- apuntar lo que se desencanta

local recorder, recordError
local LOOT_EVENTS = { LOOT_READY = true, LOOT_OPENED = true }

-- armas y armaduras de las bolsas, por enlace
local function GearInBags()
    local gear = {}
    for bag = 0, 4 do
        for slot = 1, (NumSlots(bag) or 0) do
            local link, quality = SlotContents(bag, slot)
            if link and quality and quality >= QUALITY_UNCOMMON then
                local classID = ClassOf(link)
                if classID == CLASS_WEAPON or classID == CLASS_ARMOR then gear[link] = (gear[link] or 0) + 1 end
            end
        end
    end
    return gear
end

-- nil si no se puede saber
local function NearSalvager()
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not get or InCombat() then return nil end
    local ok, aura = pcall(get, SALVAGER_BUFF)
    if not ok then return nil end
    return aura ~= nil
end

-- el unico material del botin y cuantos; el tercer valor es false si aun no ha llegado
local function LootMaterial()
    local slots = GetNumLootItems()
    if slots == 0 then return nil, nil, false end
    local material, total = nil, 0
    for slot = 1, slots do
        local link = GetLootSlotLink(slot)
        local _, _, count = GetLootSlotInfo(slot)
        if not link or not count or count < 1 then return nil, nil, false end
        local itemID = ItemIDOf(link)
        if not M.names[itemID] or (material and material ~= itemID) then return nil, nil, true end
        material, total = itemID, total + count
    end
    return material, total, true
end

local function SaveResult(link, material, count, salvager)
    local itemID = ItemIDOf(link)
    if OWN_LOOT[itemID] then return end
    local _, _, quality, level, _, _, _, _, _, _, _, classID = GetInfo(link)
    if not quality or not level then return end
    if DetailedLevel then level = DetailedLevel(link) or level end
    local row, key = M.Find(classID, quality, level, itemID)
    if not row or not key then return end
    -- un azul que no da su fragmento es de los raros: no dice nada de los demas
    if quality == QUALITY_RARE and row[1] > 20 then
        local expected = false
        for i = 3, #row do expected = expected or row[i][4] == material end
        if not expected then return end
    end
    Learn.Add(key .. (salvager and "+" or ""), material, count)
end

local function StartRecorder()
    if not Learn or not NumSlots or not GetInfo then return end
    DisenchantForeverData = Learn.Init(DisenchantForeverData)
    recorder = Learn.Recorder({ Bags = GearInBags, Salvager = NearSalvager, Loot = LootMaterial, Save = SaveResult })

    local watcher = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        watcher:RegisterUnitEvent(event, "player")
    end
    watcher:RegisterEvent("LOOT_READY")
    watcher:RegisterEvent("LOOT_OPENED")
    watcher:RegisterEvent("BAG_UPDATE_DELAYED")
    -- un fallo aqui no puede molestar al desencantar
    watcher:SetScript("OnEvent", function(_, event, _, guid, spellID)
        local ok, err = pcall(function()
            if LOOT_EVENTS[event] then return recorder.Loot(GetTime()) end
            if event == "BAG_UPDATE_DELAYED" then return recorder.Bags(GetTime()) end
            -- en combate pueden llegar valores secretos
            if issecretvalue and (issecretvalue(spellID) or issecretvalue(guid)) then return end
            if spellID ~= DISENCHANT_SPELL then return end
            if event == "UNIT_SPELLCAST_START" then recorder.Start(guid, GetTime())
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" then recorder.Success(guid, GetTime())
            else recorder.Stop(guid) end
        end)
        if not ok then recordError = err end
    end)
end

local function Forget(confirmed)
    if not recorder then return end
    local all = Learn.Count()
    if all == 0 then
        Say("nothing learned yet.")
    elseif confirmed then
        Learn.Forget()
        Say("forgotten: %d disenchants.", all)
    else
        Say("this deletes what the addon learned from %d disenchants. Type |cffffd100/dis forget yes|r to do it.", all)
    end
end

-- ventana con el texto para copiar y el enlace del formulario
local FORM = "https://forms.gle/FH7qB6KA5ituWatt8"
local exportWindow

-- es para copiar: si se escribe encima vuelve como estaba
local function CopyOnly(box, text)
    box:SetScript("OnTextChanged", function(self, typed)
        if typed then
            self:SetText(text())
            self:HighlightText()
        end
    end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
    box:SetScript("OnEscapePressed", function() exportWindow:Hide() end)
end

local function ShowExport()
    if not recorder then return end
    if Learn.Count() == 0 then
        Say("nothing learned yet.")
        return
    end
    if not exportWindow then
        local window = CreateFrame("Frame", "DisenchantForeverExportar", UIParent)
        window:SetSize(420, 330)
        window:SetPoint("CENTER")
        window:SetFrameStrata("FULLSCREEN_DIALOG")      -- por delante de las opciones
        window:SetClampedToScreen(true)
        window:EnableMouse(true)
        S.Window(window, "Disenchant Forever", -36)

        local close = CreateFrame("Button", nil, window)
        close:SetSize(22, 22)
        close:SetPoint("TOPRIGHT", -8, -8)
        local mark = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        mark:SetPoint("CENTER")
        mark:SetText("x")
        close:SetScript("OnClick", function() window:Hide() end)
        S.Button(close)

        local hint = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", 16, -44)
        hint:SetWidth(388)
        hint:SetJustifyH("LEFT")
        hint:SetTextColor(unpack(S.colors.text))
        hint:SetText(L["Press Ctrl+C to copy it. It holds only counts: no names, characters or realms."])

        local scroll = CreateFrame("ScrollFrame", nil, window)
        scroll:SetPoint("TOPLEFT", 18, -88)
        scroll:SetPoint("BOTTOMRIGHT", -18, 88)
        S.Inset(window, scroll)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject("ChatFontSmall")
        box:SetWidth(380)
        box:SetTextInsets(4, 4, 4, 4)
        scroll:SetScrollChild(box)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local top = self:GetVerticalScrollRange()
            self:SetVerticalScroll(math.min(math.max(self:GetVerticalScroll() - delta * 30, 0), top))
        end)
        CopyOnly(box, function() return window.text end)

        local ask = window:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ask:SetPoint("BOTTOMLEFT", 16, 46)
        ask:SetWidth(388)
        ask:SetJustifyH("LEFT")
        ask:SetTextColor(unpack(S.colors.text))
        ask:SetText(L["Want to help correct the numbers for everybody? Paste it in this form. The link is copied the same way:"])

        local link = CreateFrame("EditBox", nil, window)
        link:SetPoint("BOTTOMLEFT", 18, 18)
        link:SetPoint("BOTTOMRIGHT", -18, 18)
        link:SetHeight(20)
        link:SetAutoFocus(false)
        link:SetFontObject("ChatFontSmall")
        link:SetTextInsets(4, 4, 0, 0)
        S.Inset(window, link)
        CopyOnly(link, function() return FORM end)
        link:SetText(FORM)
        window.link = link
        window.box = box
        exportWindow = window
    end

    local version = Ask(C_AddOns and C_AddOns.GetAddOnMetadata, ADDON, "Version")
    local _, build = GetBuildInfo()
    exportWindow.text = Learn.Export(version, build)
    exportWindow:Show()
    exportWindow.box:SetText(exportWindow.text)
    exportWindow.box:SetFocus()
    exportWindow.box:HighlightText()
end

-- ------------------------------------------------------------------ boton

-- lo que lleva el boton, y la macro en modo mando: el hechizo y luego el objeto
local function Order(target)
    return string.format("/cast %s\n/use %d %d", spellName, target.bag, target.slot)
end

-- deja el boton sin orden; en combate no se puede, se hace al salir
local function Disarm()
    current = nil
    local macro = button:GetAttribute("macrotext")
    if not macro or macro == "" then return end
    if InCombat() then
        pending = true
        return
    end
    pending = nil
    button:SetAttribute("macrotext", "")
end

-- ------------------------------------------------------- la macro del mando
-- Para jugar con mando: el addon reescribe una macro normal con la orden del
-- boton cada vez que cambian las bolsas. Va en la barra de acciones o en un
-- boton del mando, y no depende del boton: funciona oculto o visible.
-- (Un /click al boton no sirve: este cliente no deja que llegue.)

local MACRO_NAME = "Dis. Forever"   -- 16 letras como mucho; igual en todos los idiomas
local MACRO_ICON = "INV_MISC_QUESTIONMARK"  -- la interrogacion: el icono lo pone #showtooltip

local macroPending      -- macro por poner al dia: en combate o con la ventana de macros abierta

local function MacroIndex()
    return GetMacroIndexByName and GetMacroIndexByName(MACRO_NAME) or 0
end

-- icono y ventanita del hechizo; la orden, solo en modo mando y con algo que desencantar
local function MacroBody(target)
    local head = spellName and ("#showtooltip " .. spellName) or "#showtooltip"
    if not db.mando or not target or not spellName then return head end
    return head .. "\n" .. Order(target)
end

-- pone al dia la macro si existe; crearla es cosa del jugador.
-- Sin modo mando se vacia: es general y otro personaje pudo dejarla
-- apuntando a un hueco de sus bolsas.
local function SyncMacro(target)
    local index = MacroIndex()
    if index == 0 then
        macroPending = nil
        return
    end
    local body = MacroBody(target)
    local _, _, now = GetMacroInfo(index)
    if now == body then
        macroPending = nil
        return
    end
    -- con la ventana de macros abierta se pisaria lo que el jugador escribe
    if InCombat() or (MacroFrame and MacroFrame:IsShown()) then
        macroPending = true
        return
    end
    macroPending = nil
    -- nombre e icono sin tocar, como hace la ventana de macros
    pcall(EditMacro, index, nil, nil, body)
end

function Refresh()
    if not button then return end
    if RefreshOptions then RefreshOptions() end

    local shown = button:IsShown()

    -- oculto y sin modo mando no hace falta mirar las bolsas: al mostrarlo se refresca
    local target, total
    if shown or db.mando then target, total = FindNext() end

    SyncMacro(target)

    -- oculto, sin orden: si algo lo pulsara, usaria lo que haya ahora en ese hueco
    if not shown then
        Disarm()
        return
    end

    -- en combate no se puede tocar; se hace al salir
    if InCombat() then
        pending = true
        return
    end
    pending = nil

    if not target or not spellName then
        current = nil
        button:SetAttribute("macrotext", "")
        icon:SetTexture("Interface\\Icons\\INV_Enchant_Disenchant")
        icon:SetDesaturated(true)
        countText:SetText("")
        nameText:SetText(spellName and L["nothing to disenchant"]
            or ("|cffff5555" .. L["no spell"] .. "|r"))
    else
        current, currentBound = target.link, target.bound
        button:SetAttribute("macrotext", Order(target))

        icon:SetTexture(target.texture or "Interface\\Icons\\INV_Enchant_Disenchant")
        icon:SetDesaturated(false)
        countText:SetText(total > 1 and total or "")
        nameText:SetText(target.link)
    end

    -- con el raton encima, que la ventanita siga al objeto nuevo.
    -- Oculta puede seguir teniendo dueno: sin IsShown volveria a salir sola.
    if GameTooltip:IsShown() and GameTooltip:IsOwned(button) then
        button:GetScript("OnEnter")(button)
    end
end

-- ----------------------------------------------------- mostrar y colocar
-- El boton es seguro: en combate el juego no deja mostrarlo, ocultarlo ni
-- moverlo. Se guarda lo que se quiere y se aplica al salir del combate.

-- lo que eligio el jugador; si no eligio, solo si el personaje sabe desencantar
local function WantShown()
    if db.hidden ~= nil then return not db.hidden end
    return KnowsDisenchant()
end

-- false si se queda pendiente del combate
local function ApplyVisibility()
    if not button then return true end
    local want = WantShown()
    if (button:IsShown() and true or false) == want then return true end
    if InCombat() then return false end
    if want then button:Show() else button:Hide() end
    Refresh()
    return true
end

-- eleccion del jugador, guardada por personaje
local function SetShownByChoice(show)
    db.hidden = not show
    if ApplyVisibility() then return true end
    Say(show and "the button will show when combat ends." or "the button will hide when combat ends.")
    return false
end

local function ApplyPosition()
    if InCombat() then
        positionPending = true
        return
    end
    positionPending = nil
    button:ClearAllPoints()
    button:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
end

local function ResetPosition()
    db.point, db.relPoint = DEFAULTS.point, DEFAULTS.relPoint
    db.x, db.y = DEFAULTS.x, DEFAULTS.y
    ApplyPosition()
end

-- una vez por personaje: que no parezca que el addon no carga
local function NoticeHidden()
    if db.hidden ~= nil or db.avisoOculto or KnowsDisenchant() then return end
    db.avisoOculto = true
    Say("this character does not know Disenchant, so the button stays hidden. |cffffd100/dis|r shows it.")
end

-- --------------------------------------------------------- crear la macro

-- la crea si no esta; nil si no se pudo (y lo dice)
local function EnsureMacro()
    local index = MacroIndex()
    if index > 0 then return index end
    if InCombat() then
        Say("macros cannot be made in combat.")
        return nil
    end

    -- generales, que valen para todos los personajes; si no caben, del personaje
    local limits = (Constants and Constants.MacroConsts) or {}
    local maxGeneral = limits.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 120
    local maxOwn = limits.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 18
    local general, own = 0, 0
    if GetNumMacros then general, own = GetNumMacros() end
    local perCharacter
    if (general or 0) >= maxGeneral then
        if (own or 0) >= maxOwn then
            Say("no free macro slots: delete one in /macro and try again.")
            return nil
        end
        perCharacter = true
    end

    local ok, err = pcall(CreateMacro, MACRO_NAME, MACRO_ICON, MacroBody(nil), perCharacter)
    if not ok then
        Say("the game did not let me make the macro: %s", tostring(err))
        return nil
    end
    index = MacroIndex()
    return index > 0 and index or nil
end

local function SetGamepad(on)
    db.mando = on and true or false
    local ready = not db.mando or EnsureMacro()
    Refresh()
    if not db.mando then
        Say("gamepad mode off: the macro \"%s\" does nothing until you turn it back on.", MACRO_NAME)
    elseif ready then
        Say("gamepad mode on: the macro \"%s\" follows the next item, with the button shown or hidden.", MACRO_NAME)
    end
end

-- la crea si hace falta y la deja en el cursor, para soltarla en la barra
local function MakeMacro()
    if not db.mando then
        Say("turn on gamepad mode first: |cffffd100/dis gamepad|r or the options window.")
        return
    end
    if InCombat() then
        Say("macros cannot be made in combat.")
        return
    end
    if not EnsureMacro() then return end
    Refresh()

    local index = MacroIndex()
    if index > 0 and PickupMacro then PickupMacro(index) end
    Say("macro \"%s\" ready and on your cursor: drop it on an action bar. It is also in /macro.", MACRO_NAME)
end

-- la ventana de macros se carga al abrirla; al cerrarla, lo que quedo pendiente
local macroFrameHooked
local function HookMacroFrame()
    if macroFrameHooked or not MacroFrame then return end
    macroFrameHooked = true
    MacroFrame:HookScript("OnHide", function()
        if macroPending and db then Refresh() end
    end)
end

-- --------------------------------------------------------------- vetados

local function BanCurrent()
    local target = FindNext()
    if not target then
        Say("nothing targeted to ban.")
        return
    end

    local itemID = ItemIDOf(target.link)
    if not itemID then
        Say("I cannot identify that item, so I cannot ban it.")
        return
    end

    db.baneados[itemID] = target.link
    Refresh()
    Say("banned: %s. It will not come up again.", target.link)
end

local function ListBanned()
    local count = 0
    for _ in pairs(db.baneados) do count = count + 1 end

    if count == 0 then
        Say("nothing is banned.")
        return
    end

    Say("banned items (%d):", count)
    for itemID, link in pairs(db.baneados) do
        Say(string.format("  %s |cff999999(%d)|r", link, itemID))
    end
    Say("|cffffd100/dis clear|r empties the list.")
end

local function ClearBanned()
    local count = 0
    for _ in pairs(db.baneados) do count = count + 1 end

    if count == 0 then
        Say("the list was already empty.")
        return
    end

    db.baneados = {}
    Refresh()
    Say("list emptied: %d item(s) come back in.", count)
end

local function Unban(itemID)
    if not db.baneados[itemID] then return end
    db.baneados[itemID] = nil
    Refresh()
end

-- ------------------------------------------------------ ventana de opciones
-- Marcos y texturas a pelo. Una plantilla de Blizzard que no exista tumba
-- el addon entero al cargar, asi que mejor no depender de ninguna.

local ROW_HEIGHT, MAX_ROWS = 20, 5
local listOffset = 0

local function MakeCheck(parent, labelKey, getter, setter, tooltip)
    local check = CreateFrame("Button", nil, parent)
    check:SetSize(18, 18)

    local mark = check:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mark:SetPoint("CENTER", 0, 0)

    local label = check:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", check, "RIGHT", 6, 0)
    label:SetText(L[labelKey])
    label:SetTextColor(unpack(S.colors.text))

    check:SetScript("OnClick", function()
        setter(not getter())
        Refresh()
        RefreshOptions()
    end)
    -- antes de S.Check, que engancha su brillo detras
    if tooltip then
        check:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            tooltip(GameTooltip)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    S.Check(check)

    check.Update = function()
        mark:SetText(getter() and S.TICK or "")
    end
    return check
end

local function MakeButton(parent, width, labelKey, onClick)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 22)

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetText(L[labelKey])

    label:SetTextColor(unpack(S.colors.text))
    btn:SetScript("OnClick", onClick)
    return S.Button(btn)
end

local function GamepadTooltip(tooltip)
    tooltip:AddLine(L["Gamepad mode (macro)"])
    tooltip:AddLine(string.format(
        L["Keeps the macro \"%s\" aimed at the next item, with the button shown or hidden."], MACRO_NAME),
        1, 1, 1, true)
    tooltip:AddLine(L["Put it on an action bar or bind it to a gamepad button."], 1, 1, 1, true)
    tooltip:AddLine(L["\"Create macro\" makes it and puts it on your cursor."], 1, 1, 1, true)
    tooltip:AddLine(L["The addon rewrites it whenever your bags change."], 0.6, 0.6, 0.6, true)
end

local function SalvagerTooltip(tooltip)
    tooltip:AddLine(SalvagerName())
    tooltip:AddLine(L["Shows what items give, and are worth, when disenchanted near one. Only greens change."], 1, 1, 1, true)
    tooltip:AddLine(L["It is an estimate: the game does not say how much it adds."], 0.6, 0.6, 0.6, true)
end

-- en color si cuenta, gris si no
local function UpdateSalvager()
    if not salvagerButton then return end
    salvagerButton.icon:SetDesaturated(not db.salvager)
    salvagerButton.icon:SetAlpha(db.salvager and 1 or 0.5)
end

local function SetSalvager(on)
    db.salvager = on
    UpdateSalvager()
    RefreshOptions()
end

local function BuildOptions()
    options = CreateFrame("Frame", "DisenchantForeverOpciones", UIParent)
    options:SetSize(330, 482)
    options:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    options:SetFrameStrata("DIALOG")
    options:SetClampedToScreen(true)
    options:SetMovable(true)
    options:EnableMouse(true)
    options:RegisterForDrag("LeftButton")
    options:SetScript("OnDragStart", options.StartMoving)
    options:SetScript("OnDragStop", options.StopMovingOrSizing)

    S.Window(options, "Disenchant Forever", -36)

    local close = MakeButton(options, 22, "x", function() options:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)

    -- casillas
    -- lo elegido, no lo que se ve: en combate puede ir por detras
    local showCheck = MakeCheck(options, "Show the button", WantShown, SetShownByChoice)
    showCheck:SetPoint("TOPLEFT", 16, -44)

    local gamepadCheck = MakeCheck(options, "Gamepad mode (macro)",
        function() return db.mando end, SetGamepad, GamepadTooltip)
    gamepadCheck:SetPoint("TOPLEFT", 16, -70)

    -- solo sirve con el modo mando: sin el, apagado
    local macroButton = MakeButton(options, 110, "Create macro", MakeMacro)
    macroButton:SetPoint("TOPRIGHT", -16, -68)
    macroButton.SetActive = function(self, on)
        self:SetEnabled(on)
        self:SetAlpha(on and 1 or 0.35)
    end

    local lockCheck = MakeCheck(options, "Lock in place",
        function() return db.locked end,
        function(value) db.locked = value end)
    lockCheck:SetPoint("TOPLEFT", 16, -96)

    local blueCheck = MakeCheck(options, "Include blue items",
        function() return db.raros end,
        function(value) db.raros = value end)
    blueCheck:SetPoint("TOPLEFT", 16, -126)

    local epicCheck = MakeCheck(options, "Include epics (careful)",
        function() return db.epicos end,
        function(value) db.epicos = value end)
    epicCheck:SetPoint("TOPLEFT", 16, -152)

    local materialsCheck = MakeCheck(options, "Show disenchanting materials",
        function() return db.materiales end,
        function(value) db.materiales = value end)
    materialsCheck:SetPoint("TOPLEFT", 16, -182)

    local salvagerCheck = MakeCheck(options, "Count the Arcane Salvager",
        function() return db.salvager end, SetSalvager, SalvagerTooltip)
    salvagerCheck:SetPoint("TOPLEFT", 16, -208)

    local resetButton = MakeButton(options, 120, "Reset position", ResetPosition)
    resetButton:SetPoint("TOPLEFT", 16, -236)

    local diagButton = MakeButton(options, 150, "Diagnosis to chat", function()
        PrintState()
    end)
    diagButton:SetPoint("TOPLEFT", 146, -236)

    -- estado
    local status = options:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 16, -268)
    status:SetTextColor(unpack(S.colors.dim))

    -- lista de vetados
    local listTitle = S.Header(options:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 16)
    listTitle:SetPoint("TOPLEFT", 16, -290)
    listTitle:SetText(L["Banned items"])

    local listEdge = options:CreateTexture(nil, "BACKGROUND")
    listEdge:SetPoint("TOPLEFT", 14, -310)
    listEdge:SetPoint("BOTTOMRIGHT", -14, 44)
    listEdge:SetColorTexture(0, 0, 0, 0)
    S.Inset(options, listEdge)

    local empty = options:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 24, -320)
    empty:SetTextColor(unpack(S.colors.dim))

    local more = options:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    more:SetPoint("BOTTOMLEFT", 24, 50)
    more:SetTextColor(unpack(S.colors.dim))

    -- rueda para recorrer la lista
    local wheel = CreateFrame("Frame", nil, options)
    wheel:SetPoint("TOPLEFT", listEdge, "TOPLEFT")
    wheel:SetPoint("BOTTOMRIGHT", listEdge, "BOTTOMRIGHT")
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel", function(_, delta)
        listOffset = listOffset - delta
        RefreshOptions()
    end)

    -- flechas para subir y bajar la lista
    local function Arrow(down)
        local btn = CreateFrame("Button", nil, options)
        btn:SetSize(18, 18)
        btn:SetFrameLevel(wheel:GetFrameLevel() + 2)
        local arrow = btn:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\AddOns\\DisenchantForever\\Media\\arrow.tga")
        arrow:SetPoint("TOPLEFT", 2, -2)
        arrow:SetPoint("BOTTOMRIGHT", -2, 2)
        arrow:SetVertexColor(unpack(S.colors.gold))
        if down then arrow:SetTexCoord(0, 1, 1, 0) end
        btn:SetScript("OnClick", function()
            listOffset = listOffset + (down and 1 or -1)
            RefreshOptions()
        end)
        S.Corner(btn)
        btn.SetActive = function(self, on)
            self:SetEnabled(on)
            self:SetAlpha(on and 1 or 0.35)
        end
        return btn
    end
    options.up = Arrow(false)
    options.up:SetPoint("TOPRIGHT", listEdge, "TOPRIGHT", -4, -4)
    options.down = Arrow(true)
    options.down:SetPoint("BOTTOMRIGHT", listEdge, "BOTTOMRIGHT", -4, 4)

    -- filas reutilizadas
    options.rows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Frame", nil, options)
        row:SetSize(268, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 22, -316 - (i - 1) * ROW_HEIGHT)

        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.text:SetPoint("LEFT", 0, 0)
        row.text:SetWidth(240)
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)

        row.remove = MakeButton(row, 18, "x", nil)
        row.remove:SetPoint("RIGHT", 0, 0)
        row.remove:SetHeight(16)

        row:Hide()
        options.rows[i] = row
    end

    local clearButton = MakeButton(options, 120, "Clear all", function()
        ClearBanned()
    end)
    clearButton:SetPoint("BOTTOMLEFT", 16, 14)

    local shareButton = MakeButton(options, 160, "Share my counts", ShowExport)
    shareButton:SetPoint("BOTTOMRIGHT", -16, 14)
    shareButton:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Share my counts"])
        GameTooltip:AddLine(L["Shows what the addon has counted and the link to send it in. Nothing is sent on its own."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    shareButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
    options.share = shareButton

    options.checks = { showCheck, gamepadCheck, lockCheck, blueCheck, epicCheck, materialsCheck, salvagerCheck }
    options.macro = macroButton
    options.status = status
    options.empty = empty
    options.more = more
    options:Hide()
end

function RefreshOptions()
    if not options or not options:IsShown() then return end

    for _, check in ipairs(options.checks) do
        check.Update()
    end
    options.macro:SetActive(db.mando)

    local _, total = FindNext()
    options.status:SetText(string.format(L["%d candidates in your bags"], total))

    -- ordenado, si no la lista baila
    local banned = {}
    for itemID, link in pairs(db.baneados) do
        banned[#banned + 1] = { id = itemID, link = link }
    end
    table.sort(banned, function(a, b) return a.id < b.id end)

    local maxOffset = math.max(0, #banned - MAX_ROWS)
    listOffset = math.min(math.max(listOffset, 0), maxOffset)

    for i, row in ipairs(options.rows) do
        local entry = banned[i + listOffset]
        if entry then
            row.text:SetText(entry.link)
            row.remove:SetScript("OnClick", function()
                Unban(entry.id)
                RefreshOptions()
            end)
            row:Show()
        else
            row:Hide()
        end
    end

    options.empty:SetText(#banned == 0 and L["Nothing banned yet."] or "")
    local below = #banned - MAX_ROWS - listOffset
    options.up:SetActive(listOffset > 0)
    options.down:SetActive(below > 0)
    options.more:SetText(below > 0
        and string.format(L["and %d more"], below) or "")
end

local function ToggleOptions()
    if not options then return end
    if options:IsShown() then
        options:Hide()
    else
        options:Show()
        RefreshOptions()
    end
end

local function Build()
    button = CreateFrame("Button", "DisenchantForeverBoton", UIParent, "SecureActionButtonTemplate")
    button:SetSize(44, 44)
    button:SetAttribute("type", "macro")
    -- solo el izquierdo: con Any, el derecho desencantaba al ir a mover.
    -- Las dos direcciones si hacen falta o este cliente no responde.
    button:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    button:SetClampedToScreen(true)
    button:SetMovable(true)

    -- con el derecho: el izquierdo es para desencantar
    button:RegisterForDrag("RightButton")
    button:SetScript("OnDragStart", function(self)
        -- en combate el juego no deja mover un boton seguro
        if db.locked or InCombat() then return end
        self.moving = true
        self:StartMoving()
    end)
    button:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = nil
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    end)

    icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    countText = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    countText:SetPoint("BOTTOMRIGHT", -2, 2)

    nameText = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameText:SetPoint("TOP", button, "BOTTOM", 0, -4)
    nameText:SetWidth(180)
    nameText:SetWordWrap(false)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Disenchant Forever")
        if current then
            GameTooltip:AddLine(current)
            if db.materiales then SafeDisenchantLines(GameTooltip, current, currentBound) end
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine(L["Left click: disenchant the item shown."], 1, 1, 1)
        GameTooltip:AddLine(L["Right click and drag: move the button."], 1, 1, 1)
        GameTooltip:AddLine(L["The red X bans the item and moves to the next one."], 1, 1, 1)
        GameTooltip:AddLine(L["/dis options opens the options window."], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    S.IconFrame(button)

    -- boton normal, no seguro, para que el clic no se mezcle
    banButton = CreateFrame("Button", nil, button)
    banButton:SetSize(16, 16)
    banButton:SetPoint("TOPRIGHT", button, "TOPRIGHT", 6, 6)
    banButton:SetFrameLevel(button:GetFrameLevel() + 2)

    local banMark = banButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    banMark:SetPoint("CENTER", 0, 0)
    banMark:SetText("|cffff5555X|r")

    banButton:SetScript("OnClick", BanCurrent)
    banButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Ban this item"])
        GameTooltip:AddLine(L["It will not come up again, nor any others like it."], 1, 1, 1)
        GameTooltip:AddLine(L["Remembered between sessions."], 1, 1, 1)
        GameTooltip:AddLine(L["/dis list to see them, /dis clear to empty."], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    banButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    S.Corner(banButton)

    -- engranaje, arriba a la izquierda; abajo se pisaba con el nombre
    optionsButton = CreateFrame("Button", nil, button)
    optionsButton:SetSize(18, 18)
    optionsButton:SetPoint("TOPLEFT", button, "TOPLEFT", -6, 6)
    optionsButton:SetFrameLevel(button:GetFrameLevel() + 2)

    -- si la textura faltara queda el cuadro, que se sigue pulsando
    local gear = optionsButton:CreateTexture(nil, "ARTWORK")
    gear:SetPoint("TOPLEFT", 2, -2)
    gear:SetPoint("BOTTOMRIGHT", -2, 2)
    gear:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetVertexColor(1, 0.85, 0.4)

    optionsButton:SetScript("OnClick", function() ToggleOptions() end)
    optionsButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Options"])
        GameTooltip:Show()
    end)
    optionsButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    S.Corner(optionsButton)

    -- abajo a la izquierda, sin bajar tanto que pise el nombre
    salvagerButton = CreateFrame("Button", nil, button)
    salvagerButton:SetSize(18, 18)
    salvagerButton:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", -6, -2)
    salvagerButton:SetFrameLevel(button:GetFrameLevel() + 2)

    salvagerButton.icon = salvagerButton:CreateTexture(nil, "ARTWORK")
    salvagerButton.icon:SetPoint("TOPLEFT", 1, -1)
    salvagerButton.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    salvagerButton.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    salvagerButton.icon:SetTexture(SALVAGER_ICON)

    local function ShowSalvagerTooltip(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        SalvagerTooltip(GameTooltip)
        GameTooltip:AddLine(L[db.salvager and "On. Click to turn it off." or "Off. Click to turn it on."], 1, 0.82, 0)
        GameTooltip:Show()
    end
    salvagerButton:SetScript("OnClick", function(self)
        SetSalvager(not db.salvager)
        ShowSalvagerTooltip(self)
    end)
    salvagerButton:SetScript("OnEnter", ShowSalvagerTooltip)
    salvagerButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    S.Corner(salvagerButton)
    button.salvager = salvagerButton
    UpdateSalvager()
end

-- --------------------------------------------------------------- comandos

function PrintState()
    local yes, no = L["yes"], L["no"]
    local noLoud = "|cffff5555" .. L["no"] .. "|r"

    Say("status:")
    Say("  spell: %s", spellName or ("|cffff5555" .. L["not found"] .. "|r"))
    local target, total = FindNext()
    Say("  candidates in bags: %d", total)
    Say("  next: %s", target and target.link or L["none"])
    Say("  blues: %s | epics: %s", db.raros and yes or no, db.epicos and yes or no)
    Say("  functions: bags=%s item=%s",
        (NumSlots and ContainerInfo) and yes or noLoud,
        (GetInfoInstant or GetInfo) and yes or noLoud)
    Say("  materials in tooltips: %s | salvager: %s | auction prices: %s",
        db.materiales and yes or no, db.salvager and yes or no, AuctionAPI() and "Auctionator" or L["none"])
    if tooltipError then
        Say("  |cffff5555last tooltip error:|r %s", tostring(tooltipError))
    end
    if recorder then
        local all, near = Learn.Count()
        Say("  learned from %d disenchants (%d near a salvager) | left out: %d%s", all, near, recorder.dropped,
            recorder.why and (" (last: " .. recorder.why .. ")") or "")
    else
        Say("  not learning: restart the game")
    end
    if recordError then
        Say("  |cffff5555last recording error:|r %s", tostring(recordError))
    end

    -- lo util cuando el clic no hace nada
    if not button then
        Say("  |cffff5555the button does not exist|r")
        return
    end

    local macro = button:GetAttribute("macrotext")
    if macro and macro ~= "" then
        Say("  button order:")
        for line in string.gmatch(macro, "[^\n]+") do
            Say("    |cffffd100" .. line .. "|r")
        end
    else
        Say("  button order: |cffff5555empty|r")
    end

    Say("  visibility: %s | knows Disenchant: %s",
        db.hidden == nil and "auto" or (db.hidden and "hidden by choice" or "shown by choice"),
        KnowsDisenchant() and yes or no)
    local index = MacroIndex()
    Say("  gamepad mode: %s | macro \"%s\": %s%s", db.mando and yes or no, MACRO_NAME,
        index > 0 and ("#" .. index) or L["none"], macroPending and " (pending)" or "")
    if index > 0 then
        local _, _, body = GetMacroInfo(index)
        for line in string.gmatch(body or "", "[^\n]+") do
            Say("    |cffffd100" .. line .. "|r")
        end
    end
    Say("  type=%s shown=%s enabled=%s",
        tostring(button:GetAttribute("type")),
        button:IsShown() and yes or no,
        (button.IsEnabled and button:IsEnabled()) and yes or no)
    Say("  strata=%s level=%s",
        tostring(button:GetFrameStrata()), tostring(button:GetFrameLevel()))
end

local function HandleSlash(msg)
    local cmd = strlower(strtrim(msg or ""))

    -- ordenes solo en ingles; se traduce la explicacion, no la palabra
    if cmd == "" then
        -- sobre lo elegido, no sobre lo que se ve: en combate puede ir por detras
        local show = not WantShown()
        if SetShownByChoice(show) then
            Say(show and "button shown." or "button hidden. |cffffd100/dis|r brings it back.")
        end
        RefreshOptions()

    elseif cmd == "options" or cmd == "config" then
        ToggleOptions()

    elseif cmd == "status" then
        PrintState()

    elseif cmd == "ban" then
        BanCurrent()

    elseif cmd == "list" then
        ListBanned()

    -- ojo: reset es para la posicion
    elseif cmd == "clear" then
        ClearBanned()

    elseif cmd == "lock" then
        db.locked = not db.locked
        Say(db.locked and "button locked." or "button loose: move it with the right button.")

    elseif cmd == "reset" then
        ResetPosition()
        Say("button put back.")

    elseif cmd == "blues" then
        db.raros = not db.raros
        Refresh()
        Say(db.raros and "blues are in." or "blues are out.")

    elseif cmd == "epics" then
        db.epicos = not db.epicos
        Refresh()
        Say(db.epicos and "|cffff5555epics are in. Careful.|r" or "epics are out.")

    elseif cmd == "tooltip" then
        db.materiales = not db.materiales
        RefreshOptions()
        Say(db.materiales and "materials in tooltips: on." or "materials in tooltips: off.")

    elseif cmd == "salvager" then
        SetSalvager(not db.salvager)
        Say(db.salvager and "Arcane Salvager: on." or "Arcane Salvager: off.")

    elseif cmd == "export" then
        ShowExport()

    elseif cmd == "forget" or cmd == "forget yes" then
        Forget(cmd == "forget yes")

    elseif cmd == "gamepad" then
        SetGamepad(not db.mando)

    elseif cmd == "macro" then
        MakeMacro()

    else
        Say("commands:")
        Say("  |cffffd100/dis options|r - open the options window")
        Say("  |cffffd100/dis|r - show or hide the button")
        Say("  |cffffd100/dis ban|r - ban the item shown (same as the red X)")
        Say("  |cffffd100/dis list|r - see the banned items")
        Say("  |cffffd100/dis clear|r - empty the banned list")
        Say("  |cffffd100/dis blues|r / |cffffd100epics|r - which qualities count")
        Say("  |cffffd100/dis tooltip|r - show or hide the disenchanting materials")
        Say("  |cffffd100/dis salvager|r - count the Arcane Salvager in materials and values")
        Say("  |cffffd100/dis lock|r / |cffffd100reset|r - fix and reposition the button")
        Say("  |cffffd100/dis gamepad|r - gamepad mode: a macro that follows the next item")
        Say("  |cffffd100/dis macro|r - make that macro and put it on your cursor")
        Say("  |cffffd100/dis export|r - copy what the addon has learned")
        Say("  |cffffd100/dis forget|r - delete what the addon has learned")
        Say("  |cffffd100/dis status|r - diagnosis")
    end
end

-- ---------------------------------------------------------------- arranque

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("BAG_UPDATE_DELAYED")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:RegisterEvent("SPELLS_CHANGED")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name == "Blizzard_MacroUI" then HookMacroFrame() end
        if name ~= ADDON then return end
        DisenchantForeverDB = DisenchantForeverDB or {}
        db = DisenchantForeverDB
        for key, value in pairs(DEFAULTS) do
            if db[key] == nil then db[key] = value end
        end
        -- aparte, que una tabla en DEFAULTS se compartiria por referencia
        db.baneados = db.baneados or {}

    elseif event == "PLAYER_LOGIN" then
        spellName = SpellName(DISENCHANT_SPELL)
        StartRecorder()
        Build()
        BuildOptions()
        ApplyPosition()
        ApplyVisibility()
        Refresh()
        HookTooltips()
        HookMacroFrame()      -- por si otro addon ya cargo la ventana de macros

        -- con margen: nada mas entrar puede que el libro de hechizos aun no este
        if C_Timer and C_Timer.After then C_Timer.After(5, NoticeHidden) else NoticeHidden() end

        -- que los nombres traducidos de los materiales esten listos al pasar el raton
        if C_Item and C_Item.RequestLoadItemDataByID then
            for itemID in pairs(M.names) do C_Item.RequestLoadItemDataByID(itemID) end
            C_Item.RequestLoadItemDataByID(SALVAGER_ITEM)
        end

        SLASH_DISENCHANTFOREVER1 = "/dis"
        SLASH_DISENCHANTFOREVER2 = "/disenchant"
        SLASH_DISENCHANTFOREVER3 = "/di"
        SlashCmdList.DISENCHANTFOREVER = HandleSlash

        if not spellName then
            Say("|cffff5555I cannot find the Disenchant spell|r. Type |cffffd100/dis status|r and send me what it says.")
        end

    elseif event == "BAG_UPDATE_DELAYED" then
        if db then Refresh() end

    elseif event == "PLAYER_REGEN_ENABLED" then
        -- al salir de combate, lo que quedo pendiente
        if not db or not button then return end
        if positionPending then ApplyPosition() end
        ApplyVisibility()
        if pending or macroPending then Refresh() end

    elseif event == "SPELLS_CHANGED" then
        -- aprender u olvidar Encantamiento, si el jugador no eligio
        if db and button and db.hidden == nil then ApplyVisibility() end
    end
end)
