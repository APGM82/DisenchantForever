-- Lo que han dado los desencantados de esta cuenta, y como corrige la tabla de Materials.lua.
--
-- data.seen[tramo]["material x cantidad"] = veces. El tramo es clase:calidad:nivel, con "+"
-- detras si fue cerca de un Arcane Salvager. Que objeto era no se guarda.

local _, ns = ...

local Learn = {}
ns.learn = Learn

local TABLE_WEIGHT = 500    -- la tabla pesa como estos desencantados
Learn.ENOUGH = 30           -- desde aqui, valor propio donde la tabla no sabe
Learn.ADVICE = 100          -- y desde aqui, consejo
local WRONG = 6             -- desviaciones para dar por mala la tabla

local data
local totals = {}

local function NewID()
    return string.format("%04x%04x", math.random(0, 65535), math.random(0, 65535))
end

function Learn.Init(saved)
    data = type(saved) == "table" and saved or {}
    data.version = 1
    data.id = type(data.id) == "string" and data.id or NewID()
    data.seen = type(data.seen) == "table" and data.seen or {}
    totals = {}
    return data
end

function Learn.Forget()
    data.seen = {}
    data.id = NewID()
    totals = {}
end

function Learn.Add(key, material, count)
    local bracket = data.seen[key] or {}
    data.seen[key] = bracket
    local what = material .. "x" .. count
    bracket[what] = (bracket[what] or 0) + 1
    totals[key] = nil
end

-- lo visto en un tramo
local function Total(key)
    if totals[key] then return totals[key] end

    local total = { n = 0, mats = {} }
    for what, times in pairs(data.seen[key] or {}) do
        local material, count = what:match("^(%d+)x(%d+)$")
        material, count = tonumber(material), tonumber(count)
        if material then
            local mat = total.mats[material] or { times = 0, sum = 0, low = count, high = count }
            total.mats[material] = mat
            mat.times = mat.times + times
            mat.sum = mat.sum + times * count
            mat.low = math.min(mat.low, count)
            mat.high = math.max(mat.high, count)
            total.n = total.n + times
        end
    end
    totals[key] = total
    return total
end

-- la tabla no cuadra con lo visto ni con muy mala suerte
local function Wrong(row, total)
    if total.n < Learn.ENOUGH then return false end
    local known = {}
    for i = 3, #row do
        local chance, low, high, material = unpack(row[i])
        known[material] = true
        local p = chance / 100
        local mat = total.mats[material] or { times = 0, sum = 0 }
        local spread = math.sqrt(total.n * p * (1 - p) + 1)
        if math.abs(mat.times - total.n * p) > WRONG * spread then return true end

        local width = high - low + 1
        spread = math.sqrt(mat.times * (width * width - 1) / 12 + 1)
        if math.abs(mat.sum - mat.times * (low + high) / 2) > WRONG * spread then return true end
    end
    for material, mat in pairs(total.mats) do
        if not known[material] and mat.times > WRONG then return true end
    end
    return false
end

-- solo lo visto
local function Own(row, total)
    local own = { row[1], row[2], salvager = row.salvager, own = total.n, few = total.n < Learn.ADVICE }
    for material, mat in pairs(total.mats) do
        own[#own + 1] = { 100 * mat.times / total.n, mat.low, mat.high, material, mat.sum / mat.times }
    end
    -- lo mas probable arriba
    local drops = { unpack(own, 3) }
    table.sort(drops, function(a, b)
        if a[1] ~= b[1] then return a[1] > b[1] end
        return a[4] < b[4]
    end)
    for i, drop in ipairs(drops) do own[i + 2] = drop end
    return own
end

-- la tabla, movida poco a poco por lo visto
local function Blend(row, total)
    local seen = 0
    for i = 3, #row do
        local mat = total.mats[row[i][4]]
        seen = seen + (mat and mat.times or 0)
    end
    local blend = { row[1], row[2], salvager = row.salvager, own = total.n, blend = true }
    for i = 3, #row do
        local chance, low, high, material = unpack(row[i])
        local mat = total.mats[material] or { times = 0, sum = 0 }
        local weight = TABLE_WEIGHT * chance / 100
        blend[i] = {
            100 * (weight + mat.times) / (TABLE_WEIGHT + seen), low, high, material,
            (weight * (low + high) / 2 + mat.sum) / (weight + mat.times),
        }
    end
    return blend
end

-- el tramo corregido con lo visto. Sin clave (los azules que dan lo de un verde) se queda como esta.
function Learn.Row(row, key)
    if not data or not key then return row end
    local total = Total(key)
    if total.n == 0 then return row end

    if row.unconfirmed and total.n < Learn.ENOUGH then
        local copy = { own = total.n, unconfirmed = true }
        for i, value in ipairs(row) do copy[i] = value end
        return copy
    end
    if row.unconfirmed or Wrong(row, total) then return Own(row, total) end
    return Blend(row, total)
end

-- cuantos desencantados hay apuntados, y cuantos con el Salvager
function Learn.Count()
    local all, salvager = 0, 0
    for key in pairs(data and data.seen or {}) do
        local n = Total(key).n
        all = all + n
        if key:sub(-1) == "+" then salvager = salvager + n end
    end
    return all, salvager
end

local function Sorted(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

-- los recuentos en texto. El identificador es al azar, solo para no sumar dos veces al mismo.
function Learn.Export(version, build)
    local lines = {}
    for _, key in ipairs(Sorted(data.seen)) do
        local parts = { key }
        for _, what in ipairs(Sorted(data.seen[key])) do
            parts[#parts + 1] = what .. "=" .. data.seen[key][what]
        end
        lines[#lines + 1] = table.concat(parts, " ")
    end
    table.insert(lines, 1, ("DF1 %s %s %s"):format(version or "?", build or "?", data.id))
    lines[#lines + 1] = "END " .. (#lines - 1)
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------- apuntar
-- Se apunta solo si no hay dudas: un hechizo que acaba bien, un solo material en el botin
-- y un solo objeto menos en las bolsas. Si algo no cuadra, se deja pasar.

local WAIT = 20     -- segundos para que llegue el botin y se vaya el objeto
local cast

-- env: Bags() -> { [enlace] = cuantos }, Salvager() -> true, false o nil, Loot() -> material, cuantos, listo
-- y Save(enlace, material, cuantos, salvager)
function Learn.Recorder(env)
    local R = { dropped = 0 }

    local function Drop(why)
        cast = nil
        R.dropped = R.dropped + 1
        R.why = why
    end

    local function Resolve(last)
        if not cast or not cast.done or not cast.material then return end
        local now = env.Bags()
        local gone, count = nil, 0
        for link, before in pairs(cast.bags) do
            local less = before - (now[link] or 0)
            if less > 0 then gone, count = link, count + less end
        end
        if count == 1 then
            local c = cast
            cast = nil
            env.Save(gone, c.material, c.count, c.salvager)
        elseif count > 1 then
            Drop("more than one item left the bags")
        elseif last then
            Drop("the item did not leave the bags")
        end
    end

    local function Expired(time)
        if cast and time > cast.time + WAIT then Drop("took too long") end
    end

    function R.Start(guid, time)
        Resolve(true)
        if cast then Drop("no loot seen") end
        local salvager = env.Salvager()
        if salvager == nil then return Drop("cannot read the salvager buff") end
        cast = { guid = guid, time = time, bags = env.Bags(), salvager = salvager }
    end

    function R.Stop(guid)
        if cast and cast.guid == guid and not cast.done then cast = nil end
    end

    function R.Success(guid, time)
        Expired(time)
        if not cast or cast.guid ~= guid then return end
        cast.done, cast.time = true, time
        -- si el buff vino o se fue a mitad no se sabe cual conto
        if env.Salvager() ~= cast.salvager then return Drop("the salvager buff changed") end
        Resolve()
    end

    function R.Loot(time)
        Expired(time)
        if not cast or cast.material then return end
        local material, count, ready = env.Loot()
        if not ready then return end
        if not material then return Drop("other loot") end
        cast.material, cast.count = material, count
        Resolve()
    end

    function R.Bags(time)
        Expired(time)
        Resolve()
    end

    cast = nil
    return R
end
