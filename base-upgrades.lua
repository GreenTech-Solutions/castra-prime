-- Handles incremental upgrades to existing enemy bases on Castra.
-- Entry point: randomly_upgrade_base() in control.lua, once per minute, picks one random
-- data collector and one randomly selected upgrade function and applies it.
-- fill_turrets and fill_roboports are always called afterwards to restock the base.
--
-- Placement functions share a common pattern: check density cap, then place.
-- Research gating is handled upstream in get_available_upgrades() (control.lua);
-- capability checks inside each function here are defensive guards.

local item_cache = require("castra-cache")
local base_gen = require("base-generator")
local config = require("castra-config")

local function get_search_area_size(data_collector, size)
    return {
        left_top = { x = data_collector.position.x - size, y = data_collector.position.y - size },
        right_bottom = { x = data_collector.position.x + size, y = data_collector.position.y + size }
    }
end

local function get_search_area(data_collector)
    return get_search_area_size(data_collector, config.BASE_PLACE_RADIUS)
end

local function find_missing_powered_entities(data_collector)
    local area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS)
    local entities = data_collector.surface.find_entities_filtered { area = area, force = "enemy" }
    local missing_powered_entities = {}
    for _, entity in pairs(entities) do
        if entity.valid and entity.electric_buffer_size and entity.electric_buffer_size > 0 and not entity.is_connected_to_electric_network() then
            table.insert(missing_powered_entities, entity)
        end
    end
    return missing_powered_entities
end

-- build_enemy_wall widens the area by 15 itself, a larger one would wall in the neighbouring bases.
local function add_walls(data_collector)
    -- Get 20x20 area around the collector
    local area = get_search_area(data_collector)
    -- If there are over 20 walls, don't add more
    if #data_collector.surface.find_entities_filtered { area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), type = "wall", force = "enemy" } > 20 then
        return
    end

    base_gen.build_enemy_wall(area, data_collector.position)
end

local hyphen_to_underscore = config.hyphen_to_underscore

local function add_turrets(data_collector)
    item_cache.build_cache_if_needed()
    -- Select a random turret type
    local turret_types = { table.unpack(config.TURRET_TYPES) }

    -- Remove any unresearched turrets
    for i = #turret_types, 1, -1 do
        if not storage.castra.enemy[hyphen_to_underscore(turret_types[i])] then
            table.remove(turret_types, i)
        end
    end

    if #turret_types == 0 then
        return
    end

    local turret_type = turret_types[math.random(1, #turret_types)]
    local present = data_collector.surface.count_entities_filtered {
        area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS),
        name = base_gen.get_enemy_variant(turret_type),
        force = "enemy"
    }
    if present >= config.MAX_TURRETS_PER_KIND then
        return
    end

    local powered = base_gen.place_turrets(data_collector.position, turret_type, config.MAX_TURRETS_PER_KIND - present)
    base_gen.place_power_poles(get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), powered)
end

local function fill_turrets(data_collector)
    local area = get_search_area_size(data_collector, config.TURRET_FILL_RADIUS)
    local turret_types = config.TURRET_TYPES
    for _, turret_type in pairs(turret_types) do
        for _, turret in pairs(data_collector.surface.find_entities_filtered { area = area, name = base_gen.get_enemy_variant(turret_type), force = "enemy" }) do
            if turret.valid then
                local inventory = turret.get_inventory(defines.inventory.turret_ammo)
                local slot = inventory and inventory[1]
                -- A turret accepts only the ammo and quality it already holds
                if slot and slot.valid_for_read then
                    if not base_gen.is_blocked_ammo(slot.name) then
                        turret.insert({ name = slot.name, count = base_gen.get_ammo_count(turret_type, slot.name), quality = slot.quality })
                    end
                elseif inventory then
                    local ammo = base_gen.get_corresponding_ammo(turret_type)
                    if ammo and ammo ~= "N_A" then
                        turret.insert({ name = ammo, count = base_gen.get_ammo_count(turret_type, ammo), quality = base_gen.select_random_quality() })
                    end
                end

                if turret_type == "flamethrower-turret" then
                    turret.insert_fluid({ name = "light-oil", amount = 1000 })
                end
            end
        end
    end
end

local function fill_roboports(data_collector)
    item_cache.build_cache_if_needed()
    -- Stock up on construction bots and repair packs if available
    local area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS)
    for _, roboport in pairs(data_collector.surface.find_entities_filtered { area = area, type = "roboport", force = "enemy" }) do
        if roboport.valid then
            if storage.castra.enemy.construction_robot then
                local construction_bots = roboport.get_item_count("construction-robot")
                if construction_bots < 25 then
                    roboport.insert({ name = "construction-robot", count = 25 - construction_bots })
                end
            end
            if storage.castra.enemy.repair_pack then
                local repair_packs = roboport.get_item_count("repair-pack")
                if repair_packs < 100 then
                    roboport.insert({ name = "repair-pack", count = 100 - repair_packs })
                end
            end
        end
    end
end

-- TODO: add_land_mines, add_solar, and add_roboport are structurally identical and could be
-- collapsed into a single add_entity(data_collector, entry) driven by a config table in
-- placeable_entities. Each entry holds: key, entity_type, cap (default 5), needs_power
-- (default false), and a place function. solar and roboport set needs_power = true to trigger
-- the place_power_poles call. See conversation history for drafted implementation.
local function add_land_mines(data_collector)
    item_cache.build_cache_if_needed()

    if not storage.castra.enemy.land_mine then
        return
    end

    -- Check if there are already land mines in the area
    if #data_collector.surface.find_entities_filtered { area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), type = "land-mine", force = "enemy" } > 5 then
        return
    end

    base_gen.place_land_mines(data_collector.position)
end

local function add_solar(data_collector)
    item_cache.build_cache_if_needed()

    if not storage.castra.enemy.solar_panel then
        return
    end

    -- Check if there are already solar panels in the area
    if #data_collector.surface.find_entities_filtered { area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), type = "solar-panel", force = "enemy" } > 5 then
        return
    end

    local area = get_search_area(data_collector)
    base_gen.place_solar(area)
    base_gen.place_power_poles(get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), find_missing_powered_entities(data_collector))
end

local function add_roboport(data_collector)
    item_cache.build_cache_if_needed()

    if not storage.castra.enemy.roboport then
        return
    end

    -- Check if there are already roboports in the area
    if #data_collector.surface.find_entities_filtered { area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), type = "roboport", force = "enemy" } > 5 then
        return
    end

    local area = get_search_area(data_collector)
    base_gen.place_roboport(area, data_collector.position)
    base_gen.place_power_poles(get_search_area_size(data_collector, config.BASE_CHECK_RADIUS), find_missing_powered_entities(data_collector))
end

local function containsValue(array, value)
    if not value then
        return false
    end

    for _, v in ipairs(array) do
        if v == value then
            return true
        end
    end
    return false
end

local function upgrade_quality(data_collector)
    item_cache.build_cache_if_needed()
    local random_quality = base_gen.select_random_quality()

    -- Find any enemy entities in 30x30 area
    local area = get_search_area_size(data_collector, config.BASE_CHECK_RADIUS)
    local entities = data_collector.surface.find_entities_filtered { area = area, force = "enemy" }

    local valid_entities = {"gun-turret", base_gen.get_enemy_variant("laser-turret"), "rocket-turret", base_gen.get_enemy_variant("railgun-turret"),
        base_gen.get_enemy_variant("tesla-turret"), "combat-roboport", base_gen.get_enemy_variant("flamethrower-turret"), "artillery-turret", "roboport", "solar-panel",
        "castra-enemy-roboport", "castra-enemy-solar-panel",
        "accumulator", "land-mine", "data-collector", "stone-wall", "carbon-fiber-wall" }

    for _, entity in pairs(entities) do
        -- Skip if a ghost or invalid
        if not entity.valid or entity.name == "entity-ghost" then
            goto continue
        end

        -- Skip if not a valid entity
        if not containsValue(valid_entities, entity.name) then
            goto continue
        end

        if entity.quality and entity.quality.level < random_quality.level then
            local entity_name = entity.name
            local surface = entity.surface
            local position = entity.position
            local direction = entity.direction
            local orientation = entity.orientation
            -- Fast replace keeps the contents and is the only way to replace a wall in place. It raises no destroy event,
            -- and storage tracks data collectors and combat roboports by entity, so those two are replaced by hand
            local replacement = surface.create_entity {
                name = entity_name,
                position = position,
                force = "enemy",
                quality = random_quality,
                raise_built = true,
                direction = direction,
                orientation = orientation,
                spill = false,
                fast_replace = entity_name ~= "data-collector" and entity_name ~= "combat-roboport"
            }
            if not replacement or not replacement.valid then
                goto continue
            end

            if entity_name == base_gen.get_enemy_variant("flamethrower-turret") then
                replacement.insert_fluid { name = "light-oil", amount = 1000 }
            end

            if entity.valid and (entity_name == "combat-roboport" or entity_name == "data-collector") then
                if entity_name == "combat-roboport" then
                    local old_inventory = entity.get_inventory(defines.inventory.chest)
                    local new_inventory = replacement.get_inventory(defines.inventory.chest)
                    if old_inventory and new_inventory and old_inventory[1].valid_for_read then
                        new_inventory[1].transfer_stack(old_inventory[1])
                    end
                elseif entity_name == "data-collector" then
                    storage.castra = storage.castra or {}
                    storage.castra.dataCollectorsPollution = storage.castra.dataCollectorsPollution or {}
                    storage.castra.dataCollectorsPollution[replacement.unit_number] = storage.castra.dataCollectorsPollution[entity.unit_number]
                end

                -- raise_destroy fires script_raised_destroy so the storage cleanup handler
                -- removes the stale reference from storage.castra.dataCollectors
                entity.destroy({ raise_destroy = true })
            end
        end
        ::continue::
    end
end

-- A turret is in excess when no data collector has it among its closest MAX_TURRETS_PER_KIND of that kind, so
-- bases that share ground keep their own turrets and the result does not depend on the order of the collectors
local function find_excess_turrets()
    local found = {}
    local found_unit_numbers = {}
    local kept = {}
    local data_collectors = (storage.castra and storage.castra.dataCollectors) or {}

    for _, data_collector in ipairs(data_collectors) do
        if data_collector.valid and data_collector.force.name == "enemy" then
            local collector_position = data_collector.position
            local area = get_search_area_size({ position = collector_position }, config.BASE_CHECK_RADIUS)
            for _, turret_type in ipairs(config.TURRET_TYPES) do
                local turrets = data_collector.surface.find_entities_filtered {
                    area = area,
                    name = base_gen.get_enemy_variant(turret_type),
                    force = "enemy"
                }
                local entries = {}
                for _, turret in ipairs(turrets) do
                    if turret.valid then
                        local unit_number = turret.unit_number
                        local x = turret.position.x - collector_position.x
                        local y = turret.position.y - collector_position.y
                        table.insert(entries, { entity = turret, unit_number = unit_number, distance = x * x + y * y })
                        if not found_unit_numbers[unit_number] then
                            found_unit_numbers[unit_number] = true
                            table.insert(found, turret)
                        end
                    end
                end
                if #entries > config.MAX_TURRETS_PER_KIND then
                    table.sort(entries, function(first, second)
                        if first.distance == second.distance then
                            return first.unit_number < second.unit_number
                        end
                        return first.distance < second.distance
                    end)
                end
                for index = 1, math.min(config.MAX_TURRETS_PER_KIND, #entries) do
                    kept[entries[index].unit_number] = true
                end
            end
        end
    end

    local excess_turrets = {}
    for _, turret in ipairs(found) do
        if not kept[turret.unit_number] then
            table.insert(excess_turrets, turret)
        end
    end
    return excess_turrets
end

return {
    add_walls = add_walls,
    add_turrets = add_turrets,
    fill_turrets = fill_turrets,
    fill_roboports = fill_roboports,
    add_land_mines = add_land_mines,
    add_solar = add_solar,
    add_roboport = add_roboport,
    upgrade_quality = upgrade_quality,
    find_excess_turrets = find_excess_turrets
}
