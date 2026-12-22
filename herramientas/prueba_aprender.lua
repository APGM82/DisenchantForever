-- Prueba fuera del juego de Learn.lua: que la mezcla no se deje llevar por la suerte,
-- que descubra una tabla equivocada y que en la duda no apunte nada.
-- Uso: lua5.1 herramientas/prueba_aprender.lua [carpeta del addon]

local here = arg[0]:match("^(.*)/") or "."
local dir = arg[1] or (here .. "/../DisenchantForever")
local ns = {}
for _, file in ipairs({ "Materials.lua", "Learn.lua" }) do
    assert(loadfile(dir .. "/" .. file))("DisenchantForever", ns)
end
local M, Learn = ns.materials, ns.learn

local failures, checks = 0, 0
local function expect(what, got, want)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print(("FALLO %s: se esperaba [%s] y salio [%s]"):format(what, tostring(want), tostring(got)))
    end
end
local function near(what, got, want, margin)
    expect(("%s (%.2f, quiere %.2f)"):format(what, got, want), math.abs(got - want) <= margin, true)
end

math.randomseed(12345)
-- un desencantado al azar segun un tramo
local function Roll(row)
    local dice, sum = math.random() * 100, 0
    for i = 3, #row do
        sum = sum + row[i][1]
        if dice < sum or i == #row then return row[i][4], math.random(row[i][2], row[i][3]) end
    end
end
local function Feed(key, truth, n)
    for _ = 1, n do Learn.Add(key, Roll(truth)) end
end
local function One() return 1 end
local function Chance(row, material)
    for i = 3, #row do if row[i][4] == material then return row[i][1], row[i][5] end end
    return 0
end

local base, key = M.Find(4, 2, 28)
expect("clave", key, "4:2:26")
expect("clave con salvager", select(2, M.Find(4, 2, 28, nil, true)), "4:2:26+")
expect("los azules raros no tienen clave", select(2, M.Find(4, 3, 37, 10329)), nil)

-- sin nada apuntado, o con lo guardado roto, la tabla tal cual
Learn.Init(nil)
expect("vacio", Learn.Row(base, key), base)
Learn.Init({ seen = "roto", id = 7 })
expect("guardado roto", Learn.Row(base, key), base)
Learn.Init({ seen = { [key] = { basura = 3 } } })
expect("dato roto", Learn.Row(base, key), base)

-- mala racha: diez fragmentos seguidos casi no mueven la tabla
Learn.Init(nil)
for _ = 1, 10 do Learn.Add(key, 11084, 1) end
near("racha de 10 fragmentos", (Chance(Learn.Row(base, key), 11084)), 5, 2)

-- suerte normal: en todos los tramos confirmados, la tabla no se da por mala
local wrong, worst = 0, 0
for try = 1, 60 do
    Learn.Init(nil)
    for _, class in ipairs({ 2, 4 }) do
        for quality = 2, 4 do
            for level = 5, 65, 5 do
                for _, salvager in ipairs({ false, true }) do
                    local row, k = M.Find(class, quality, level, nil, salvager)
                    if row and not row.unconfirmed then
                        Learn.Forget()
                        for _ = 1, 8 do
                            Feed(k, row, 30)
                            local got = Learn.Row(row, k)
                            if not got.blend then wrong = wrong + 1 end
                            local a, b = M.Value(got, One), M.Value(row, One)
                            worst = math.max(worst, math.abs(a - b) / b)
                        end
                    end
                end
            end
        end
    end
end
expect("tabla buena dada por mala", wrong, 0)
expect(("la suerte mueve poco el valor (peor caso %.1f%%)"):format(worst * 100), worst < 0.12, true)

-- el error de la 1.45: la tabla decia astral y dan magia. Se tiene que notar pronto.
local truth = M.Find(2, 2, 28)
local old = { 26, 30, { 75, 1, 2, 11082 }, { 20, 1, 2, 11083 }, { 5, 1, 1, 11084 } }
local late = 0
for try = 1, 200 do
    Learn.Init(nil)
    Feed("2:2:26", truth, 40)
    local row = Learn.Row(old, "2:2:26")
    if row.blend or Chance(row, 11082) > 0 then late = late + 1 end
end
expect("tabla equivocada sin descubrir a los 40", late, 0)
Feed("2:2:26", truth, 20)
expect("con 60 aun no aconseja", Learn.Row(old, "2:2:26").few, true)
Feed("2:2:26", truth, 340)
local row = Learn.Row(old, "2:2:26")
expect("con 400 si", row.few, false)
near("y acierta la magia", (Chance(row, 10939)), 75, 8)

-- un error pequeno se va aplanando
local slight = { 26, 30, { 65, 1, 2, 11083 }, { 30, 1, 2, 11082 }, { 5, 1, 1, 11084 } }
Learn.Init(nil)
Feed(key, base, 20000)
near("error pequeno tras 20000", (Chance(Learn.Row(slight, key), 11083)), 75, 1.5)

-- la cantidad media tambien se corrige
Learn.Init(nil)
Feed(key .. "+", (M.Find(4, 2, 28, nil, true)), 5000)
local _, mean = Chance(Learn.Row(base, key .. "+"), 11083)
near("media con uno mas", mean, 2, 0.05)

-- sin confirmar: nada hasta 30, valor hasta 100, luego consejo
local epic, ekey = M.Find(4, 4, 60)
Learn.Init(nil)
Feed(ekey, epic, 29)
row = Learn.Row(epic, ekey)
expect("29: sin confirmar", row.unconfirmed, true)
expect("29: dice cuantos", row.own, 29)
expect("29: sin precio", (M.Value(row, One)), 0)
Feed(ekey, epic, 1)
row = Learn.Row(epic, ekey)
expect("30: con precio", row.unconfirmed == nil and M.Value(row, One) > 0, true)
expect("30: sin consejo", row.few, true)
Feed(ekey, epic, 70)
expect("100: con consejo", Learn.Row(epic, ekey).few, false)
expect("la tabla sigue igual", epic.own, nil)

-- los porcentajes cuadran siempre
local sum = 0
for i = 3, #row do sum = sum + row[i][1] end
near("suma lo visto", sum, 100, 0.001)
Learn.Init(nil)
Feed(key, base, 77)
Learn.Add(key, 20725, 1)
sum, row = 0, Learn.Row(base, key)
for i = 3, #row do sum = sum + row[i][1] end
near("suma la mezcla, con un material suelto", sum, 100, 0.001)

-- contar, exportar y olvidar
Learn.Init(nil)
Learn.Add("4:2:26", 11083, 1)
Learn.Add("4:2:26", 11083, 1)
Learn.Add("4:2:26", 11083, 2)
Learn.Add("4:2:26+", 11083, 3)
local all, salvaged = Learn.Count()
expect("contados", all .. "/" .. salvaged, "4/1")
local text = Learn.Export("1.0", "71542")
expect("exportado", text:gsub("^DF1 1%.0 71542 %x%x%x%x%x%x%x%x\n", ""), "4:2:26 11083x1=2 11083x2=1\n4:2:26+ 11083x3=1\nEND 2")
Learn.Forget()
expect("olvidado", (Learn.Count()), 0)

-- ---------------------------------------------------------------- apuntar
local bags, salvager, loot, saved, R
local function New()
    bags, salvager, loot, saved = { axe = 2, helm = 1 }, false, { nil, nil, false }, {}
    R = Learn.Recorder({
        Bags = function() local c = {}; for k, v in pairs(bags) do c[k] = v end; return c end,
        Salvager = function() return salvager end,
        Loot = function() return unpack(loot, 1, 3) end,
        Save = function(...) saved[#saved + 1] = table.concat({ tostring((...)), select(2, ...) == nil and "" or select(2, ...), (select(3, ...)), tostring((select(4, ...))) }, " ") end,
    })
end
local function Said() return table.concat(saved, "|") end
local DUST = { 11083, 2, true }

New()
R.Start("a", 0); R.Success("a", 3); loot = DUST; R.Loot(3.1); R.Loot(3.2); bags.axe = 1; R.Bags(3.4)
expect("normal", Said(), "axe 11083 2 false")
R.Bags(4)
expect("no se apunta dos veces", #saved, 1)

New(); salvager = true
R.Start("a", 0); R.Success("a", 3); bags.helm = nil; R.Bags(3.1); loot = DUST; R.Loot(3.2)
expect("el objeto se va antes que el botin", Said(), "helm 11083 2 true")

New()
R.Start("a", 0); loot = DUST; R.Loot(2.9); R.Success("a", 3); bags.axe = 1; R.Bags(3.4)
expect("botin antes de acabar el hechizo", Said(), "axe 11083 2 false")

New()
R.Start("a", 0); R.Success("a", 3); loot = DUST; R.Loot(3.1); bags.axe = 1; R.Start("b", 3.2)
loot = { 10939, 1, true }; R.Success("b", 6.2); R.Loot(6.3); bags.axe = nil; R.Bags(6.5)
expect("dos seguidos sin pausa", Said(), "axe 11083 2 false|axe 10939 1 false")

New()
R.Start("a", 0); R.Stop("a"); loot = DUST; R.Loot(1); bags.axe = 1; R.Bags(1.1)
expect("cancelado", #saved, 0)
New()
R.Start("a", 0); R.Success("a", 3); loot = DUST; R.Loot(3.1); bags.axe, bags.helm = 1, nil; R.Bags(3.3)
expect("se van dos objetos", #saved .. "/" .. R.dropped, "0/1")
New()
R.Start("a", 0); salvager = true; R.Success("a", 3); loot = DUST; R.Loot(3.1); bags.axe = 1; R.Bags(3.3)
expect("el buff cambia a mitad", #saved .. "/" .. R.dropped, "0/1")
New(); salvager = nil
R.Start("a", 0); R.Success("a", 3); loot = DUST; R.Loot(3.1); bags.axe = 1; R.Bags(3.3)
expect("no se sabe si hay buff", #saved .. "/" .. R.dropped, "0/1")
New()
R.Start("a", 0); R.Success("a", 3); loot = { nil, nil, true }; R.Loot(3.1); bags.axe = 1; R.Bags(3.3)
expect("otro botin", #saved .. "/" .. R.dropped, "0/1")
New()
R.Start("a", 0); R.Success("a", 3); R.Loot(3.1); loot = DUST; R.Loot(3.2); bags.axe = 1; R.Bags(3.3)
expect("botin a medio llegar", #saved, 1)
New()
R.Start("a", 0); R.Success("a", 3); loot = DUST; R.Loot(3.1); bags.axe = 1; R.Bags(60)
expect("bolsas llenas mucho rato", #saved .. "/" .. R.dropped, "0/1")
New()
loot = DUST; R.Loot(1); bags.axe = 1; R.Bags(1.1); R.Success("z", 2)
expect("polvo que no es de desencantar", #saved .. "/" .. R.dropped, "0/0")

print(checks .. " comprobaciones, " .. failures .. " fallo(s)")
if failures > 0 then os.exit(1) end
