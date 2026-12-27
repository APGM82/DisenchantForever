-- Prueba fuera del juego de cuando se ve el boton: carga el addon con una API de WoW
-- simulada y repite /reload conservando DisenchantForeverDB, con y sin Encantamiento,
-- en combate y fuera. Como el juego, bloquea en combate lo que no se puede hacer con
-- un boton seguro (mostrar, ocultar, mover, cambiar atributos).
-- Uso: lua5.1 herramientas/prueba_boton.lua [carpeta del addon]

local here = arg[0]:match("^(.*)/") or "."
local dir = arg[1] or (here .. "/../DisenchantForever")

local GREEN = "|cff1eff00|Hitem:2042::::::::22:::::::|h[Staff]|h|r"
local SECRET = {}

local state, frames, timers, printed, blocked
local bagScans = 0
local macros, cursor = {}, nil    -- las macros del juego: sobreviven a /reload y son de la cuenta
local macroEdits = 0

-- ------------------------------------------------------------------ marcos

local Frame = {}
Frame.__index = function(_, key)
    local method = rawget(Frame, key)
    if method then return method end
    -- metodos que no importan aqui: no hacen nada. Los campos (en minuscula)
    -- quedan en nil, como en el juego.
    if type(key) == "string" and key:match("^%u") then return function() end end
end

local function NewFrame(name, template)
    local f = setmetatable({ shown = true, scripts = {}, attrs = {}, points = {}, strings = {}, lines = {},
        protected = template ~= nil and template:find("Secure") ~= nil }, Frame)
    if name then _G[name] = f end
    return f
end

local function Blocked(f, what)
    if f.protected and state.combat then
        blocked[#blocked + 1] = what
        return true
    end
end

function Frame:Show() if not Blocked(self, "Show") then self.shown = true end end
function Frame:Hide() if not Blocked(self, "Hide") then self.shown = false end end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:SetScript(event, fn) self.scripts[event] = fn end
function Frame:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = old and function(...) old(...); fn(...) end or fn
end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:SetAttribute(k, v) if not Blocked(self, "SetAttribute") then self.attrs[k] = v end end
function Frame:GetAttribute(k) return self.attrs[k] end
function Frame:ClearAllPoints() if not Blocked(self, "ClearAllPoints") then self.points = {} end end
function Frame:SetPoint(...) if not Blocked(self, "SetPoint") then self.points[#self.points + 1] = { ... } end end
function Frame:GetPoint() local p = self.points[1]; if p then return unpack(p) end end
function Frame:StartMoving() if not Blocked(self, "StartMoving") then self.dragging = true end end
function Frame:StopMovingOrSizing() if not Blocked(self, "StopMovingOrSizing") then self.dragging = nil end end
function Frame:GetFrameLevel() return 1 end
function Frame:GetFrameStrata() return "MEDIUM" end
function Frame:GetWidth() return 100 end
function Frame:GetHeight() return 20 end
function Frame:GetStringWidth() return 50 end
function Frame:IsEnabled() return true end
function Frame:CreateTexture() return NewFrame() end
function Frame:CreateFontString()
    local fs = NewFrame()
    self.strings[#self.strings + 1] = fs
    return fs
end
function Frame:SetText(text) self.text = text end
function Frame:GetText() return self.text end
function Frame:SetOwner(owner) self.owner = owner; self.lines, self.right = {}, {} end
function Frame:IsOwned(owner) return self.owner == owner end
function Frame:AddLine(text) self.lines[#self.lines + 1] = text end
function Frame:AddDoubleLine(text, right)
    self.lines[#self.lines + 1] = text
    self.right[text] = right
end
function Frame:SetDesaturated(on) self.gray = on end

-- ------------------------------------------------------------- API del juego

local function Setup(opts)
    state = { combat = false, knows = opts.knows ~= false }
    frames, timers, printed, blocked = {}, {}, {}, {}
    DisenchantForeverBoton, DisenchantForeverOpciones = nil, nil

    GetLocale = function() return opts.locale or "enUS" end
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
    UIParent = NewFrame()
    GameTooltip, ItemRefTooltip = NewFrame(), NewFrame()
    GameTooltip.shown = false
    ITEM_SOULBOUND, ITEM_BIND_ON_PICKUP = "Soulbound", "Binds when picked up"
    CreateFrame = function(_, name, _, template)
        local f = NewFrame(name, template)
        frames[#frames + 1] = f
        return f
    end
    CreateColor = function() return {} end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    C_Spell = { GetSpellInfo = function() return { name = "Disenchant" } end }
    C_Container = {
        GetContainerNumSlots = function(bag)
            bagScans = bagScans + 1
            return bag == 0 and 1 or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            if bag == 0 and slot == 1 and not state.bagEmpty then
                return { hyperlink = opts.item or GREEN, quality = 2, iconFileID = 123, isBound = opts.bound }
            end
        end,
    }
    C_Item = {
        -- la efigie de cera y el lino son materiales (7); el resto, armadura (4)
        GetItemInfoInstant = function(link)
            local itemID = tonumber(tostring(link):match("item:(%d+)"))
            return itemID, nil, nil, nil, nil, (itemID == 247883 or itemID == 2589) and 7 or 4
        end,
        RequestLoadItemDataByID = function() end,
        -- opts.info: { calidad, nivel, precio de tienda, clase }
        GetItemInfo = function()
            local i = opts.info
            if i then return "x", nil, i[1], i[2], nil, nil, nil, nil, nil, nil, i[3], i[4] end
        end,
        GetItemNameByID = function(id) return id == 279985 and opts.salvagerName or nil end,
    }
    Auctionator = opts.prices and { API = { v1 = {
        GetAuctionPriceByItemID = function(_, id) return opts.prices[id] end,
        GetAuctionPriceByItemLink = function() return opts.prices.item end,
    } } } or nil
    InCombatLockdown = function() return state.combat end
    C_SpellBook, IsSpellKnown = nil, nil
    issecretvalue = function(v) return v == SECRET end

    if opts.noApi then
        IsPlayerSpell, GetProfessions, GetProfessionInfo = nil, nil, nil
    else
        IsPlayerSpell = function(id)
            if opts.secret then return SECRET end
            return id == 13262 and state.knows
        end
        -- sin profesiones, GetProfessions no devuelve nada
        GetProfessions = function() return opts.profIndex end
        GetProfessionInfo = function() return "Profesion", 1, 1, 300, 0, 0, opts.profSkill end
        if opts.noProfessions then GetProfessions, GetProfessionInfo = nil, nil end
    end

    -- en este cliente los limites estan en Constants, no sueltos
    MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS = nil, nil
    Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    MacroFrame = nil      -- la ventana de macros se carga al abrirla
    GetNumMacros = function() return opts.general or #macros, opts.own or 0 end
    GetMacroIndexByName = function(name)
        for i, m in ipairs(macros) do if m.name == name then return i end end
        return 0
    end
    GetMacroInfo = function(index)
        local m = macros[index]
        if m then return m.name, m.icon, m.body end
    end
    CreateMacro = function(name, icon, body, perCharacter)
        if state.combat then error("blocked in combat") end
        macros[#macros + 1] = { name = name, icon = icon, body = body, perCharacter = perCharacter }
        return #macros
    end
    -- nombre o icono en nil: se quedan como estan
    EditMacro = function(index, name, icon, body)
        if state.combat then error("blocked in combat") end
        local m = macros[index]
        m.name, m.icon, m.body = name or m.name, icon or m.icon, body or m.body
        macroEdits = macroEdits + 1
        return index
    end
    PickupMacro = function(index) cursor = index end

    GetTime = function() return state.time or 0 end
    GetBuildInfo = function() return "1.60.1", "71542" end
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return state.buff and id == 1283701 and {} or nil end }
    GetNumLootItems = function() return state.loot and #state.loot or 0 end
    GetLootSlotLink = function(slot) return "|Hitem:" .. state.loot[slot][1] .. "::|h[x]|h" end
    GetLootSlotInfo = function(slot) return 1, "x", state.loot[slot][2] end

    SlashCmdList = {}
    strlower = string.lower
    strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
end

-- los archivos en el orden del .toc
local FILES = {}
for line in io.lines(dir .. "/DisenchantForever.toc") do
    local file = line:match("^([%w_]+%.lua)%s*$")
    if file then FILES[#FILES + 1] = file end
end

local function Login(saved, opts)
    opts = opts or {}
    Setup(opts)
    DisenchantForeverDB = saved
    local ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile(dir .. "/" .. file))("DisenchantForever", ns)
    end
    local loader = frames[#frames]
    local function Fire(event, ...)
        for _, f in ipairs(frames) do
            if f.scripts.OnEvent and (f == loader or event:find("^UNIT_SPELL") or event:find("^LOOT")
                or event == "BAG_UPDATE_DELAYED") then f.scripts.OnEvent(f, event, ...) end
        end
    end
    Fire("ADDON_LOADED", "DisenchantForever")
    Fire("SPELLS_CHANGED")      -- antes de PLAYER_LOGIN: el boton aun no existe
    Fire("PLAYER_LOGIN")
    Fire("SPELLS_CHANGED")
    for _, fn in ipairs(timers) do fn() end
    timers = {}
    return {
        ns = ns,
        button = DisenchantForeverBoton,
        options = DisenchantForeverOpciones,
        Fire = Fire,
        Slash = function(msg) SlashCmdList.DISENCHANTFOREVER(msg) end,
    }
end

-- lo que el juego guarda al salir y vuelve a leer al entrar
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = Copy(v) end
    return out
end
local function Saved() return Copy(DisenchantForeverDB) end

-- ------------------------------------------------------------ comprobaciones

local failures = 0
local function expect(what, got, want)
    if got ~= want then
        failures = failures + 1
        print(("FALLO %s: se esperaba [%s] y salio [%s]"):format(what, tostring(want), tostring(got)))
    else
        print("ok  " .. what .. " -> " .. tostring(got))
    end
end

local function Count(text)
    local n = 0
    for _, m in ipairs(printed) do
        if m:find(text, 1, true) then n = n + 1 end
    end
    return n
end
local function Said(text) return Count(text) > 0 end

local function ShowCheck(ui) return ui.options.checks[1] end
local function Mark(ui) return ShowCheck(ui).strings[1].text end
local function Click(ui) local check = ShowCheck(ui); check.scripts.OnClick(check) end
local function Ticked(ui) return Mark(ui) == ui.ns.style.TICK end

local function GamepadCheck(ui) return ui.options.checks[2] end
local function ClickGamepad(ui) local check = GamepadCheck(ui); check.scripts.OnClick(check) end
local function GamepadTicked(ui) return GamepadCheck(ui).strings[1].text == ui.ns.style.TICK end
local function Order(ui) return ui.button:GetAttribute("macrotext") or "" end

local MACRO = "/cast Disenchant\n/use 0 1"

print("-- encantador sin eleccion guardada")
local ui = Login(nil, { knows = true })
expect("se ve", ui.button:IsShown(), true)
expect("sin eleccion guardada", DisenchantForeverDB.hidden, nil)
expect("apunta al objeto", ui.button:GetAttribute("macrotext"), MACRO)
expect("sin aviso", Said("does not know"), false)

print("-- el fallo del comentario: ocultar, /reload y sigue oculto")
ui.Slash("")
expect("/dis lo oculta", ui.button:IsShown(), false)
expect("se guarda", DisenchantForeverDB.hidden, true)
expect("mensaje", Said("button hidden"), true)
ui = Login(Saved(), { knows = true })
expect("oculto tras /reload", ui.button:IsShown(), false)
ui.Slash("options")
expect("casilla sin marcar", Ticked(ui), false)
Click(ui)
expect("la casilla lo muestra", ui.button:IsShown(), true)
expect("se guarda visible", DisenchantForeverDB.hidden, false)
expect("casilla marcada", Ticked(ui), true)
expect("apunta al mostrarse", ui.button:GetAttribute("macrotext"), MACRO)
Click(ui)
expect("la casilla lo oculta", ui.button:IsShown(), false)
ui = Login(Saved(), { knows = true })
expect("oculto por la casilla tras /reload", ui.button:IsShown(), false)
expect("nada bloqueado", #blocked, 0)

print("-- personaje sin Encantamiento")
ui = Login(nil, { knows = false })
expect("oculto por defecto", ui.button:IsShown(), false)
expect("lo avisa una vez", Count("does not know"), 1)
local scans = bagScans
ui.Fire("BAG_UPDATE_DELAYED")
expect("oculto no recorre las bolsas", bagScans, scans)
ui = Login(Saved(), { knows = false })
expect("el aviso no se repite", Count("does not know"), 0)
ui.Slash("options")
expect("casilla sin marcar", Ticked(ui), false)
ui.Slash("")
expect("/dis lo muestra", ui.button:IsShown(), true)
expect("y apunta", ui.button:GetAttribute("macrotext"), MACRO)
expect("casilla al dia", Ticked(ui), true)
ui = Login(Saved(), { knows = false })
expect("mostrado a mano sigue tras /reload", ui.button:IsShown(), true)

print("-- aprende u olvida Encantamiento con la partida abierta")
ui = Login(nil, { knows = false })
state.knows = true
ui.Fire("SPELLS_CHANGED")
expect("al aprenderlo aparece", ui.button:IsShown(), true)
state.knows = false
ui.Fire("SPELLS_CHANGED")
expect("al olvidarlo se va", ui.button:IsShown(), false)
ui = Login({ hidden = true }, { knows = false })
state.knows = true
ui.Fire("SPELLS_CHANGED")
expect("si lo oculto a mano, sigue oculto", ui.button:IsShown(), false)

print("-- lo guardado con el parche del comentario")
ui = Login({ hidden = true }, { knows = true })
expect("hidden = true", ui.button:IsShown(), false)
ui = Login({ hidden = false }, { knows = false })
expect("hidden = false", ui.button:IsShown(), true)
expect("sin aviso si eligio", Said("does not know"), false)

print("-- lo guardado por la 1.43 en un encantador")
ui = Login({ raros = true, epicos = false, materiales = true, locked = false, point = "BOTTOM",
    relPoint = "BOTTOM", x = 656.6, y = 244.6, baneados = { [4566] = "x" } }, { knows = true })
expect("se ve", ui.button:IsShown(), true)
expect("conserva la posicion", (ui.button:GetPoint()), "BOTTOM")
expect("conserva los vetados", DisenchantForeverDB.baneados[4566], "x")

print("-- como sabe si desencanta")
ui = Login(nil, { knows = false, profIndex = 5, profSkill = 333 })
expect("por la profesion (333)", ui.button:IsShown(), true)
ui = Login(nil, { knows = false, profIndex = 5, profSkill = 186 })
expect("otra profesion no cuenta", ui.button:IsShown(), false)
ui = Login(nil, { noApi = true })
expect("sin ninguna API se muestra", ui.button:IsShown(), true)
expect("y sin aviso", Said("does not know"), false)
ui = Login(nil, { secret = true, profIndex = 5, profSkill = 333 })
expect("hechizo secreto y Encantamiento: se ve", ui.button:IsShown(), true)
ui = Login(nil, { secret = true })
expect("hechizo secreto y sin profesiones: oculto", ui.button:IsShown(), false)
ui = Login(nil, { secret = true, noProfessions = true })
expect("hechizo secreto y nada mas: se ve", ui.button:IsShown(), true)

print("-- combate")
ui = Login(nil, { knows = true })
ui.Slash("options")
state.combat = true
ui.Slash("")
expect("nada bloqueado", #blocked, 0)
expect("sigue visible en combate", ui.button:IsShown(), true)
expect("eleccion guardada", DisenchantForeverDB.hidden, true)
expect("avisa", Said("hide when combat ends"), true)
expect("no dice que ya esta oculto", Said("button hidden"), false)
expect("la casilla ya muestra lo elegido", Ticked(ui), false)
state.combat = false
ui.Fire("PLAYER_REGEN_ENABLED")
expect("al salir se oculta", ui.button:IsShown(), false)

state.combat = true
Click(ui)
expect("casilla en combate: avisa", Said("show when combat ends"), true)
Click(ui)
Click(ui)
expect("nada bloqueado", #blocked, 0)
state.combat = false
ui.Fire("PLAYER_REGEN_ENABLED")
expect("tres clics en combate: visible", ui.button:IsShown(), true)
expect("y apunta", ui.button:GetAttribute("macrotext"), MACRO)

ui = Login({ point = "TOP", relPoint = "TOP", x = 1, y = 2 }, { knows = true })
state.combat = true
ui.Slash("reset")
ui.button.scripts.OnDragStart(ui.button)
ui.button.scripts.OnDragStop(ui.button)
expect("recolocar y arrastrar en combate: nada bloqueado", #blocked, 0)
expect("no se mueve en combate", (ui.button:GetPoint()), "TOP")
state.combat = false
ui.Fire("PLAYER_REGEN_ENABLED")
expect("al salir se recoloca", (ui.button:GetPoint()), "CENTER")
expect("el arrastre en combate no guardo nada", DisenchantForeverDB.point, "CENTER")
ui.button.scripts.OnDragStart(ui.button)
ui.button.scripts.OnDragStop(ui.button)
expect("fuera de combate se arrastra", #blocked, 0)

print("-- objetos con botin propio (efigie de cera)")
ui = Login(nil, { knows = true, item = "|cff1eff00|Hitem:247883::::::::22:::::::|h[Effigy]|h|r" })
expect("apunta a la efigie", ui.button:GetAttribute("macrotext"), MACRO)
ui = Login(nil, { knows = true, item = "|cff1eff00|Hitem:2589::::::::22:::::::|h[Linen]|h|r" })
expect("otro material verde no", ui.button:GetAttribute("macrotext"), "")
expect("nada bloqueado", #blocked, 0)

print("-- sin modo mando, oculto no guarda la orden vieja")
ui = Login(nil, { knows = true })
expect("apunta", Order(ui), MACRO)
expect("modo mando apagado de serie", DisenchantForeverDB.mando, false)
ui.Slash("")
expect("al ocultarlo se vacia la orden", Order(ui), "")
scans = bagScans
ui.Fire("BAG_UPDATE_DELAYED")
expect("y sigue sin recorrer las bolsas", bagScans, scans)
ui.Slash("")
expect("al mostrarlo vuelve a apuntar", Order(ui), MACRO)

local MACRO_BODY = "#showtooltip Disenchant\n" .. MACRO
local EMPTY_BODY = "#showtooltip Disenchant"
local function MacroText() return macros[1] and macros[1].body end

print("-- modo mando: la macro sigue al objeto")
macros, cursor = {}, nil
ui = Login({ hidden = true }, { knows = true })
expect("oculto y sin orden", Order(ui), "")
ui.Slash("options")
expect("casilla sin marcar", GamepadTicked(ui), false)
ClickGamepad(ui)
expect("la casilla lo activa", DisenchantForeverDB.mando, true)
expect("casilla marcada", GamepadTicked(ui), true)
expect("crea la macro", #macros, 1)
expect("nombre", macros[1] and macros[1].name, "Dis. Forever")
expect("general", macros[1] and macros[1].perCharacter, nil)
expect("apunta al objeto", MacroText(), MACRO_BODY)
expect("lo dice", Said('the macro "Dis. Forever" follows'), true)
expect("el boton oculto sigue sin orden", Order(ui), "")
expect("al cursor solo con Crear macro", cursor, nil)

print("-- la macro sigue a las bolsas")
state.bagEmpty = true
ui.Fire("BAG_UPDATE_DELAYED")
expect("sin nada: la macro no hace nada", MacroText(), EMPTY_BODY)
state.bagEmpty = false
ui.Fire("BAG_UPDATE_DELAYED")
expect("vuelve a apuntar", MacroText(), MACRO_BODY)
local edits = macroEdits
ui.Fire("BAG_UPDATE_DELAYED")
expect("sin cambios no la reescribe", macroEdits, edits)
ui.Slash("")
expect("con el boton visible, los dos apuntan", Order(ui) == MACRO and MacroText() == MACRO_BODY, true)

print("-- /reload y otros personajes")
ui = Login(Saved(), { knows = true })
expect("tras /reload sigue apuntando", MacroText(), MACRO_BODY)
ui = Login(nil, { knows = true })
expect("otro personaje sin modo mando la vacia", MacroText(), EMPTY_BODY)
expect("y no crea otra", #macros, 1)
ui = Login({ mando = true }, { knows = true })
expect("uno con modo mando la vuelve a apuntar", MacroText(), MACRO_BODY)

print("-- combate y ventana de macros")
state.combat = true
state.bagEmpty = true
ui.Fire("BAG_UPDATE_DELAYED")
expect("en combate no se toca", MacroText(), MACRO_BODY)
expect("nada bloqueado", #blocked, 0)
state.combat = false
ui.Fire("PLAYER_REGEN_ENABLED")
expect("al salir se pone al dia", MacroText(), EMPTY_BODY)
MacroFrame = NewFrame()
ui.Fire("ADDON_LOADED", "Blizzard_MacroUI")
state.bagEmpty = false
ui.Fire("BAG_UPDATE_DELAYED")
expect("con la ventana de macros abierta espera", MacroText(), EMPTY_BODY)
MacroFrame:Hide()
MacroFrame.scripts.OnHide(MacroFrame)
expect("al cerrarla se pone al dia", MacroText(), MACRO_BODY)
MacroFrame = nil

print("-- apagar y encender")
ui.Slash("gamepad")
expect("se apaga", DisenchantForeverDB.mando, false)
expect("la macro se vacia", MacroText(), EMPTY_BODY)
expect("lo dice", Said("gamepad mode off"), true)
state.combat = true
ui.Slash("gamepad")
expect("se enciende en combate: nada bloqueado", #blocked, 0)
expect("en combate espera", MacroText(), EMPTY_BODY)
state.combat = false
ui.Fire("PLAYER_REGEN_ENABLED")
expect("al salir apunta", MacroText(), MACRO_BODY)

print("-- crear la macro")
macros, cursor = {}, nil
ui = Login(nil, { knows = true })
ui.Slash("macro")
expect("sin modo mando: lo pide", Said("turn on gamepad mode first"), true)
expect("y no crea nada", #macros, 0)
ui.Slash("gamepad")
ui.Slash("options")
ui.options.macro.scripts.OnClick(ui.options.macro)
expect("no crea otra", #macros, 1)
expect("en el cursor", cursor, 1)
expect("lo dice", Said('macro "Dis. Forever" ready'), true)
macros = {}
ui.Fire("BAG_UPDATE_DELAYED")
expect("si el jugador la borra, no vuelve sola", #macros, 0)
ui.Slash("macro")
expect("Crear macro la hace otra vez", #macros, 1)
expect("y ya apunta", MacroText(), MACRO_BODY)
state.combat = true
ui.Slash("macro")
expect("en combate no", Said("cannot be made in combat"), true)
state.combat = false

macros = {}
ui = Login({ mando = true }, { knows = true, general = 120 })
ui.Slash("macro")
expect("generales llenas: del personaje", macros[1] and macros[1].perCharacter, true)
macros = {}
ui = Login({ mando = true }, { knows = true, general = 120, own = 30 })
ui.Slash("macro")
expect("todo lleno: lo dice", Said("no free macro slots"), true)
expect("y no crea nada", #macros, 0)
ui = Login({ mando = true }, { knows = true })
CreateMacro = function() error("boom") end
ui.Slash("macro")
expect("si el juego falla, lo dice", Said("did not let me make the macro"), true)

print("-- ventanita y diagnostico del modo mando")
macros = {}
ui = Login(nil, { knows = true })
ui.Slash("options")
GamepadCheck(ui).scripts.OnEnter(GamepadCheck(ui))
expect("la ventanita nombra la macro", GameTooltip.lines[2],
    'Keeps the macro "Dis. Forever" aimed at the next item, with the button shown or hidden.')
ui.Slash("status")
expect("diagnostico", Said('gamepad mode: no | macro "Dis. Forever": none'), true)
expect("nada bloqueado", #blocked, 0)

print("-- Arcane Salvager")
local function Has(text)
    for _, line in ipairs(GameTooltip.lines) do
        if tostring(line):find(text, 1, true) then return true end
    end
    return false
end
local function Hover(ui) ui.button.scripts.OnEnter(ui.button) end
-- armadura verde 28: 75% polvo 1-2, 20% esencia 1-2, 5% fragmento; todo a 100 de cobre
local PRICES = { [11083] = 100, [11082] = 100, [11084] = 100, item = 170 }
local GREEN28 = { knows = true, info = { 2, 28, 10, 4 }, prices = PRICES }
ui = Login(nil, GREEN28)
expect("apagado de serie", DisenchantForeverDB.salvager, false)
expect("icono gris", ui.button.salvager.icon.gray, true)
Hover(ui)
expect("titulo de siempre", GameTooltip.right["Disenchant"], "0g 1s 48c")
expect("cantidad de siempre", Has("75%  1-2"), true)
expect("mejor vender", Has("Better to sell at the auction house"), true)
ui.button.salvager.scripts.OnClick(ui.button.salvager)
expect("el icono lo enciende", DisenchantForeverDB.salvager, true)
expect("icono en color", ui.button.salvager.icon.gray, false)
expect("la ventanita lo dice", Has("On. Click to turn it off."), true)
Hover(ui)
expect("titulo con el salvager", GameTooltip.right["Disenchant (Arcane Salvager)"], "0g 1s 95c")
expect("cantidad con uno mas", Has("75%  1-3"), true)
expect("el fragmento igual", Has("5%  1  "), true)
expect("mejor desencantar", Has("Better to disenchant"), true)
ui = Login(Saved(), GREEN28)
expect("sigue tras /reload", DisenchantForeverDB.salvager and not ui.button.salvager.icon.gray, true)
ui.Slash("options")
local salvagerCheck = ui.options.checks[7]
expect("casilla marcada", salvagerCheck.strings[1].text, ui.ns.style.TICK)
ui.Slash("salvager")
expect("/dis salvager lo apaga", DisenchantForeverDB.salvager, false)
expect("lo dice", Said("Arcane Salvager: off."), true)
expect("casilla al dia", salvagerCheck.strings[1].text, "")
expect("icono al dia", ui.button.salvager.icon.gray, true)
state.combat = true
salvagerCheck.scripts.OnClick(salvagerCheck)
expect("casilla en combate", DisenchantForeverDB.salvager and not ui.button.salvager.icon.gray, true)
expect("nada bloqueado", #blocked, 0)
state.combat = false
ui.Slash("status")
expect("diagnostico", Said("salvager: yes"), true)
ui = Login({ salvager = true }, { knows = true, info = { 3, 28, 10, 4 }, prices = PRICES })
Hover(ui)
expect("azul: sin cambios", GameTooltip.right["Disenchant"], "0g 1s 0c")
ui = Login({ salvager = true }, { knows = true, info = { 4, 60, 10, 4 }, prices = { [20725] = 9, [14344] = 9, item = 1 } })
Hover(ui)
expect("epico 60: sin precio", GameTooltip.right["Disenchant"], "?")
expect("y sin consejo", Has("Better"), false)
ui = Login({ salvager = true }, { knows = true, info = { 2, 28, 10, 4 }, salvagerName = "Recuperador Arcano" })
Hover(ui)
expect("nombre del juego, sin Auctionator", GameTooltip.right["Disenchant (Recuperador Arcano)"], "")

print("-- la comision de la subasta")
-- Machacabatallas: 26p 95c en la tienda, 27p en la subasta
local MACE = { [10939] = 448, [10940] = 500, [10978] = 442, item = 2700 }
local function Advice(vendor, auction)
    MACE.item = auction
    Hover(Login(nil, { knows = true, info = { 2, 25, vendor, 2 }, prices = MACE }))
    for _, line in ipairs(GameTooltip.lines) do
        if tostring(line):find("^Better") then return line end
    end
end
expect("27p en la subasta son menos que 26p 95c", Advice(2695, 2700), "Better to sell to a vendor")
expect("el valor que se ve no cambia", GameTooltip.right["Disenchant"], "0g 9s 23c")
expect("29p ya compensan", Advice(2695, 2900), "Better to sell at the auction house")
expect("desencantar por poco no compensa", Advice(900, nil), "Better to sell to a vendor")
expect("con mas margen si", Advice(870, nil), "Better to disenchant")
expect("contra la subasta se comparan igual", Advice(10, 915), "Better to disenchant")
expect("y al reves", Advice(10, 930), "Better to sell at the auction house")

print("-- lo ligado no se subasta")
local function BoundAdvice(vendor, auction, bound)
    MACE.item = auction
    Hover(Login(nil, { knows = true, info = { 2, 25, vendor, 2 }, prices = MACE, bound = bound }))
    return Has("Better to sell at the auction house") and "auction"
        or Has("Better to sell to a vendor") and "vendor" or Has("Better to disenchant") and "disenchant"
end
expect("boton, sin ligar", BoundAdvice(2695, 9000, false), "auction")
expect("boton, ligado: a la tienda", BoundAdvice(2695, 9000, true), "vendor")
expect("boton, ligado: o a desencantar", BoundAdvice(10, 9000, true), "disenchant")

-- la ventanita de un objeto cualquiera, con sus lineas ya escritas por el juego
local function ItemAdvice(second)
    MACE.item = 9000
    Login(nil, { knows = true, info = { 2, 25, 2695, 2 }, prices = MACE })
    GameTooltip:SetOwner(UIParent)
    GameTooltip.GetName = function() return "GameTooltip" end
    GameTooltip.NumLines = function() return 2 end
    GameTooltip.GetItem = function() return "Mace", GREEN end
    GameTooltipTextLeft1, GameTooltipTextLeft2 = NewFrame(), NewFrame()
    GameTooltipTextLeft1:SetText("Mace")
    GameTooltipTextLeft2:SetText(second)
    GameTooltip.scripts.OnTooltipSetItem(GameTooltip)
    return Has("Better to sell at the auction house") and "auction" or Has("Better to sell to a vendor") and "vendor"
end
expect("ventanita, se liga al equiparlo", ItemAdvice("Binds when equipped"), "auction")
expect("ventanita, ligado", ItemAdvice("Soulbound"), "vendor")
expect("ventanita, se liga al recogerlo", ItemAdvice("Binds when picked up"), "vendor")
expect("ventanita, texto secreto: como antes", ItemAdvice(SECRET), "auction")

print("-- aprender de lo que se desencanta")
DisenchantForeverData = nil
local casts = 0
local function Disenchant(ui, loot)
    casts = casts + 1
    local guid = "cast" .. casts
    state.bagEmpty = false
    ui.Fire("UNIT_SPELLCAST_START", "player", guid, 13262)
    ui.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, 13262)
    state.loot = loot
    ui.Fire("LOOT_READY")
    ui.Fire("LOOT_OPENED")
    state.loot, state.bagEmpty = nil, true
    ui.Fire("BAG_UPDATE_DELAYED")
    state.bagEmpty = false
    ui.Fire("BAG_UPDATE_DELAYED")
end
local function Seen(key, what)
    local bracket = DisenchantForeverData.seen[key]
    return bracket and bracket[what]
end
ui = Login(nil, GREEN28)
ui.Slash("export")
expect("sin nada que exportar", Said("nothing learned yet."), true)
Disenchant(ui, { { 11083, 2 } })
expect("apuntado una vez", Seen("4:2:26", "11083x2"), 1)
Disenchant(ui, { { 11083, 1 }, { 11083, 1 } })
expect("repartido en dos huecos", Seen("4:2:26", "11083x2"), 2)
state.buff = true
Disenchant(ui, { { 11083, 3 } })
expect("con el buff va aparte", Seen("4:2:26+", "11083x3"), 1)
state.buff = false
Disenchant(ui, { { 11083, 1 }, { 2589, 4 } })
expect("botin con otra cosa no", ui.ns.learn.Count(), 3)
state.combat = true
Disenchant(ui, { { 11083, 1 } })
state.combat = false
expect("en combate no", ui.ns.learn.Count(), 3)
ui.Fire("UNIT_SPELLCAST_START", "player", SECRET, SECRET)
ui.Fire("UNIT_SPELLCAST_START", "player", "otro", 999)
ui.Slash("status")
expect("diagnostico", Said("learned from 3 disenchants (1 near a salvager) | left out: 2"), true)
expect("sin errores", Said("recording error"), false)
expect("nada bloqueado", #blocked, 0)
Hover(ui)
expect("con pocos no lo menciona", Has("of your own"), false)
for i = 1, 40 do Disenchant(ui, { { 11083, i % 2 + 1 } }) end
Hover(ui)
expect("con mas si", Has("Counts 42 disenchants of your own"), true)
expect("otro personaje ve lo mismo", (function() ui = Login(nil, GREEN28); Hover(ui); return Has("Counts 42") end)(), true)

ui.Slash("export")
local export = DisenchantForeverExportar
expect("exporta", export.text:match("4:2:26 [^\n]+"), "4:2:26 11083x1=20 11083x2=22")
expect("sin nombres ni objetos", export.text:find("2042") or export.text:find("Staff"), nil)

expect("con el enlace del formulario", export.link.text, "https://forms.gle/FH7qB6KA5ituWatt8")
export.link.text = "pisado"
export.link.scripts.OnTextChanged(export.link, true)
export.box.text = "pisado"
export.box.scripts.OnTextChanged(export.box, true)
expect("si se escribe encima, vuelve", export.link.text:find("^https") and export.box.text == export.text, true)
export:Hide()
ui.Slash("options")
ui.options.share.scripts.OnClick(ui.options.share)
expect("el boton de las opciones la abre", export:IsShown(), true)
export.link.scripts.OnEscapePressed(export.link)
expect("escape la cierra", export:IsShown(), false)

ui.Slash("forget")
expect("olvidar pide confirmar", ui.ns.learn.Count(), 43)
ui.Slash("forget yes")
expect("y olvida", ui.ns.learn.Count(), 0)

print("-- epicos: del ? al consejo")
local EPIC60 = { knows = true, info = { 4, 60, 10, 4 }, prices = { [20725] = 900, [14344] = 90, item = 1 } }
ui = Login(nil, EPIC60)
for _ = 1, 12 do Disenchant(ui, { { 20725, 1 } }) end
Hover(ui)
expect("12: dice cuantos faltan", Has("Your own disenchants so far: 12 of 30"), true)
expect("12: sin precio", GameTooltip.right["Disenchant"], "?")
for _ = 1, 18 do Disenchant(ui, { { 14344, 3 } }) end
Hover(ui)
expect("30: porcentaje propio", Has("40%  1  ") and Has("60%  3  "), true)
expect("30: valor", GameTooltip.right["Disenchant"], "0g 5s 22c")
expect("30: sin consejo", Has("Better"), false)
expect("30: lo dice", Has("too few for advice"), true)
for _ = 1, 70 do Disenchant(ui, { { 20725, 1 } }) end
Hover(ui)
expect("100: aconseja", Has("Better to disenchant"), true)

print("-- azules raros")
DisenchantForeverData = nil
ui = Login(nil, { knows = true, info = { 3, 37, 10, 4 }, item = "|cff|Hitem:10329::|h[Scarlet Belt]|h|r" })
Disenchant(ui, { { 11137, 2 } })
expect("los de la lista no cuentan", ui.ns.learn.Count(), 0)
ui = Login(nil, { knows = true, info = { 3, 37, 10, 4 } })
Disenchant(ui, { { 11137, 2 } })
expect("uno sin fichar tampoco", ui.ns.learn.Count(), 0)
Disenchant(ui, { { 11139, 1 } })
expect("el normal si", Seen("4:3:36", "11139x1"), 1)
DisenchantForeverData = nil

print("-- textos")
ui = Login(nil, { knows = true })
ui.button.scripts.OnEnter(ui.button)
local hint = GameTooltip.lines[#GameTooltip.lines]
expect("pista de la ventanita", hint, "/dis options opens the options window.")
ui = Login(nil, { knows = true, locale = "esES" })
ui.button.scripts.OnEnter(ui.button)
expect("pista en espanol", GameTooltip.lines[#GameTooltip.lines], "/dis options abre la ventana de opciones.")
ui.Slash("status")
expect("diagnostico", Said("visibility: auto"), true)

local NEW = { "/dis options opens the options window.", "the button will show when combat ends.",
    "the button will hide when combat ends.",
    "this character does not know Disenchant, so the button stays hidden. |cffffd100/dis|r shows it.",
    "Gamepad mode (macro)", "Create macro",
    'Keeps the macro "%s" aimed at the next item, with the button shown or hidden.',
    "Put it on an action bar or bind it to a gamepad button.",
    '"Create macro" makes it and puts it on your cursor.',
    "The addon rewrites it whenever your bags change.",
    'gamepad mode on: the macro "%s" follows the next item, with the button shown or hidden.',
    'gamepad mode off: the macro "%s" does nothing until you turn it back on.',
    "turn on gamepad mode first: |cffffd100/dis gamepad|r or the options window.",
    "macros cannot be made in combat.", "no free macro slots: delete one in /macro and try again.",
    "the game did not let me make the macro: %s",
    'macro "%s" ready and on your cursor: drop it on an action bar. It is also in /macro.',
    "  |cffffd100/dis gamepad|r - gamepad mode: a macro that follows the next item",
    "  |cffffd100/dis macro|r - make that macro and put it on your cursor",
    "Count the Arcane Salvager",
    "Shows what items give, and are worth, when disenchanted near one. Only greens change.",
    "It is an estimate: the game does not say how much it adds.",
    "On. Click to turn it off.", "Off. Click to turn it on.",
    "Arcane Salvager: on.", "Arcane Salvager: off.",
    "  |cffffd100/dis salvager|r - count the Arcane Salvager in materials and values",
    "Your own disenchants so far: %d of %d",
    "Counts %d disenchants of your own",
    "From %d disenchants of your own, too few for advice",
    "From %d disenchants of your own",
    "nothing learned yet.",
    "forgotten: %d disenchants.",
    "this deletes what the addon learned from %d disenchants. Type |cffffd100/dis forget yes|r to do it.",
    "Press Ctrl+C to copy it. It holds only counts: no names, characters or realms.",
    "  |cffffd100/dis export|r - copy what the addon has learned",
    "  |cffffd100/dis forget|r - delete what the addon has learned",
    "Want to help correct the numbers for everybody? Paste it in this form. The link is copied the same way:",
    "Share my counts",
    "Shows what the addon has counted and the link to send it in. Nothing is sent on its own." }
local languages = 0
for lang, texts in pairs(ui.ns.L) do
    languages = languages + 1
    for _, key in ipairs(NEW) do
        if not texts[key] then expect(lang .. " traduce [" .. key .. "]", nil, "algo") end
    end
    if texts["/dis for the options."] then expect(lang .. " sin la pista vieja", true, false) end
end
expect("idiomas con todo traducido", languages, 10)

print()
if failures > 0 then
    print(failures .. " FALLO(S)")
    os.exit(1)
end
print("todo bien")
