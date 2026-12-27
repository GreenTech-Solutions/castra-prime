-- data-final-fixes.lua

-- Recycling recipes are auto-generated before our data-updates.lua ingredient changes take
-- effect, so we patch them here after everything else has run.

if mods["modules-t4"] then
    local speed_module_recycling = data.raw["recipe"]["speed-module-4-recycling"]
    if speed_module_recycling and speed_module_recycling.results then
        for _, result in ipairs(speed_module_recycling.results) do
            if result.name == "tungsten-carbide" then
                result.name = "millerite"
            end
        end
    end
end

-- A mod that rebuilds all recycling recipes in data-final-fixes, like Krastorio 2, has already picked the battery up
---@param recipe_name string
---@param amount integer
local function return_lithium_batteries(recipe_name, amount)
    local recipe = data.raw["recipe"][recipe_name]
    if not recipe or not recipe.results then
        return
    end
    for _, result in ipairs(recipe.results) do
        if result.name == "lithium-battery" then
            return
        end
    end
    table.insert(recipe.results, { type = "item", name = "lithium-battery", amount = amount })
end

-- railgun and railgun-turret: we added lithium-battery when gates-progression is ON
if settings.startup["castra-prime-gates-progression"].value then
    -- battery-mk3-equipment: we replaced supercapacitor with lithium-battery in the recipe when gates-progression is ON
    local battery_recycling = data.raw["recipe"]["battery-mk3-equipment-recycling"]
    if battery_recycling and battery_recycling.results then
        for _, result in ipairs(battery_recycling.results) do
            if result.name == "supercapacitor" then
                result.name = "lithium-battery"
                break
            end
        end
    end

    return_lithium_batteries("railgun-recycling", 1) -- 25% of 5
    return_lithium_batteries("railgun-turret-recycling", 5) -- 25% of 20
end

if settings.startup["castra-prime-extend-data-spoilage"].value then
    data.raw["item"]["castra-data"].spoil_ticks = 5 * 60 * 60
end

if settings.startup["castra-prime-forge-glow"].value then
    local forge = data.raw["assembling-machine"]["forge"]
    if forge then
        table.insert(forge.graphics_set.animation.layers, {
            priority = "high",
            width = 400,
            height = 480,
            animation_speed = 0.3,
            scale = 0.5,
            filename = "__castra-prime-assets__/graphics/atom-forge/atom-forge-hr-emission-1.png",
            frame_count = 64,
            line_length = 8,
            shift = { 0, -0.5 },
            draw_as_glow = true,
            blend_mode = "additive"
        })
    end
end

if settings.startup["castra-prime-buffed-forge"].value then
    local forge = data.raw["assembling-machine"]["forge"]
    if forge then
        forge.crafting_speed = 3.0
        forge.effect_receiver = { base_effect = { productivity = 0.5 } }
        forge.energy_usage = "2.5MW"
    end
end

if settings.startup["castra-prime-buff-equipment"].value then
    local battery = data.raw["battery-equipment"]["battery-mk3-equipment"]
    if battery then
        battery.energy_source.buffer_capacity = "300MJ"
    end

    local shield = data.raw["energy-shield-equipment"]["energy-shield-mk3-equipment"]
    if shield then
        shield.max_shield_value = 450
        shield.energy_source.input_flow_limit = "300kW"
        shield.energy_per_shield = "16667J"
    end
end

local base_nerf_rate = 0.5
if settings.startup["castra-prime-nerf-enemy-bases"].value then
    local dc = data.raw["unit-spawner"]["data-collector"]
    if dc then
        dc.max_health = dc.max_health * base_nerf_rate
        dc.healing_per_tick = dc.healing_per_tick * base_nerf_rate

        for _, resistance in ipairs(dc.resistances) do
            if resistance.type == "physical" or
               resistance.type == "explosion" or
               resistance.type == "laser" then
                if resistance.decrease then
                    resistance.decrease = resistance.decrease * base_nerf_rate
                end
                if resistance.percent then
                    resistance.percent = resistance.percent * base_nerf_rate
                end
            end
        end
    end
end

-- The numbers match get_jamming_range and get_combat_roboport_range in control.lua
---@param entity table?
---@param base integer
---@param per_level number
---@param tint data.Color
local function set_range_preview(entity, base, per_level, tint)
    if not entity then
        return
    end

    local quality_multipliers = {}
    for name, quality in pairs(data.raw.quality) do
        quality_multipliers[name] = math.floor(base + quality.level * per_level) / base
    end

    entity.radius_visualisation_specification = {
        distance = base,
        distance_quality_multiplier = quality_multipliers,
        draw_in_cursor = true,
        draw_on_selection = true,
        sprite = {
            filename = "__core__/graphics/white-square.png",
            width = 10,
            height = 10,
            priority = "extra-high-no-scale",
            tint = tint
        }
    }
end

set_range_preview(data.raw["radar"]["jammer-radar"], 30, 1.5, { 0.25, 0, 0.25, 0.35 })
set_range_preview(data.raw["container"]["combat-roboport"], 20, 1, { 0.2, 0, 0, 0.2 })
