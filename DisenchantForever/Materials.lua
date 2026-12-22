-- Lo que sale al desencantar cada objeto.
--
-- Los tramos son los del cliente de Forever (tabla ItemDisenchantLoot, build 1.60.1.70425): clase,
-- calidad y nivel de objeto. Lo que sale de cada tramo lo decide el servidor y no viene en el cliente,
-- asi que porcentajes y cantidades son los de vmangos (disenchant_loot_template, base del 28/09/2026),
-- que reproduce Classic 1.12. cmangos (classic-db z2815) da lo mismo salvo donde se dice.
-- Contrastado el 22/12/2026 con los desencantados de Forever que cuenta wowhead; lo que cambia lleva "forever:".

local _, ns = ...

local M = {}
ns.materials = M

local STRANGE_DUST, SOUL_DUST, VISION_DUST, DREAM_DUST, ILLUSION_DUST = 10940, 11083, 11137, 11176, 16204
local LESSER_MAGIC, GREATER_MAGIC = 10938, 10939
local LESSER_ASTRAL, GREATER_ASTRAL = 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC = 11134, 11135
local LESSER_NETHER, GREATER_NETHER = 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMERING, LARGE_GLIMMERING = 10978, 11084
local SMALL_GLOWING, LARGE_GLOWING = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344
local NEXUS = 20725

-- solo se ven si el juego aun no tiene cargado el nombre traducido
M.names = {
    [STRANGE_DUST] = "Strange Dust", [SOUL_DUST] = "Soul Dust", [VISION_DUST] = "Vision Dust",
    [DREAM_DUST] = "Dream Dust", [ILLUSION_DUST] = "Illusion Dust",
    [LESSER_MAGIC] = "Lesser Magic Essence", [GREATER_MAGIC] = "Greater Magic Essence",
    [LESSER_ASTRAL] = "Lesser Astral Essence", [GREATER_ASTRAL] = "Greater Astral Essence",
    [LESSER_MYSTIC] = "Lesser Mystic Essence", [GREATER_MYSTIC] = "Greater Mystic Essence",
    [LESSER_NETHER] = "Lesser Nether Essence", [GREATER_NETHER] = "Greater Nether Essence",
    [LESSER_ETERNAL] = "Lesser Eternal Essence", [GREATER_ETERNAL] = "Greater Eternal Essence",
    [SMALL_GLIMMERING] = "Small Glimmering Shard", [LARGE_GLIMMERING] = "Large Glimmering Shard",
    [SMALL_GLOWING] = "Small Glowing Shard", [LARGE_GLOWING] = "Large Glowing Shard",
    [SMALL_RADIANT] = "Small Radiant Shard", [LARGE_RADIANT] = "Large Radiant Shard",
    [SMALL_BRILLIANT] = "Small Brilliant Shard", [LARGE_BRILLIANT] = "Large Brilliant Shard",
    [NEXUS] = "Nexus Crystal",
}

-- tres inferiores hacen una superior y al reves: si falta un precio vale el de la pareja
M.pairs = {
    [LESSER_MAGIC] = { GREATER_MAGIC, 1 / 3 },     [GREATER_MAGIC] = { LESSER_MAGIC, 3 },
    [LESSER_ASTRAL] = { GREATER_ASTRAL, 1 / 3 },   [GREATER_ASTRAL] = { LESSER_ASTRAL, 3 },
    [LESSER_MYSTIC] = { GREATER_MYSTIC, 1 / 3 },   [GREATER_MYSTIC] = { LESSER_MYSTIC, 3 },
    [LESSER_NETHER] = { GREATER_NETHER, 1 / 3 },   [GREATER_NETHER] = { LESSER_NETHER, 3 },
    [LESSER_ETERNAL] = { GREATER_ETERNAL, 1 / 3 }, [GREATER_ETERNAL] = { LESSER_ETERNAL, 3 },
}

-- { nivel minimo, nivel maximo, { %, cantidad minima, cantidad maxima, objeto }, ... }
local ARMOR_UNCOMMON = {
    { 5, 15,  { 80, 1, 2, STRANGE_DUST },  { 20, 1, 2, LESSER_MAGIC } },
    { 16, 20, { 75, 2, 3, STRANGE_DUST },  { 20, 1, 2, GREATER_MAGIC },   { 5, 1, 1, SMALL_GLIMMERING } },
    { 21, 25, { 75, 4, 6, STRANGE_DUST },  { 15, 1, 2, LESSER_ASTRAL },   { 10, 1, 1, SMALL_GLIMMERING } },
    { 26, 30, { 75, 1, 2, SOUL_DUST },     { 20, 1, 2, GREATER_ASTRAL },  { 5, 1, 1, LARGE_GLIMMERING } },
    { 31, 35, { 75, 2, 5, SOUL_DUST },     { 20, 1, 2, LESSER_MYSTIC },   { 5, 1, 1, SMALL_GLOWING } },
    { 36, 40, { 75, 1, 2, VISION_DUST },   { 20, 1, 2, GREATER_MYSTIC },  { 5, 1, 1, LARGE_GLOWING } },
    { 41, 45, { 75, 2, 5, VISION_DUST },   { 20, 1, 2, LESSER_NETHER },   { 5, 1, 1, SMALL_RADIANT } },
    { 46, 50, { 75, 1, 2, DREAM_DUST },    { 20, 1, 2, GREATER_NETHER },  { 5, 1, 1, LARGE_RADIANT } },
    { 51, 55, { 75, 2, 5, DREAM_DUST },    { 20, 1, 2, LESSER_ETERNAL },  { 5, 1, 1, SMALL_BRILLIANT } },
    { 56, 60, { 75, 1, 2, ILLUSION_DUST }, { 20, 1, 2, GREATER_ETERNAL }, { 5, 1, 1, LARGE_BRILLIANT } },
    -- cmangos: 2 esencias, no 2-3
    { 61, 99, { 75, 2, 5, ILLUSION_DUST }, { 20, 2, 3, GREATER_ETERNAL }, { 5, 1, 1, LARGE_BRILLIANT } },
}

-- las armas dan sobre todo esencia
local WEAPON_UNCOMMON = {
    { 5, 15,  { 80, 1, 2, LESSER_MAGIC },    { 20, 1, 2, STRANGE_DUST } },
    { 16, 20, { 75, 1, 2, GREATER_MAGIC },   { 20, 2, 3, STRANGE_DUST },  { 5, 1, 1, SMALL_GLIMMERING } },
    -- forever: de 21 a 30 tambien la superior de magia, astral no sale nunca
    { 21, 25, { 75, 1, 2, GREATER_MAGIC },   { 15, 4, 6, STRANGE_DUST },  { 10, 1, 1, SMALL_GLIMMERING } },
    { 26, 30, { 75, 1, 2, GREATER_MAGIC },   { 20, 1, 2, SOUL_DUST },     { 5, 1, 1, LARGE_GLIMMERING } },
    { 31, 35, { 75, 1, 2, LESSER_MYSTIC },   { 20, 2, 5, SOUL_DUST },     { 5, 1, 1, SMALL_GLOWING } },
    { 36, 40, { 75, 1, 2, GREATER_MYSTIC },  { 20, 1, 2, VISION_DUST },   { 5, 1, 1, LARGE_GLOWING } },
    { 41, 45, { 75, 1, 2, LESSER_NETHER },   { 20, 2, 5, VISION_DUST },   { 5, 1, 1, SMALL_RADIANT } },
    { 46, 50, { 75, 1, 2, GREATER_NETHER },  { 20, 1, 2, DREAM_DUST },    { 5, 1, 1, LARGE_RADIANT } },
    { 51, 55, { 75, 1, 2, LESSER_ETERNAL },  { 22, 2, 5, DREAM_DUST },    { 3, 1, 1, SMALL_BRILLIANT } },
    { 56, 60, { 75, 1, 2, GREATER_ETERNAL }, { 22, 1, 2, ILLUSION_DUST }, { 3, 1, 1, LARGE_BRILLIANT } },
    -- cmangos: 2 esencias, no 2-3
    { 61, 99, { 75, 2, 3, GREATER_ETERNAL }, { 22, 2, 5, ILLUSION_DUST }, { 3, 1, 1, LARGE_BRILLIANT } },
}

-- los azules son iguales en armas y armaduras desde el 21
local RARE_ARMOR = {
    -- forever: 967 desencantados, pero de solo dos objetos
    { 5, 15,  { 77, 2, 3, STRANGE_DUST }, { 23, 2, 3, LESSER_MAGIC }, unconfirmed = true },
    { 16, 20, { 75, 2, 3, STRANGE_DUST }, { 20, 1, 2, GREATER_MAGIC }, { 5, 1, 1, SMALL_GLIMMERING }, unconfirmed = true },
}
local RARE_WEAPON = {
    -- sin datos: lo de las armaduras del reves
    { 5, 15,  { 77, 2, 3, LESSER_MAGIC }, { 23, 2, 3, STRANGE_DUST }, unconfirmed = true },
    -- forever
    { 16, 20, { 75, 2, 3, GREATER_MAGIC }, { 20, 2, 3, STRANGE_DUST }, { 5, 1, 1, SMALL_GLIMMERING } },
}
for _, row in ipairs({
    { 21, 25, { 100, 1, 1, SMALL_GLIMMERING } },
    { 26, 30, { 100, 1, 1, LARGE_GLIMMERING } },
    { 31, 35, { 100, 1, 1, SMALL_GLOWING } },
    { 36, 40, { 100, 1, 1, LARGE_GLOWING } },
    { 41, 45, { 100, 1, 1, SMALL_RADIANT } },
    { 46, 50, { 100, 1, 1, LARGE_RADIANT } },
    { 51, 55, { 100, 1, 1, SMALL_BRILLIANT } },
    -- forever: cristal un 0.5% desde el 56
    { 56, 60, { 99.5, 1, 1, LARGE_BRILLIANT }, { 0.5, 1, 1, NEXUS } },
    { 61, 99, { 99.5, 1, 1, LARGE_BRILLIANT }, { 0.5, 1, 1, NEXUS } },
}) do
    table.insert(RARE_ARMOR, row)
    table.insert(RARE_WEAPON, row)
end

local EPIC = {
    { 40, 45, { 100, 2, 4, SMALL_RADIANT } },
    { 46, 50, { 100, 2, 4, LARGE_RADIANT } },
    { 51, 55, { 100, 2, 4, SMALL_BRILLIANT } },
    -- forever: el cristal no es seguro, entre el 70 y el 90% segun el objeto
    { 56, 60, { 80, 1, 1, NEXUS }, { 20, 2, 4, LARGE_BRILLIANT }, unconfirmed = true },
    { 61, 99, { 80, 1, 2, NEXUS }, { 20, 2, 4, LARGE_BRILLIANT }, unconfirmed = true },
}

-- forever: azules que dan lo de un verde, con el nivel del verde al que se parecen
local LIKE_GREEN = {
    [1934] = 20, [1936] = 18, [5444] = 20, [6632] = 20, [6898] = 25, [3562] = 29,
    [6686] = 34, [6688] = 34, [9450] = 34, [10333] = 36, [10329] = 37, [10331] = 38, [9398] = 40,
    [7747] = 41, [7749] = 41, [17508] = 41, [6832] = 42, [10772] = 42, [11265] = 42, [1604] = 45,
    [9419] = 47, [17751] = 51, [10803] = 54, [10804] = 54, [10805] = 54, [12018] = 54, [12041] = 54,
    [11902] = 56, [18345] = 60, [18346] = 60,
    [18347] = 61, [18350] = 61, [18351] = 61, [18352] = 61, [18353] = 61,
}

local CLASS_WEAPON, CLASS_ARMOR = 2, 4
local TABLES = {
    [CLASS_ARMOR]  = { [2] = ARMOR_UNCOMMON, [3] = RARE_ARMOR, [4] = EPIC },
    [CLASS_WEAPON] = { [2] = WEAPON_UNCOMMON, [3] = RARE_WEAPON, [4] = EPIC },
}

local function Copy(row)
    local copy = { unconfirmed = row.unconfirmed }
    for i, value in ipairs(row) do copy[i] = value end
    return copy
end

-- con el Arcane Salvager cada monton puede traer uno mas, todas las cantidades por igual.
-- Los fragmentos salen siempre de uno en uno y no cambian.
local function Salvaged(row)
    local copy = Copy(row)
    copy.salvager = true
    for i = 3, #row do
        local chance, low, high, itemID = unpack(row[i])
        if high > low then copy[i] = { chance, low, high + 1, itemID } end
    end
    return copy
end

-- el tramo de un objeto y su clave en Learn.lua, o nil si no se desencanta
function M.Find(classID, quality, level, itemID, salvager)
    local like = quality == 3 and LIKE_GREEN[itemID or 0]
    if like then quality, level = 2, like end

    local byQuality = TABLES[classID]
    local rows = byQuality and quality and byQuality[quality]
    if not rows or not level then return nil end
    for _, row in ipairs(rows) do
        if level >= row[1] and level <= row[2] then
            local key = classID .. ":" .. quality .. ":" .. row[1]
            if like then
                -- sin clave: no cuentan ni en los azules ni en los verdes
                row, key = Copy(row), nil
                row.unconfirmed = true
            elseif salvager and quality == 2 then
                row, key = Salvaged(row), key .. "+"
            end
            return row, key
        end
    end
    return nil
end

-- media de lo que se saca, en cobre. price(objeto) da el precio de uno o nil.
-- Devuelve tambien si estaban todos los precios; si no, el total se queda corto.
function M.Value(row, price)
    local total, complete = 0, not row.unconfirmed
    for i = 3, #row do
        local chance, low, high, itemID, mean = unpack(row[i])
        local each = price(itemID)
        if each and not row.unconfirmed then
            total = total + chance / 100 * (mean or (low + high) / 2) * each
        else
            complete = false
        end
    end
    return total, complete
end
