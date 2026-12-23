local migrated_storage = require("migrated_storage")

local storage_fields = {
    "banned_technologies",
    "capture_failures",
    "combat_roboports",
    "dataCollectors",
    "dataCollectorsPollution",
    "data_collectors_jammers",
    "jammed_data_collectors",
    "jammed_data_collectors_jammers",
    "jammers",
    "player_collector_positions",
}

local function ensure()
    if storage._migrated then
        local old = migrated_storage.take({ "castra" })
        if type(old) == "table" then
            migrated_storage.adopt(old)
        end
    end

    storage.castra = storage.castra or {}
    for _, field in ipairs(storage_fields) do
        storage.castra[field] = storage.castra[field] or {}
    end
end

---@param entities LuaEntity[]
local function prune_entities(entities)
    for i = #entities, 1, -1 do
        if not entities[i].valid then
            table.remove(entities, i)
        end
    end
end

---@param collector_unit_numbers table<number, boolean>
---@param entries table<number, any>
local function prune_collector_entries(collector_unit_numbers, entries)
    for unit_number in pairs(entries) do
        if not collector_unit_numbers[unit_number] then
            entries[unit_number] = nil
        end
    end
end

---@param jammer_lists table<number, LuaEntity[]>
local function prune_jammer_lists(jammer_lists)
    for _, jammers in pairs(jammer_lists) do
        prune_entities(jammers)
    end
end

local function prune()
    prune_entities(storage.castra.dataCollectors)
    prune_entities(storage.castra.combat_roboports)
    prune_entities(storage.castra.jammed_data_collectors)
    prune_entities(storage.castra.jammers)

    local collector_unit_numbers = {}
    for _, collector in ipairs(storage.castra.dataCollectors) do
        collector_unit_numbers[collector.unit_number] = true
    end
    prune_collector_entries(collector_unit_numbers, storage.castra.dataCollectorsPollution)
    prune_collector_entries(collector_unit_numbers, storage.castra.data_collectors_jammers)
    prune_collector_entries(collector_unit_numbers, storage.castra.capture_failures)

    local jammed_collector_unit_numbers = {}
    for _, collector in ipairs(storage.castra.jammed_data_collectors) do
        jammed_collector_unit_numbers[collector.unit_number] = true
    end
    prune_collector_entries(jammed_collector_unit_numbers, storage.castra.jammed_data_collectors_jammers)

    prune_jammer_lists(storage.castra.data_collectors_jammers)
    prune_jammer_lists(storage.castra.jammed_data_collectors_jammers)
end

return {
    ensure = ensure,
    prune = prune,
}
