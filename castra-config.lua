-- Shared constants and data tables used across base-generator.lua and base-upgrades.lua.

local function hyphen_to_underscore(str)
    return string.gsub(str, "-", "_")
end

---@param array any[]?
---@param value any
---@return boolean
local function contains_value(array, value)
    if not array or not value then
        return false
    end

    for _, item in ipairs(array) do
        if item == value then
            return true
        end
    end
    return false
end

return {
    hyphen_to_underscore = hyphen_to_underscore,
    contains_value = contains_value,
    -- Radius used when checking whether an entity type is already present near a data collector
    BASE_CHECK_RADIUS = 30,
    -- Radius used when placing new entities near a data collector
    BASE_PLACE_RADIUS = 10,
    -- Radius used when filling turrets with ammo
    TURRET_FILL_RADIUS = 20,
    -- Most turrets of one kind within BASE_CHECK_RADIUS of a data collector that upgrades add up to
    MAX_TURRETS_PER_KIND = 6,
    -- Random spots tried for the pole that a base's solar panels stand around
    SOLAR_POLE_TRIES = 5,
    -- Maximum share of map-generated collectors that can be added as new bases
    NEW_BASE_SHARE = 0.3,
    CITY_MIN_EVOLUTION = 0.4,
    CITY_CHANCE = 1 / 3,
    CITY_MIN_DISTANCE = 24,
    CITY_MAX_DISTANCE = 28,
    CITY_POSITION_TRIES = 8,
    -- Minimum distance from player buildings and ghosts to a new base center, so its turrets can't reach them at once
    NEW_BASE_PLAYER_DISTANCE = 56,
    -- Minimum distance from player buildings to mines in a new base
    NEW_BASE_MINE_PLAYER_DISTANCE = 10,
    -- Extra search margin for walls in a new base
    NEW_BASE_WALL_MARGIN = 2,
    -- Radius used to check collector density around a new base
    NEW_BASE_DENSITY_RADIUS = 60,
    -- Maximum number of collectors within NEW_BASE_DENSITY_RADIUS
    NEW_BASE_DENSITY_LIMIT = 3,
    -- Collector names included in new-base density and spacing checks
    COLLECTOR_NAMES = { "data-collector", "jammed-data-collector", "player-jammed-data-collector" },

    -- All turret types that can appear in enemy bases, in canonical order.
    -- Used for placement (base-generator.lua) and ammo-filling (base-upgrades.lua).
    -- Each file applies its own research/ammo filtering on top of this list.
    TURRET_TYPES = {
        "gun-turret",
        "laser-turret",
        "rocket-turret",
        "railgun-turret",
        "tesla-turret",
        "combat-roboport",
        "flamethrower-turret",
        "artillery-turret",
    },
}
