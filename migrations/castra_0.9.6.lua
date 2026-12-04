-- 0.9.5 removed the hidden turrets of Krastorio 2's teleporters and tesla coils on Castra: rebuild those buildings on
-- the next tick (see rebuild_k2_buildings in control.lua).
if game.surfaces["castra"] and storage.castra then
    storage.castra.rebuild_k2_buildings = true
end
