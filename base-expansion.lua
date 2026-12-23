-- Tracks map-generated collectors and controls the number and placement of added enemy bases.

local config = require("castra-config")
local base_gen = require("base-generator")

local function init_counters()
    local surface = game.surfaces["castra"]
    if storage.castra.map_collectors == nil then
        if surface then
            local enemy_collectors = surface.count_entities_filtered { name = "data-collector", force = "enemy" }
            local jammed_collectors = surface.count_entities_filtered { name = "jammed-data-collector", force = "player" }
            storage.castra.map_collectors = enemy_collectors + jammed_collectors
        else
            storage.castra.map_collectors = 0
        end
    end
    storage.castra.added_collectors = storage.castra.added_collectors or 0
end

local function count_map_collector()
    if storage.castra.map_collectors ~= nil then
        storage.castra.map_collectors = storage.castra.map_collectors + 1
    end
end

---@param surface LuaSurface
local function can_add_base(surface)
    return not surface.peaceful_mode
        and storage.castra.added_collectors + 1 <= math.floor(config.NEW_BASE_SHARE * storage.castra.map_collectors)
end

---@param surface LuaSurface
---@param position MapPosition
local function is_position_allowed(surface, position)
    if not surface.is_chunk_generated({
        x = math.floor(position.x / 32),
        y = math.floor(position.y / 32)
    }) then
        return false
    end

    if base_gen.has_player_presence(surface, position, config.NEW_BASE_PLAYER_DISTANCE) then
        return false
    end

    local neighbors = surface.find_entities_filtered {
        name = config.COLLECTOR_NAMES,
        position = position,
        radius = config.NEW_BASE_DENSITY_RADIUS
    }
    if #neighbors >= config.NEW_BASE_DENSITY_LIMIT then
        return false
    end

    for _, neighbor in ipairs(neighbors) do
        if neighbor.valid and surface.count_entities_filtered {
            name = config.COLLECTOR_NAMES,
            position = neighbor.position,
            radius = config.NEW_BASE_DENSITY_RADIUS
        } >= config.NEW_BASE_DENSITY_LIMIT then
            return false
        end
    end

    return true
end

---@param position MapPosition
local function add_base(position)
    local area = {
        left_top = { x = position.x - config.BASE_PLACE_RADIUS, y = position.y - config.BASE_PLACE_RADIUS },
        right_bottom = { x = position.x + config.BASE_PLACE_RADIUS, y = position.y + config.BASE_PLACE_RADIUS }
    }
    local collector = base_gen.create_enemy_base(area, position)
    if collector then
        storage.castra.added_collectors = storage.castra.added_collectors + 1
    end
    return collector
end

---@param tank LuaEntity
local function try_tank_base(tank)
    local surface = tank.surface
    if not can_add_base(surface) then
        return nil
    end

    if surface.count_entities_filtered {
        name = config.COLLECTOR_NAMES,
        position = tank.position,
        radius = 32
    } > 0 then
        return nil
    end

    local position = surface.find_non_colliding_position("data-collector", {
        x = math.floor(tank.position.x) + math.random(-15, 15),
        y = math.floor(tank.position.y) + math.random(-15, 15)
    }, 16, 1)
    if not position or not is_position_allowed(surface, position) then
        return nil
    end

    return add_base(position)
end

return {
    init_counters = init_counters,
    count_map_collector = count_map_collector,
    can_add_base = can_add_base,
    is_position_allowed = is_position_allowed,
    add_base = add_base,
    try_tank_base = try_tank_base
}
