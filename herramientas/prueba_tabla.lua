-- Prueba fuera del juego de Materials.lua: que cubra los tramos del cliente
-- (ItemDisenchantLoot.csv), que los porcentajes cuadren y que coincida con lo
-- contado en Forever. Uso: lua5.1 herramientas/prueba_tabla.lua [carpeta del addon]

local here = arg[0]:match("^(.*)/") or "."
local dir = arg[1] or (here .. "/../DisenchantForever")

local ns = {}
assert(loadfile(dir .. "/Materials.lua"))("DisenchantForever", ns)
local M = ns.materials

local failures, checks = 0, 0
local function expect(what, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(("FALLO %s: se esperaba [%s] y salio [%s]"):format(what, tostring(want), tostring(got)))
    end
end

local function One() return 1 end

-- cada nivel, calidad y clase: hay tramo justo donde lo tiene el cliente
local client = {}
for line in io.lines(here .. "/ItemDisenchantLoot.csv") do
    local class, quality, low, high = line:match("^(%d+),(%d+),(%d+),(%d+)")
    if class then
        for level = tonumber(low), tonumber(high) do
            client[class .. quality .. "/" .. level] = low .. "-" .. high
        end
    end
end
for _, class in ipairs({ 2, 4 }) do
    for quality = 0, 5 do
        for level = 1, 110 do
            local key = class .. quality .. "/" .. level
            local row = M.Find(class, quality, level)
            expect("tramo " .. key, row and (row[1] .. "-" .. row[2]), client[key])
            if row then
                local sum = 0
                for i = 3, #row do
                    local chance, low, high, itemID = unpack(row[i])
                    sum = sum + chance
                    expect("cantidades " .. key, low >= 1 and high >= low, true)
                    expect("nombre " .. key, M.names[itemID] ~= nil, true)
                end
                expect("suma " .. key, math.abs(sum - 100) < 0.001, true)

                local total, complete = M.Value(row, One)
                if row.unconfirmed then
                    expect("sin confirmar no tiene precio " .. key, total == 0 and not complete, true)
                end

                -- con el salvager: medio mas de polvo y esencia en verdes, nada en el resto
                local boosted = M.Find(class, quality, level, nil, true)
                expect("salvager marcado " .. key, boosted.salvager or false, quality == 2)
                for i = 3, #row do
                    local a, b = row[i], boosted[i]
                    local extra = (quality == 2 and a[3] > a[2]) and 1 or 0
                    expect("salvager " .. key, b[3] - a[3], extra)
                    expect("salvager no toca lo demas " .. key, a[1] == b[1] and a[2] == b[2] and a[4] == b[4], true)
                end
                expect("la tabla no se queda cambiada " .. key, M.Find(class, quality, level), row)
            end
        end
    end
end

-- wowhead.com/forever, 22/12/2026: { clase, calidad, nivel, material, veces, de, minimo, maximo }
local COUNTED = {
    { 4, 2, 10, 10940, 44877, 56186, 1, 2 }, { 4, 2, 10, 10938, 9899, 47559, 1, 2 },
    { 2, 2, 10, 10938, 25452, 31720, 1, 2 },
    { 4, 2, 18, 10940, 30184, 40230, 2, 3 }, { 2, 2, 18, 10939, 12919, 17323, 1, 2 },
    { 4, 2, 23, 10940, 7438, 9876, 4, 6 },   { 4, 2, 23, 10998, 5359, 33959, 1, 2 },
    { 2, 2, 23, 10939, 7576, 10073, 1, 2 },  { 2, 2, 28, 10939, 4486, 5930, 1, 2 },
    { 4, 2, 28, 11083, 19639, 26112, 1, 2 }, { 4, 2, 28, 11082, 5965, 28611, 1, 2 },
    { 4, 2, 33, 11083, 7116, 9400, 2, 5 },   { 2, 2, 33, 11134, 2206, 2937, 1, 2 },
    { 4, 2, 38, 11137, 11375, 15126, 1, 2 }, { 2, 2, 38, 11135, 2221, 2995, 1, 2 },
    { 4, 2, 43, 11137, 6734, 8857, 2, 5 },   { 2, 2, 43, 11174, 1570, 2080, 1, 2 },
    { 4, 2, 48, 11176, 5743, 7489, 1, 2 },   { 2, 2, 48, 11175, 1125, 1460, 1, 2 },
    { 4, 2, 53, 11176, 5759, 7633, 2, 5 },   { 2, 2, 53, 16202, 718, 961, 1, 2 },
    { 4, 2, 58, 16204, 10096, 13502, 1, 2 }, { 2, 2, 58, 16203, 2281, 3071, 1, 2 },
    { 4, 2, 65, 16204, 4516, 5998, 2, 5 },   { 2, 2, 65, 16203, 674, 896, 2, 3 },
    { 2, 3, 18, 10939, 1579, 2097, 2, 3 },   { 2, 3, 18, 10978, 76, 1514, 1, 1 },
    { 4, 3, 10, 10940, 747, 967, 2, 3 },     { 4, 3, 10, 10938, 220, 967, 2, 3 },
    { 4, 3, 58, 20725, 45, 11994, 1, 1 },    { 4, 3, 65, 20725, 80, 17773, 1, 1 },
}
for _, c in ipairs(COUNTED) do
    local class, quality, level, itemID, times, of, low, high = unpack(c)
    local what = ("contado clase %d calidad %d nivel %d objeto %d"):format(class, quality, level, itemID)
    local found
    for i, drop in ipairs(M.Find(class, quality, level)) do
        if i > 2 and drop[4] == itemID then found = drop end
    end
    expect(what, found ~= nil, true)
    if found then
        expect(what .. " porcentaje", math.abs(found[1] - 100 * times / of) < 3, true)
        expect(what .. " cantidad", found[2] .. "-" .. found[3], low .. "-" .. high)
    end
end

-- ninguna arma verde da esencia astral
for level = 1, 99 do
    for i, drop in ipairs(M.Find(2, 2, level) or {}) do
        if i > 2 then expect("astral en arma verde " .. level, drop[4] == 10998 or drop[4] == 11082, false) end
    end
end

-- azules que dan lo de un verde: sin precio, y el salvager no los toca
local belt = M.Find(4, 3, 37, 10329, true)
expect("Scarlet Belt da polvo", belt[3][4], 11137)
expect("Scarlet Belt sin confirmar", belt.unconfirmed, true)
expect("Scarlet Belt sin salvager", belt.salvager, nil)
expect("Scarlet Belt sin precio", (M.Value(belt, One)), 0)
expect("el verde de al lado sigue confirmado", M.Find(4, 2, 37).unconfirmed, nil)

print(checks .. " comprobaciones, " .. failures .. " fallo(s)")
if failures > 0 then os.exit(1) end
