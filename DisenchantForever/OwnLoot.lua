-- Objetos que se desencantan en un botin propio y no en los materiales de siempre
-- (flag 0x40000000 de Flags_1 en ItemSparse), sean de la clase que sean.
-- Generado por herramientas/actualizar_datos.py con la build 1.60.1.71542: no tocar a mano.

local _, ns = ...

ns.ownLoot = {}

for _, itemID in ipairs({
    242266, 242267, 242268, 242363, 247883, 273878, 275724, 276538, 276539, 276540, 276541,
}) do
    ns.ownLoot[itemID] = true
end
