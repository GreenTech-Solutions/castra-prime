local function castra_exists()
    return game.surfaces["castra"] ~= nil
end

local castra_storage = require("castra-storage")
local config = require("castra-config")

local power_pole_tiers = {
    "small-electric-pole",
    "medium-electric-pole",
    "big-electric-pole",
    "substation"
}

local wall_tiers = { "stone-wall", "carbon-fiber-wall" }

local combat_robot_tiers = {
    "defender-capsule",
    "distractor-capsule",
    "destroyer-capsule"
}

local get_banned_technologies

-- Built from prototypes only, so it is the same for every player and never goes into storage
---@type { name: string, items: string[] }[]?
local recipe_items

---@return { name: string, items: string[] }[]
local function get_recipe_items()
    if recipe_items then
        return recipe_items
    end

    recipe_items = {}
    for name, recipe in pairs(prototypes.recipe) do
        if not recipe.hidden and not config.contains_value(recipe.categories, "recycling") then
            local items = {}
            for _, product in pairs(recipe.products) do
                if product.name then
                    table.insert(items, product.name)
                end
            end
            if #items > 0 then
                table.insert(recipe_items, { name = name, items = items })
            end
        end
    end
    return recipe_items
end

local function update_item_cache()
    storage.castra.enemy_items = {}
    local enemy_recipes = game.forces["enemy"].recipes
    for _, entry in pairs(get_recipe_items()) do
        local recipe = enemy_recipes[entry.name]
        if recipe and recipe.enabled then
            for _, item in pairs(entry.items) do
                storage.castra.enemy_items[item] = true
            end
        end
    end

    -- Another recipe can give the item of a banned one, such as tank-nickel. Only the item named like the recipe
    -- goes, and it stays while another technology keeps that recipe enabled
    for name in pairs(get_banned_technologies()) do
        local technology = prototypes.technology[name]
        for _, effect in pairs(technology and technology.effects or {}) do
            if effect.type == "unlock-recipe" then
                local recipe = enemy_recipes[effect.recipe]
                if recipe and not recipe.enabled then
                    storage.castra.enemy_items[effect.recipe] = nil
                end
            end
        end
    end
end

---@param item_name string
---@return boolean
local function is_item_available(item_name)
    return storage.castra.enemy_items and storage.castra.enemy_items[item_name] or false
end

local function does_module_exist(module_type, tier)
    if tier == 1 then
        -- Special case for tier 1 modules, which are not named with a number,
        -- but just in case, also check in the numbered version exists
        return prototypes.item[module_type] ~= nil or prototypes.item[module_type .. "-1"] ~= nil
    end

    return prototypes.item[module_type .. "-" .. tier] ~= nil
end

local function get_highest_module_tier(module_type)
    -- Increment a number until the module does not exist as an item
    local i = 1
    while does_module_exist(module_type, i) do
        i = i + 1
    end
    return i - 1
end

-- List order defines tier: get_best_tier() walks forward and returns the last match,
-- so items must be ordered weakest → strongest. Reordering silently breaks tier caps
-- (e.g. the disable-enemy-nukes setting relies on atomic-bomb and hydrogen-bomb being last).
local default_sorted_ammo_types = {
    bullet = {"firearm-magazine", "piercing-rounds-magazine", "uranium-rounds-magazine", "plutonium-rounds-magazine"},
    rocket = {"rocket", "explosive-rocket", "atomic-bomb", "hydrogen-bomb"},
    railgun = {"railgun-ammo" },
    artillery_shell = {"artillery-shell", "cerys-neutron-bomb", "maraxsis-fat-man" },
}

local function get_sorted_ammo_types(category)
    local overrides = storage.castra
        and storage.castra.compatibility
        and storage.castra.compatibility.sorted_ammo_types
    local override = overrides and overrides[category]

    if override and #override == 0 then
        return override
    end

    -- An override stays in the save after its items are gone, then the default list applies again
    for _, item in ipairs(override or {}) do
        if prototypes.item[item] then
            return override
        end
    end
    return default_sorted_ammo_types[category]
end

local function set_sorted_ammo_types(category, ammo_list)
    storage.castra.compatibility = storage.castra.compatibility or {}
    storage.castra.compatibility.sorted_ammo_types = storage.castra.compatibility.sorted_ammo_types or {}

    storage.castra.compatibility.sorted_ammo_types[category] = ammo_list

    return true
end

-- Returns the highest tier of a module type the enemy has researched
local function get_module_tier(module_type)
    local tier = 0
    for i = 1, get_highest_module_tier(module_type) do
        if (i == 1 and is_item_available(module_type)) or
           is_item_available(module_type .. "-" .. i) then
            tier = i
        end
    end
    return tier
end

-- Returns the highest tier item from an ordered list that the enemy has researched
local function get_best_tier(tier_list)
    local best = nil
    for _, item in ipairs(tier_list) do
        if is_item_available(item) then
            best = item
        end
    end
    return best
end

-- Returns true if the enemy has researched any item that places an entity of the given type
local function has_any_entity_type(entity_type)
    for item_name, _ in pairs(storage.castra.enemy_items) do
        local entity = prototypes.entity[item_name]
        if entity and entity.type == entity_type then
            return true
        end
    end
    return false
end
-- Configuration table defining what the enemy can research and use.
-- Each entry: { key, check_fn, disabled_setting }
-- key: storage key (snake_case)
-- check_fn: function returning true if enemy has access
-- disabled_setting: optional startup setting name that blocks this
local enemy_capabilities = {
    -- Modules
    { key = "speed_module_tier",        check_fn = function() return get_module_tier("speed-module") end },
    { key = "productivity_module_tier", check_fn = function() return get_module_tier("productivity-module") end },
    { key = "quality_module_tier",      check_fn = function() return get_module_tier("quality-module") end },

    -- Power
    { key = "best_power_pole", check_fn = function() return get_best_tier(power_pole_tiers) end },

    -- Walls
    { key = "wall_tier", check_fn = function() return get_best_tier(wall_tiers) end },

    -- Ammo
    { key = "ammo_tier",      check_fn = function() return get_best_tier(get_sorted_ammo_types("bullet")) end },
    { key = "rocket_tier",    check_fn = function() return get_best_tier(get_sorted_ammo_types("rocket")) end },
    { key = "railgun_tier",   check_fn = function() return get_best_tier(get_sorted_ammo_types("railgun")) end },
    { key = "artillery_tier", check_fn = function() return get_best_tier(get_sorted_ammo_types("artillery_shell")) end },

    -- Combat robots
    { key = "combat_robot", check_fn = function() return get_best_tier(combat_robot_tiers) end },

    -- Simple entity flags
    { key = "gun_turret",        check_fn = function() return is_item_available("gun-turret") end },
    { key = "laser_turret",      check_fn = function() return is_item_available("laser-turret") end },
    { key = "flamethrower_turret", check_fn = function() return is_item_available("flamethrower-turret") end },
    { key = "rocket_turret",     check_fn = function() return is_item_available("rocket-turret") end },
    { key = "railgun_turret",    check_fn = function() return is_item_available("railgun-turret") end },
    { key = "solar_panel",       check_fn = function() return is_item_available("solar-panel") end },
    { key = "repair_pack",       check_fn = function() return is_item_available("repair-pack") end },
    { key = "roboport",          check_fn = function() return is_item_available("roboport") end },
    { key = "construction_robot", check_fn = function() return is_item_available("construction-robot") end },
    { key = "tank",              check_fn = function() return is_item_available("tank") end },
    { key = "spidertron",        check_fn = function() return is_item_available("spidertron") end },
    { key = "tesla_turret",      check_fn = function() return is_item_available("tesla-turret") end },
    { key = "combat_roboport",   check_fn = function() return is_item_available("combat-roboport") end },
    { key = "big_electric_pole", check_fn = function() return is_item_available("big-electric-pole") end },

    -- Settings-gated entries
    { key = "artillery_turret", check_fn = function() return is_item_available("artillery-turret") end,
      disabled_setting = "castra-prime-disable-artillery", tech_name = "artillery" },
    { key = "land_mine",        check_fn = function() return has_any_entity_type("land-mine") end,
      disabled_setting = "castra-prime-disable-land-mines", tech_name = "land-mine" },
}

-- The enemy always gets these and everything they require, whatever the settings block
local function get_protected_technologies()
    local protected = {}

    ---@param name string
    local function protect(name)
        local technology = prototypes.technology[name]
        if not technology or protected[name] then
            return
        end
        protected[name] = true
        for prerequisite_name in pairs(technology.prerequisites) do
            protect(prerequisite_name)
        end
    end

    protect("gun-turret")
    protect("stone-wall")
    return protected
end

local function read_banned_list()
    local protected = get_protected_technologies()
    local banned = {}
    local unknown_names = {}
    local protected_names = {}
    local seen = {}

    for part in string.gmatch(settings.global["castra-prime-banned-technologies"].value, "[^,]+") do
        local name = string.match(part, "^%s*(.-)%s*$")
        if name ~= "" and not seen[name] then
            seen[name] = true
            if not prototypes.technology[name] then
                table.insert(unknown_names, name)
            elseif protected[name] then
                table.insert(protected_names, name)
            else
                banned[name] = true
            end
        end
    end

    return banned, unknown_names, protected_names
end

function get_banned_technologies()
    local banned = read_banned_list()
    local protected = get_protected_technologies()

    for _, capability in ipairs(enemy_capabilities) do
        local setting = capability.disabled_setting and settings.startup[capability.disabled_setting]
        if setting and setting.value and capability.tech_name and not protected[capability.tech_name] then
            banned[capability.tech_name] = true
        end
    end

    return banned
end

---@param name string
local function is_technology_banned(name)
    return get_banned_technologies()[name] == true
end

---@param technology LuaTechnology?
---@param banned table<string, boolean>
---@return boolean
local function is_blocked_by_ban(technology, banned)
    if not technology then
        return false
    end
    if banned[technology.name] then
        return true
    end
    for prerequisite_name in pairs(technology.prerequisites) do
        if banned[prerequisite_name] then
            return true
        end
    end
    return false
end

local function apply_technology_bans()
    local enemy_force = game.forces["enemy"]
    local banned = get_banned_technologies()

    for name in pairs(storage.castra.banned_technologies) do
        if not banned[name] then
            storage.castra.banned_technologies[name] = nil
            local tech = enemy_force.technologies[name]
            if tech then
                tech.enabled = true
            end
        end
    end

    while enemy_force.current_research and is_blocked_by_ban(enemy_force.current_research, banned) do
        enemy_force.cancel_current_research()
    end

    if storage.castra.trigger_research
        and is_blocked_by_ban(enemy_force.technologies[storage.castra.trigger_research], banned) then
        storage.castra.trigger_research = nil
    end

    for name in pairs(banned) do
        local tech = enemy_force.technologies[name]
        if tech then
            -- A technology that another mod has disabled stays unrecorded, so lifting the ban does not enable it
            if tech.enabled then
                storage.castra.banned_technologies[name] = true
            end
            if tech.researched then
                tech.researched = false
            end
            if tech.level > tech.prototype.level then
                tech.level = tech.prototype.level
            end
            tech.saved_progress = 0
            -- Stays last, because writing the level enables the technology
            tech.enabled = false
        end
    end
end

local function update_castra_enemy_data()
    castra_storage.ensure()
    local enemy_storage = {}

    apply_technology_bans()
    update_item_cache()

    for _, capability in ipairs(enemy_capabilities) do
        local disabled = capability.disabled_setting and
                        settings.startup[capability.disabled_setting] and
                        settings.startup[capability.disabled_setting].value
        -- BELT AND SUSPENDERS: placement is also blocked in base-generator/base-upgrades via this cache value.
        -- Primary block is the tech ban applied above.
        -- Note: cannot use "disabled and false or check_fn()" here — Lua's ternary idiom breaks when the truthy branch is `false`.
        if disabled then
            enemy_storage[capability.key] = false
        else
            enemy_storage[capability.key] = capability.check_fn()
        end
    end

    -- Quality tier requires special handling (iterates prototypes, not items)
    enemy_storage.quality_tier = prototypes.quality["normal"]
    for _, quality in pairs(prototypes.quality) do
        if quality and not quality.hidden and
           game.forces["enemy"].is_quality_unlocked(quality) and
           quality.level > enemy_storage.quality_tier.level then
            enemy_storage.quality_tier = quality
        end
    end

    storage.castra.enemy = enemy_storage
    storage.castra.enemy_data_outdated = nil
end

local function mark_enemy_data_outdated()
    if storage.castra and storage.castra.enemy then
        storage.castra.enemy_data_outdated = true
    end
end

-- Enables banned technologies too, on purpose: the next update_castra_enemy_data() records them and disables them again,
-- so lifting the ban later brings them back
local function restore_enemy_technologies()
    for _, capability in ipairs(enemy_capabilities) do
        if capability.disabled_setting and capability.tech_name then
            local setting = settings.startup[capability.disabled_setting]
            local tech = game.forces["enemy"].technologies[capability.tech_name]
            if setting and not setting.value and tech and not tech.enabled and tech.prototype.enabled then
                tech.enabled = true
            end
        end
    end
end

local function build_cache_if_needed()
    if not storage.castra or not storage.castra.enemy or not storage.castra.enemy_items or storage.castra.enemy_data_outdated then
        update_castra_enemy_data()
    end
end

local function build_pollution_cache()
    castra_storage.ensure()
    if not castra_exists() then
        return
    end

    if #storage.castra.dataCollectors == 0 then
        return
    end
    storage.castra.pollution_iterator = storage.castra.pollution_iterator or 0

    storage.castra.pollution_iterator = storage.castra.pollution_iterator + 1
    if storage.castra.pollution_iterator > #storage.castra.dataCollectors then
        storage.castra.pollution_iterator = 1
    end
    ---@type LuaEntity
    local dataCollector = storage.castra.dataCollectors[storage.castra.pollution_iterator]
    if dataCollector.valid then
        local pollution = 0
        -- Get 3x3 chunk pollution sum
        for x = -1, 1 do
            for y = -1, 1 do
                pollution = pollution + dataCollector.surface.get_pollution { x = dataCollector.position.x + x * 32, y = dataCollector.position.y + y * 32 }
            end
        end
        -- Update pollution in storage
        storage.castra.dataCollectorsPollution[dataCollector.unit_number] = pollution
    end
end

---@param item_name string
---@return boolean
local function has_castra_researched_item(item_name)
    build_cache_if_needed()
    return is_item_available(item_name)
end

return {
    get_recipe_items = get_recipe_items,
    update_castra_enemy_data = update_castra_enemy_data,
    restore_enemy_technologies = restore_enemy_technologies,
    has_castra_researched_item = has_castra_researched_item,
    build_cache_if_needed = build_cache_if_needed,
    mark_enemy_data_outdated = mark_enemy_data_outdated,
    castra_exists = castra_exists,
    build_pollution_cache = build_pollution_cache,

    set_sorted_ammo_types = set_sorted_ammo_types,
    get_sorted_ammo_types = get_sorted_ammo_types,

    read_banned_list = read_banned_list,
    is_technology_banned = is_technology_banned,
}
