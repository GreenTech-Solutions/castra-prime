local item_cache = require("castra-cache")
local base_gen = require("base-generator")
local base_upgrades = require("base-upgrades")
local migrated_storage = require("migrated_storage")

local function take_original_storage()
    local old = migrated_storage.take({ "castra" })
    if type(old) == "table" then
        migrated_storage.adopt(old)
    end
end

script.on_init(function()
    take_original_storage()
end)

remote.add_interface("castra-prime", {
    set_enemy_ammo_types = function(category, ammo_list)
        if type(category) ~= "string" then
            return false
        end

        if type(ammo_list) ~= "table" then
            return false
        end

        item_cache.set_sorted_ammo_types(category, ammo_list)
        item_cache.update_castra_enemy_data()

        return true
    end
})

-- **Research Speed Explanation, by Claude**
-- TODO verify
-- Calculates the enemy research speed in research units per minute.
-- Formula builds multiplicatively from a base rate, modified by several factors:
--
-- Base rate: evolution_factor * 90
--   At 100% evolution, enemies research at 90 units/minute before modifiers.
--   At 0% evolution, the floor of 5 units/minute applies instead.
--
-- Multiplied by:
--   (1 + laboratory_speed_modifier)      -- from enemy lab speed research
--   (1 + laboratory_productivity_bonus)  -- from enemy lab productivity research
--   (1 + 2^(speed_tier-1) * 0.05)       -- speed module tier: T1=5%, T2=10%, T3=20%
--   (1 + 2^(speed_tier-1) * 0.02)       -- productivity module tier bonus
--                                        -- NOTE: bug in original code uses speed_tier
--                                        -- instead of productivity_tier here
--   (1 + quality_level * 0.08)          -- quality tier: each level adds 8%
--
-- Divided by:
--   (log2(ingredient_count) + 1)        -- complexity penalty: more science packs = slower
--
-- Minimum: 5 units/minute regardless of evolution
--
-- Example: at 50% evolution, no modules, normal quality:
--   0.5 * 90 = 45 units/minute (before lab modifiers)

-- Event: on_chunk_generated
script.on_event(defines.events.on_chunk_generated, function(event)
    local surface = event.surface
    if surface.name == "castra" then
        -- Create an enemy base if there are any ores in the chunk
        local resources = surface.find_entities_filtered { type = "resource", area = event.area }
        local distance_from_center = math.sqrt(event.area.left_top.x ^ 2 + event.area.left_top.y ^ 2)
        if (#resources > 0 or math.random() < 0.04 * math.log(distance_from_center / 40, 5)) and distance_from_center > 200 then
            base_gen.create_enemy_base(event.area)
        end

        -- Remove decorations on light-oil-ocean-deep tiles and nuclear-ground
        local invalidTiles = surface.find_tiles_filtered { area = event.area, name = "light-oil-ocean-deep" }
        for _, tile in pairs(surface.find_tiles_filtered { area = event.area, name = "nuclear-ground" }) do
            table.insert(invalidTiles, tile)
        end

        -- Select 3 random tiles and remove decorations around it in 16 radius
        if #invalidTiles > 0 then
            for i = 1, 3 do
                local randomTile = invalidTiles[math.random(1, #invalidTiles)]
                surface.destroy_decoratives { area = { { x = randomTile.position.x - 16, y = randomTile.position.y - 16 },
                    { x = randomTile.position.x + 16, y = randomTile.position.y + 16 } } }
            end
        end
    end
end)

function get_surrounding_pollution(data_collector)
    if not data_collector.valid then
        return 0
    end

    if not storage.castra or not storage.castra.dataCollectorsPollution then
        return 0
    end

    -- Get the pollution from storage
    local pollution = storage.castra.dataCollectorsPollution[data_collector.unit_number] or 0
    return pollution
end

function on_data_collector_item_spawned(event)
    local pollution = get_surrounding_pollution(event.spawner)
    -- 90% chance to skip and destroy the item if pollution is less than 50
    if pollution < 50 and math.random() < 0.9 then
        event.entity.destroy()
        return
    end

    local player_quality_tier = prototypes.quality["normal"]
    for _, quality in pairs(prototypes.quality) do
        if quality and not quality.hidden and game.forces["player"].is_quality_unlocked(quality) then
            if quality.level > player_quality_tier.level then
                player_quality_tier = quality
            end
        end
    end

    -- Pick the lowest between the spawner quality and the player quality
    local quality = nil
    if event.spawner.quality.level < player_quality_tier.level then
        quality = base_gen.select_random_quality_max(event.spawner.quality)
    else
        quality = base_gen.select_random_quality_max(player_quality_tier)
    end

    -- Spawn item on the ground with the suffix
    local item_name = string.gsub(event.entity.name, "data%-collector%-", "")
    local position = event.spawner.position
    local stack = { name = item_name, count = 1, quality = quality }
    local force = "player"
    local created = event.entity.surface.spill_item_stack { position = position,
        stack = stack, allow_belts = true, force = force, max_radius = 5, use_start_position_on_failure = false }
    if (not created or #created == 0) and item_name == "castra-data" then
        -- The other loot never spoils and can fill the ground around the collector for good
        created = event.entity.surface.spill_item_stack { position = position,
            stack = stack, allow_belts = false, force = force, max_radius = 10, use_start_position_on_failure = false }
    end
    if not created or #created == 0 then
        event.entity.destroy()
        return
    else
        -- Update player item statistics
        local stats = game.forces["player"].get_item_production_statistics("castra")
        local item_id = { name = item_name, quality = quality }
        stats.on_flow(item_id, 1)
    end

    -- Increase evolution by 0.0000015 / (evolution_factor * 2 + 1)
    local factor = 0.0000015 / (game.forces["enemy"].get_evolution_factor(event.entity.surface) * 2 + 1)
    event.entity.force.set_evolution_factor(game.forces["enemy"].get_evolution_factor(event.entity.surface) + factor,
        event.entity.surface)

    event.entity.destroy()
end

-- on_tick command to track all data-collector entities and keep in storage
local function on_tick_update_data_collectors(event)
    -- Update pollution storage every 10 ticks for the next data collector in the list
    if event.tick % 10 == 3 then
        item_cache.build_pollution_cache()
    end

    -- Check for any wandering tanks and give them a random command
    if event.tick % 2000 == 1277 then
        if not item_cache.castra_exists() then
            return
        end

        storage.castra = storage.castra or {}
        storage.castra.dataCollectors = storage.castra.dataCollectors or {}

        -- Prune destroyed collectors so the list never contains stale references
        for i = #storage.castra.dataCollectors, 1, -1 do
            if not storage.castra.dataCollectors[i].valid then
                table.remove(storage.castra.dataCollectors, i)
            end
        end

        if #storage.castra.dataCollectors == 0 then
            return
        end

        local surface = game.surfaces["castra"]
        local collector = storage.castra.dataCollectors[math.random(1, #storage.castra.dataCollectors)]

        local tanks = surface.find_entities_filtered { name = "castra-enemy-tank", area = { { collector.position.x - 100, collector.position.y - 100 }, { collector.position.x + 100, collector.position.y + 100 } } }
        for _, tank in pairs(tanks) do
            if tank.valid and tank.commandable and tank.commandable.command and tank.commandable.command.type == defines.command.wander then
                -- Give attack command to either a military target or any player entity, or full random
                if math.random() < 0.5 then
                    give_tank_random_command(tank, 0.97)
                elseif math.random() < 0.5 then
                    give_tank_random_command(tank, 1)
                else
                    give_tank_random_command(tank, nil)
                end
            end
        end
    end
end

local function find_nearby_data_collector(position, range)
    local dataCollectors = storage.castra.dataCollectors or {}
    for _, dataCollector in pairs(dataCollectors) do
        if dataCollector.valid and math.sqrt((dataCollector.position.x - position.x) ^ 2 + (dataCollector.position.y - position.y) ^ 2) < range then
            return dataCollector
        end
    end
    return nil
end

---@param surface LuaSurface
local function tank_distraction(surface)
    -- Distracted by any entity, tanks would shoot rails and belts on their way. by_enemy makes them attack on peaceful maps too
    if surface.peaceful_mode then
        return defines.distraction.by_damage
    end
    return defines.distraction.by_enemy
end

function give_tank_random_command(tank, selection)
    -- 80% to wander
    -- 5% to make a new base
    -- 10% to move to another data collector
    -- 4% to attack a player military entity nearby
    -- 1% to attack nearest player entity nearby

    if not tank.valid then
        return
    end

    local randSelection = selection or math.random()
    if randSelection < 0.80 then
        -- Wander
        tank.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(tank.surface), ticks_to_wait = math.random(600, 5000) }
        return
    elseif randSelection < 0.85 then
        -- Expansion
        -- Check if there are any nearby data collectors
        local dataCollector = find_nearby_data_collector(tank.position, 32)
        if not dataCollector then
            local area = { left_top = { x = tank.position.x - 15, y = tank.position.y - 15 }, right_bottom = { x = tank.position.x + 15, y = tank.position.y + 15 } }
            base_gen.create_enemy_base(area)
        end
        -- Wander again
        tank.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(tank.surface), ticks_to_wait = math.random(600, 5000) }
    elseif tank.surface.peaceful_mode then
        -- Peaceful mode: only wander. An order to go to a collector can fail, and a tank without an order attacks what is near
        tank.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(tank.surface), ticks_to_wait = math.random(600, 5000) }
        return
    elseif randSelection < 0.95 then
        -- Pick a random data collector to go to from storage
        if storage.castra and storage.castra.dataCollectors and #storage.castra.dataCollectors > 0 then
            local dataCollector = storage.castra.dataCollectors[math.random(1, #storage.castra.dataCollectors)]
            if dataCollector.valid then
                tank.commandable.set_command { type = defines.command.go_to_location, destination = dataCollector.position, distraction = tank_distraction(tank.surface) }
                return
            end
        end
    elseif randSelection < 0.99 then
        -- Find a player military entity nearby
        local playerForce = game.forces["player"]
        local entities = tank.surface.find_entities_filtered { force = playerForce, area = { { tank.position.x - 100, tank.position.y - 100 }, { tank.position.x + 100, tank.position.y + 100 } } }
        for _, entity in pairs(entities) do
            if entity.valid and entity.is_military_target then
                tank.commandable.set_command { type = defines.command.attack_area, destination = entity.position, radius = 8, distraction = tank_distraction(tank.surface) }
                return
            end
        end
    else
        -- Find the nearest player entity
        local closest = tank.surface.find_nearest_enemy { position = tank.position, force = tank.force, max_distance = 500 }
        if closest then
            tank.commandable.set_command { type = defines.command.attack_area, destination = closest.position, radius = 8, distraction = tank_distraction(tank.surface) }
            return
        end
    end

    -- Default to wander
    tank.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(tank.surface), ticks_to_wait = math.random(600, 5000) }
end

-- on_entity_spawned for deleting data-collector-<item> when it spawns and dropping its loot
script.on_event(defines.events.on_entity_spawned, function(event)
    -- check if name starts with data-collector-
    if string.find(event.entity.name, "data%-collector%-") then
        item_cache.build_cache_if_needed()
        on_data_collector_item_spawned(event)
        return
    end

    if event.entity.name == "castra-enemy-tank" and event.spawner.name == "data-collector" then
        -- If the tank is not yet unlocked, destroy it
        item_cache.build_cache_if_needed()
        if not storage.castra.enemy.tank then
            event.entity.destroy()
            return
        end
        give_tank_random_command(event.entity, nil)
    end
end)

-- Tanks are ordinary units, so the engine's enemy expansion takes them into settler groups, and a group that arrives
-- builds a vanilla base (biter spawners and worms) on Castra. Break such a group up before it builds and send its
-- units back to wandering, which the tank loop picks up again.
script.on_event(defines.events.on_build_base_arrived, function(event)
    local group = event.group
    if group and group.valid and group.is_unit_group then
        if group.surface.name ~= "castra" then
            return
        end
        local members = group.members
        group.destroy()
        for _, unit in pairs(members) do
            if unit.valid and unit.commandable then
                unit.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(unit.surface), ticks_to_wait = math.random(600, 5000) }
            end
        end
    elseif event.unit and event.unit.valid and event.unit.surface.name == "castra" and event.unit.commandable then
        event.unit.commandable.set_command { type = defines.command.wander, distraction = tank_distraction(event.unit.surface), ticks_to_wait = math.random(600, 5000) }
    end
end)

-- In case a base gets built all the same, remove it: Castra's own bases are only placed by script.
script.on_event(defines.events.on_biter_base_built, function(event)
    local entity = event.entity
    if entity and entity.valid and entity.surface.name == "castra" and entity.name ~= "data-collector" then
        entity.destroy()
    end
end)

local function get_castra_research_speed()
    item_cache.build_cache_if_needed()

    if not item_cache.castra_exists() then
        return 0
    end

    local evolution = game.forces["enemy"].get_evolution_factor("castra")
    -- 90/minute at 100% evolution
    local research_speed = evolution * 90

    -- Include lab research speed tech bonus and lab productivity
    research_speed = research_speed * (1 + game.forces["enemy"].laboratory_speed_modifier)
    research_speed = research_speed * (1 + game.forces["enemy"].laboratory_productivity_bonus)

    -- Include a bonus based on speed module tier: 1 = 5%, 2 = 10%, 3 = 20%
    if storage.castra.enemy.speed_module_tier then
        research_speed = research_speed * (1 + math.pow(2, storage.castra.enemy.speed_module_tier - 1) * 0.05)
    end

    -- Include a bonus based on productivity module tier: 1 = 2%, 2 = 4%, 3 = 8%
    if storage.castra.enemy.productivity_module_tier then
        research_speed = research_speed * (1 + math.pow(2, storage.castra.enemy.productivity_module_tier - 1) * 0.02)
    end

    -- Include bonus from quality
    if storage.castra.enemy.quality_tier then
        research_speed = research_speed * (1 + storage.castra.enemy.quality_tier.level * 0.08)
    end

    -- Factor in current research unit count
    -- #enemy_force.current_research.research_unit_ingredients
    if game.forces["enemy"].current_research then
        local current_research = game.forces["enemy"].current_research
        if current_research.research_unit_ingredients then
            research_speed = research_speed / (math.log(#current_research.research_unit_ingredients, 2) + 1)
        end
    end

    -- Minimum of 5
    if research_speed < 5 then
        research_speed = 5
    end

    -- Apply player-configured rate multiplier last
    research_speed = research_speed * settings.global["castra-prime-research-rate-multiplier"].value

    return research_speed
end

local function unlock_research_up_to(technology_name)
    local force = game.forces["enemy"]
    local tech = force.technologies[technology_name]
    if tech then
        tech.researched = true
        if tech.prerequisites then
            for _, prereq in pairs(tech.prerequisites) do
                unlock_research_up_to(prereq.name)
            end
        end
    end
end

---@param technology LuaTechnology
local function technology_tag(technology)
    return "[technology=" .. technology.name .. ",level=" .. technology.level .. "]"
end

--on_tick update enemy research progress based on the evolution on castra
local function update_castra_research_progress(event)
    if event.tick % 3600 == 2759 then
        storage.castra = storage.castra or {}
        if not item_cache.castra_exists() then
            return
        end

        local enemy_force = game.forces["enemy"]
        if storage.castra.trigger_research then
            local pending_tech = enemy_force.technologies[storage.castra.trigger_research]
            if not pending_tech or pending_tech.prototype.hidden then
                storage.castra.trigger_research = nil
            end
        end
        enemy_force.enable_research()
        local research_speed = get_castra_research_speed()
        -- Update Research progress based on the current research units count
        local current_research_units = 0
        if enemy_force.current_research then
            if enemy_force.current_research.prototype.research_trigger then
                current_research_units = 10
            else
                current_research_units = enemy_force.current_research.research_unit_count
            end
        end

        local completed_tech = false
        if current_research_units > 0 then
            local progress = enemy_force.research_progress * current_research_units + research_speed
            if progress / current_research_units >= 1 then
                if not settings.global["castra-prime-hide-research-msg"].value then
                    game.forces["player"].print { "castra-message.research-completed", technology_tag(enemy_force.current_research) }
                end
                    enemy_force.current_research.researched = true
                -- Infinite techs will not be cleared so we need to manually clear the progress
                if enemy_force.current_research then
                    enemy_force.research_progress = 0
                    enemy_force.current_research.saved_progress = 0
                    while enemy_force.current_research do
                        enemy_force.cancel_current_research()
                    end
                end
                item_cache.update_castra_enemy_data()
                completed_tech = true
            else
                enemy_force.research_progress = progress / current_research_units
            end
        end

        if enemy_force.current_research == nil or completed_tech then
            -- Unlock gun-turret and stone-wall if they exist and have not been unlocked
            if prototypes.technology["gun-turret"] and not enemy_force.technologies["gun-turret"].researched then
                unlock_research_up_to("gun-turret")
                item_cache.update_castra_enemy_data()
            end
            if prototypes.technology["stone-wall"] and not enemy_force.technologies["stone-wall"].researched then
                unlock_research_up_to("stone-wall")
                item_cache.update_castra_enemy_data()
            end

            -- Find any researches that have not been fully researched and have all prerequisites
            local valid = {}
            for _, research in pairs(enemy_force.technologies) do
                -- Other mods undo or drive their hidden technologies by script, so the enemy would research them forever
                if (not research.researched or research.level < research.prototype.max_level) and research.enabled
                    and not research.prototype.hidden then
                    local allPrereqs = true
                    for _, prereq in pairs(research.prerequisites) do
                        if not prereq.researched then
                            allPrereqs = false
                            break
                        end
                    end

                    -- Check that they have all the science packs
                    local allSciencePacks = true
                    for _, ingredient in pairs(research.research_unit_ingredients) do
                        if not item_cache.has_castra_researched_item(ingredient.name) then
                            allSciencePacks = false
                            break
                        end
                    end

                    if allPrereqs and allSciencePacks then
                        table.insert(valid, research)
                    end
                end
            end

            if #valid == 0 then
                return
            end

            -- Remove any that are 10x more expensive than the cheapest
            local cheapest = nil
            for _, research in pairs(valid) do
                if not cheapest or (research.research_unit_count and research.research_unit_count < cheapest.research_unit_count) then
                    cheapest = research
                end
            end
            if cheapest then
                for i = #valid, 1, -1 do
                    if valid[i].research_unit_count and valid[i].research_unit_count > cheapest.research_unit_count * 10 then
                        table.remove(valid, i)
                    end
                end
            end

            local nextResearch = nil
            if storage.castra.trigger_research then
                nextResearch = enemy_force.technologies[storage.castra.trigger_research]
            else
                -- Pick a random strategy
                -- 0-5 = lowest cost
                -- 6-20 = random
                -- 21 = highest cost
                local strategy = math.random(0, 21)
                if strategy >= 0 and strategy <= 5 then
                    table.sort(valid, function(a, b)
                        return a.research_unit_count < b.research_unit_count
                    end)
                    nextResearch = valid[1]
                elseif strategy >= 6 and strategy <= 20 then
                    nextResearch = valid[math.random(1, #valid)]
                elseif strategy == 21 then
                    table.sort(valid, function(a, b)
                        return a.research_unit_count > b.research_unit_count
                    end)
                    nextResearch = valid[1]
                end
            end

            if nextResearch == nil then
                return
            end

            if nextResearch.prototype.research_trigger then
                storage.castra.trigger_research = nextResearch.name
            end

            -- If it's a trigger research, it can't be queued, so update it's status now
            -- Skip if already completed a tech this tick
            if storage.castra.trigger_research and not completed_tech then
                local progress = nextResearch.saved_progress * 10 + research_speed
                if progress >= 10 then
                    if not settings.global["castra-prime-hide-research-msg"].value then
                        game.forces["player"].print { "castra-message.research-completed", technology_tag(nextResearch) }
                    end
                    nextResearch.researched = true
                    item_cache.update_castra_enemy_data()
                    storage.castra.trigger_research = nil
                else
                    nextResearch.saved_progress = progress / 10
                end
            else
                enemy_force.add_research(nextResearch)
                -- If the player has monitoring research has been completed, show the next one
                if game.forces["player"] and
                    game.forces["player"].technologies and
                    game.forces["player"].technologies["castra-enemy-research"] and
                    game.forces["player"].technologies["castra-enemy-research"].researched then
                    if not settings.global["castra-prime-hide-research-msg"].value then
                        game.forces["player"].print { "castra-message.research-started", technology_tag(nextResearch) }
                    end
                end
            end
        end
    end
end

local function get_jamming_range(quality)
    if not quality then
        return 30
    end
    return math.floor(30 + quality.level * 1.5)
end

local function get_combat_roboport_range(quality)
    if not quality then
        return 20
    end
    return 20 + quality.level
end

-- Every 5 seconds, for every combat roboport, check if there are any enemies nearby and spawn 5 combat robots
local function update_combat_roboports(event)
    if event.tick % 300 == 274 then
        storage.castra = storage.castra or {}
        storage.castra.combat_roboports = storage.castra.combat_roboports or {}

        -- Loop through all combat roboports
        for _, roboport in pairs(storage.castra.combat_roboports) do
            if not roboport.valid then
                goto continue
            end
            -- Get the opposite force
            local enemy_force = roboport.force.name == "enemy" and game.forces["player"] or game.forces["enemy"]

            -- Find any enemies within range
            local range = get_combat_roboport_range(roboport.quality)
            local enemies = roboport.surface.find_entities_filtered { force = enemy_force, area = { { roboport.position.x - range, roboport.position.y - range }, { roboport.position.x + range, roboport.position.y + range } }, is_military_target = true }
            if #enemies > 0 then
                -- Check inventory if it's a valid combat robot
                local combat_robot = nil
                local robot_quality = nil
                local inventory = roboport.get_inventory(defines.inventory.chest)
                if inventory and inventory[1] and inventory[1].valid and inventory[1].valid_for_read and inventory[1].name and
                    (inventory[1].name == "destroyer-capsule" or
                        inventory[1].name == "distractor-capsule" or
                        inventory[1].name == "defender-capsule") then
                    -- Remove the capsule part of the name
                    combat_robot = string.gsub(inventory[1].name, "-capsule", "")
                    robot_quality = inventory[1].quality
                end

                if combat_robot then
                    -- Spawn 5 + quality combat robots
                    for i = 1, 5 + roboport.quality.level do
                -- Randomize the position
                        local pos = {
                            x = roboport.position.x +
                                math.random(-2, 2),
                            y = roboport.position.y +
                                math.random(-2, 2)
                        }
                        local robot = roboport.surface.create_entity { name = combat_robot, position = pos, force = roboport.force, raise_built = true, quality = robot_quality }

                        if robot then
                            -- Pick a random enemy to be their "owner"
                            local enemy = enemies[math.random(1, #enemies)]
                            if enemy.valid then
                                robot.combat_robot_owner = enemy
                            else
                                robot.combat_robot_owner = roboport
                            end
                        end
                    end
                    -- Remove 1 combat robot from the inventory
                    inventory[1].count = inventory[1].count - 1
                end
            end

            ::continue::
        end
    end
end

local function add_jammer_to_data_collector(data_collector, jammer)
    if not data_collector or not jammer then
        return
    end
    if not data_collector.valid or not jammer.valid then
        return
    end

    -- If the jammer's quality < data collector's quality, ignore
    if jammer.quality.level < data_collector.quality.level then
        return
    end

    local is_jammer_data_collector = data_collector.name == "jammed-data-collector" or data_collector.name == "player-jammed-data-collector"
    
    -- Account for data collector's size
    local range = get_jamming_range(jammer.quality) + 3
    if data_collector.valid and math.abs(data_collector.position.x - jammer.position.x) <= range and math.abs(data_collector.position.y - jammer.position.y) <= range then
        local jammers = {}
        if is_jammer_data_collector then
            jammers = storage.castra.jammed_data_collectors_jammers[data_collector.unit_number] or {}
        else
            jammers = storage.castra.data_collectors_jammers[data_collector.unit_number] or {}
        end
        table.insert(jammers, jammer)
        if is_jammer_data_collector then
            storage.castra.jammed_data_collectors_jammers[data_collector.unit_number] = jammers
        else
            storage.castra.data_collectors_jammers[data_collector.unit_number] = jammers
        end
    end
end

local function built_event(event)
    if not event.entity or not event.entity.valid then
        return
    end
    if event.entity.name == "combat-roboport" then
        storage.castra.combat_roboports = storage.castra.combat_roboports or {}
        table.insert(storage.castra.combat_roboports, event.entity)
    end
    if event.entity.surface.name == "castra" then
        if event.entity.name == "data-collector" and event.entity.force.name == "enemy" then
            storage.castra.dataCollectors = storage.castra.dataCollectors or {}
            table.insert(storage.castra.dataCollectors, event.entity)

            -- Add any player jammer radars in range
            storage.castra = storage.castra or {}
            storage.castra.data_collectors_jammers = storage.castra.data_collectors_jammers or {}
            storage.castra.jammed_data_collectors_jammers = storage.castra.jammed_data_collectors_jammers or {}
            storage.castra.jammers = storage.castra.jammers or {}
            for _, jammer in pairs(storage.castra.jammers) do
                add_jammer_to_data_collector(event.entity, jammer)
            end
        end

        if (event.entity.name == "jammed-data-collector" or event.entity.name == "player-jammed-data-collector") and event.entity.force.name == "player" then
            storage.castra.jammed_data_collectors = storage.castra.jammed_data_collectors or {}
            table.insert(storage.castra.jammed_data_collectors, event.entity)

            -- Add any player jammer radars in range
            storage.castra = storage.castra or {}
            storage.castra.data_collectors_jammers = storage.castra.data_collectors_jammers or {}
            storage.castra.jammed_data_collectors_jammers = storage.castra.jammed_data_collectors_jammers or {}
            storage.castra.jammers = storage.castra.jammers or {}
            for _, jammer in pairs(storage.castra.jammers) do
                add_jammer_to_data_collector(event.entity, jammer)
            end
        end

        -- Add player jammer-radars to data collector        
        if event.entity.name == "jammer-radar" and event.entity.force.name == "player" then
            storage.castra = storage.castra or {}
            storage.castra.jammers = storage.castra.jammers or {}
            table.insert(storage.castra.jammers, event.entity)

            -- Find enemy data collectors in box range
            storage.castra.data_collectors_jammers = storage.castra.data_collectors_jammers or {}
            storage.castra.jammed_data_collectors_jammers = storage.castra.jammed_data_collectors_jammers or {}
            local dataCollectors = storage.castra.dataCollectors or {}
            for _, dataCollector in pairs(dataCollectors) do
                add_jammer_to_data_collector(dataCollector, event.entity)
            end

            local jammedDataCollectors = storage.castra.jammed_data_collectors or {}
            for _, dataCollector in pairs(jammedDataCollectors) do
                add_jammer_to_data_collector(dataCollector, event.entity)
            end
        end
    end
end

script.on_event(defines.events.on_built_entity, function(event)
    built_event(event)
end)
script.on_event(defines.events.on_robot_built_entity, function(event)
    built_event(event)
end)
script.on_event(defines.events.on_space_platform_built_entity, function(event)
    built_event(event)
end)
script.on_event(defines.events.script_raised_built, function(event)
    built_event(event)
end)
script.on_event(defines.events.script_raised_revive, function(event)
    built_event(event)
end)
script.on_event(defines.events.on_trigger_created_entity, function(event)
    built_event(event)
end)

---@param entity LuaEntity
local function collector_position_key(entity)
    return string.format("%.1f,%.1f", entity.position.x, entity.position.y)
end

local function destroyed_event(event)
    if not event.entity or not event.entity.valid then
        return
    end

    if event.entity.name == "combat-roboport" then
        storage.castra.combat_roboports = storage.castra.combat_roboports or {}
        for i = #storage.castra.combat_roboports, 1, -1 do
            if storage.castra.combat_roboports[i] == event.entity then
                table.remove(storage.castra.combat_roboports, i)
            end
        end
    end
    if event.entity.surface.name == "castra" then
        if event.entity.name == "data-collector" and event.entity.force.name == "enemy" then
            storage.castra = storage.castra or {}
            storage.castra.capture_failures = storage.castra.capture_failures or {}
            storage.castra.player_collector_positions = storage.castra.player_collector_positions or {}
            storage.castra.capture_failures[event.entity.unit_number] = nil

            local collector_position = collector_position_key(event.entity)
            local other_enemy_collector = false
            for _, collector in pairs(event.entity.surface.find_entities_filtered {
                name = "data-collector",
                force = "enemy",
                position = event.entity.position,
                radius = 0.5
            }) do
                if collector ~= event.entity and collector_position_key(collector) == collector_position then
                    other_enemy_collector = true
                    break
                end
            end
            if not other_enemy_collector then
                storage.castra.player_collector_positions[collector_position] = nil
            end

            storage.castra.dataCollectors = storage.castra.dataCollectors or {}
            for i = #storage.castra.dataCollectors, 1, -1 do
                if storage.castra.dataCollectors[i] == event.entity then
                    table.remove(storage.castra.dataCollectors, i)
                end
            end

            -- Clear other data collector storage for this entity
            storage.castra.data_collectors_jammers = storage.castra.data_collectors_jammers or {}
            storage.castra.data_collectors_jammers[event.entity.unit_number] = nil

            -- Clear pollution storage for this entity
            storage.castra.dataCollectorsPollution = storage.castra.dataCollectorsPollution or {}
            storage.castra.dataCollectorsPollution[event.entity.unit_number] = nil
        end

        if (event.entity.name == "jammed-data-collector" or event.entity.name == "player-jammed-data-collector") and event.entity.force.name == "player" then
            storage.castra.jammed_data_collectors = storage.castra.jammed_data_collectors or {}
            for i = #storage.castra.jammed_data_collectors, 1, -1 do
                if storage.castra.jammed_data_collectors[i] == event.entity then
                    table.remove(storage.castra.jammed_data_collectors, i)
                end
            end

            -- Clear other data collector storage for this entity
            storage.castra.jammed_data_collectors_jammers = storage.castra.jammed_data_collectors_jammers or {}
            storage.castra.jammed_data_collectors_jammers[event.entity.unit_number] = nil

            if event.buffer then
                local count = event.buffer.get_item_count("jammer-interference")
                if count > 0 then
                    event.buffer.remove { name = "jammer-interference", count = count }
                end
            end
        end

        if event.entity.name == "jammer-radar" and event.entity.force.name == "player" then
            storage.castra.jammers = storage.castra.jammers or {}
            for i = #storage.castra.jammers, 1, -1 do
                if storage.castra.jammers[i] == event.entity then
                    table.remove(storage.castra.jammers, i)
                end
            end

            -- Remove this jammer from all data collectors and jammed data collectors
            storage.castra.data_collectors_jammers = storage.castra.data_collectors_jammers or {}
            for _, jammers in pairs(storage.castra.data_collectors_jammers) do
                for i = #jammers, 1, -1 do
                    if jammers[i] == event.entity then
                        table.remove(jammers, i)
                    end
                end
            end

            storage.castra.jammed_data_collectors_jammers = storage.castra.jammed_data_collectors_jammers or {}
            for _, jammers in pairs(storage.castra.jammed_data_collectors_jammers) do
                for i = #jammers, 1, -1 do
                    if jammers[i] == event.entity then
                        table.remove(jammers, i)
                    end
                end
            end
        end
    end
end

script.on_event(defines.events.on_entity_died, function(event)
    if event.entity and event.entity.valid and event.entity.surface.name == "castra"
        and event.entity.name == "player-jammed-data-collector" and event.entity.force.name == "player" then
        storage.castra = storage.castra or {}
        storage.castra.player_collector_positions = storage.castra.player_collector_positions or {}
        storage.castra.player_collector_positions[collector_position_key(event.entity)] = true
    end
    destroyed_event(event)
end)
script.on_event(defines.events.on_player_mined_entity, function(event)
    destroyed_event(event)
end)
script.on_event(defines.events.on_robot_mined_entity, function(event)
    destroyed_event(event)
end)
script.on_event(defines.events.script_raised_destroy, function(event)
    destroyed_event(event)
end)
script.on_event(defines.events.on_space_platform_mined_entity, function(event)
    destroyed_event(event)
end)


local function get_available_upgrades()
    item_cache.build_cache_if_needed()
    local upgrades = {}
    if storage.castra.enemy.gun_turret then
        table.insert(upgrades, base_upgrades.add_turrets)
    end
    if storage.castra.enemy.wall_tier then
        table.insert(upgrades, base_upgrades.add_walls)
    end
    if storage.castra.enemy.roboport then
        table.insert(upgrades, base_upgrades.add_roboport)
    end
    if storage.castra.enemy.land_mine then
        table.insert(upgrades, base_upgrades.add_land_mines)
    end
    if storage.castra.enemy.solar_panel then
        table.insert(upgrades, base_upgrades.add_solar)
    end
    if storage.castra.enemy.quality_tier and storage.castra.enemy.quality_tier.level > 0 then
        table.insert(upgrades, base_upgrades.upgrade_quality)
    end
    return upgrades
end

local function randomly_upgrade_base(event)
    -- Every minute, upgrade 1 data collector
    if event.tick % 3600 == 2747 then
        if not item_cache.castra_exists() then
            return
        end
        local possible = get_available_upgrades()
        if #possible == 0 then
            return
        end

        local surface = game.surfaces["castra"]
        local dataCollectors = storage.castra.dataCollectors or {}

        if #dataCollectors > 0 then
            local dataCollector = dataCollectors[math.random(1, #dataCollectors)]
            if dataCollector.valid then
                local upgrade_type = possible[math.random(1, #possible)]
                local position = dataCollector.position
                upgrade_type(dataCollector)
                -- data collector is no longer valid, its quality was upgraded and we need to find a new one at its position
                if not dataCollector.valid then
                    dataCollectors = surface.find_entities_filtered { name = "data-collector", force = "enemy", position = position }
                    -- Find the first valid collector
                    dataCollector = nil
                    for _, collector in pairs(dataCollectors) do
                        if collector.valid then
                            dataCollector = collector
                            break
                        end
                    end
                end
                if dataCollector then
                    base_upgrades.fill_roboports(dataCollector)
                    base_upgrades.fill_turrets(dataCollector)
                end
            end
        end
     end
end

local function jammer_updates(event)
    -- Every 60 ticks, add 1 jammer-interference item to jammed-data-collectors and convert data-collectors to jammed-data-collectors
    if event.tick % 60 == 41 then
        if not item_cache.castra_exists() then
            return
        end

        storage.castra = storage.castra or {}
        storage.castra.dataCollectors = storage.castra.dataCollectors or {}
        storage.castra.jammed_data_collectors = storage.castra.jammed_data_collectors or {}
        storage.castra.player_collector_positions = storage.castra.player_collector_positions or {}
        storage.castra.capture_failures = storage.castra.capture_failures or {}

        -- Convert 1 data collector to jammed-data-collector
        if #storage.castra.dataCollectors > 0 and storage.castra.data_collectors_jammers then
            -- destroyed_event removes the captured collector from this list
            for i = #storage.castra.dataCollectors, 1, -1 do
                local dataCollector = storage.castra.dataCollectors[i]
                if dataCollector.valid then
                    -- If there is a jammer radar with power nearby, convert it
                    local jammers = storage.castra.data_collectors_jammers[dataCollector.unit_number] or {}
                    for _, jammer in pairs(jammers) do
                        if jammer.valid and jammer.energy > 0 then
                            local position = dataCollector.position
                            local surface = dataCollector.surface
                            local position_key = collector_position_key(dataCollector)
                            local collector_name = storage.castra.player_collector_positions[position_key]
                                and "player-jammed-data-collector" or "jammed-data-collector"
                            local captured_collector = surface.create_entity {
                                name = collector_name,
                                position = position,
                                force = "player",
                                raise_built = true,
                                quality = dataCollector.quality
                            }
                            if captured_collector and captured_collector.valid then
                                storage.castra.player_collector_positions[position_key] = nil
                                storage.castra.capture_failures[dataCollector.unit_number] = nil
                                dataCollector.destroy({ raise_destroy = true })
                            elseif not storage.castra.capture_failures[dataCollector.unit_number] then
                                storage.castra.capture_failures[dataCollector.unit_number] = true
                                log(string.format(
                                    "castra-prime: could not capture the data collector at %.1f, %.1f",
                                    position.x,
                                    position.y
                                ))
                            end
                            break
                        end
                    end
                end
            end
        end

        -- Add 1 jammer-interference item to all jammed-data-collectors
        for _, jammedDataCollector in pairs(storage.castra.jammed_data_collectors) do
            if jammedDataCollector.valid then
                -- Check if there is a jammer radar with power nearby
                local jammers = storage.castra.jammed_data_collectors_jammers[jammedDataCollector.unit_number] or {}
                for _, jammer in pairs(jammers) do
                    if jammer.valid and jammer.energy > 0 then
                        jammedDataCollector.insert { name = "jammer-interference", count = 1 }
                    end
                end
            end
        end
    end
end

-- Castra 0.9.5 and an old razi-protocol migration removed Krastorio 2's hidden turrets.
-- The check runs on every mod configuration change because the razi-protocol one can still run on an old save.
-- Rebuilding runs on the first tick, after all mods, including Krastorio 2, finish their on_configuration_changed
-- handlers. If no buildings are missing their turrets, nothing changes.
local k2_parts = {
    ["kr-planetary-teleporter"] = { part = "kr-planetary-teleporter-turret", offset_y = 1.15 },
    ["kr-tesla-coil"] = { part = "kr-tesla-coil-turret", offset_y = 0 },
}

---@param surface LuaSurface
---@param entity LuaEntity
---@param part_spec { part: string, offset_y: number }
---@return boolean
local function has_k2_part(surface, entity, part_spec)
    return surface.count_entities_filtered {
        name = part_spec.part,
        position = { entity.position.x, entity.position.y + part_spec.offset_y },
        radius = 0.5,
    } > 0
end

---@param surface LuaSurface
---@param snap table
---@return boolean
local function drop_k2_building(surface, snap)
    if snap.new_entity and snap.new_entity.valid then
        snap.new_entity.destroy { raise_destroy = true }
        if snap.new_entity.valid then
            log("castra-prime: could not remove " .. snap.name .. " at " .. snap.position[1] .. ", " .. snap.position[2])
            return false
        end
    end
    local entity_prototype = prototypes.entity[snap.name]
    local place_items = entity_prototype and entity_prototype.items_to_place_this
    local item = place_items and place_items[1] and place_items[1].name
    if not item then
        log("castra-prime: could not drop item for " .. snap.name .. " at " .. snap.position[1] .. ", " .. snap.position[2])
        return false
    end
    local spilled = surface.spill_item_stack {
        position = snap.position,
        stack = { name = item, count = 1, quality = snap.quality },
        allow_belts = false,
    }
    if not spilled or #spilled == 0 then
        log("castra-prime: could not drop item for " .. snap.name .. " at " .. snap.position[1] .. ", " .. snap.position[2])
        return false
    end
    return true
end

local function rebuild_k2_buildings()
    storage.castra.rebuild_k2_buildings = nil
    local surface = game.surfaces["castra"]
    if not surface then return end

    local candidates = {}
    for name, part_spec in pairs(k2_parts) do
        if prototypes.entity[name] and prototypes.entity[part_spec.part] then
            for _, entity in pairs(surface.find_entities_filtered { name = name }) do
                if entity.valid and not has_k2_part(surface, entity, part_spec) then
                    candidates[#candidates + 1] = { entity = entity, part_spec = part_spec }
                end
            end
        end
    end

    local snapshots = {}
    for _, candidate in ipairs(candidates) do
        local entity = candidate.entity
        local position = entity.position
        local snap = {
            entity = entity,
            name = entity.name,
            position = { position.x, position.y },
            direction = entity.direction,
            quality = entity.quality.name,
            force = entity.force,
            unit_number = entity.unit_number,
            energy = entity.energy,
            health = entity.health,
            last_user = entity.last_user,
            to_be_deconstructed = entity.to_be_deconstructed(),
            part_spec = candidate.part_spec,
        }
        local upgrade_target, upgrade_quality = entity.get_upgrade_target()
        if upgrade_target then
            snap.upgrade_target = upgrade_target.name
            snap.upgrade_quality = upgrade_quality and upgrade_quality.name
        end
        if snap.name == "kr-planetary-teleporter" then
            local control_behavior = entity.get_control_behavior()
            if control_behavior then
                snap.control_behavior = {
                    output_signal = control_behavior.output_signal,
                    read_charge = control_behavior.read_charge,
                }
            end
        end
        snap.wires = {}
        for connector_id, connector in pairs(entity.get_wire_connectors(false)) do
            for _, connection in pairs(connector.connections) do
                local target_entity = connection.target.owner
                snap.wires[#snap.wires + 1] = {
                    connector_id = connector_id,
                    target_entity = target_entity,
                    target_unit_number = target_entity.unit_number,
                    target_connector_id = connection.target.wire_connector_id,
                    origin = connection.origin,
                }
            end
        end
        snapshots[#snapshots + 1] = snap
    end

    local to_rebuild = {}
    for _, snap in ipairs(snapshots) do
        if snap.entity.valid then
            local destroyed = snap.entity.destroy { raise_destroy = true }
            if destroyed and not snap.entity.valid then
                to_rebuild[#to_rebuild + 1] = snap
            end
        end
    end

    local rebuilt = {}
    for _, snap in ipairs(to_rebuild) do
        snap.rebuild_attempted = true
        local new_entity = surface.create_entity {
            name = snap.name,
            position = snap.position,
            direction = snap.direction,
            quality = snap.quality,
            force = snap.force,
            create_build_effect_smoke = false,
            preserve_ghosts_and_corpses = true,
            raise_built = true,
        }
        snap.new_entity = new_entity
        if new_entity and new_entity.valid and has_k2_part(surface, new_entity, snap.part_spec) then
            if snap.unit_number then
                rebuilt[snap.unit_number] = new_entity
            end
        else
            snap.drop_succeeded = drop_k2_building(surface, snap)
            snap.failure_handled = true
        end
    end

    for _, snap in ipairs(to_rebuild) do
        local new_entity = snap.new_entity
        if new_entity and new_entity.valid then
            new_entity.energy = snap.energy
        end
        if new_entity and new_entity.valid and snap.health ~= nil then
            new_entity.health = snap.health
        end
        if new_entity and new_entity.valid and snap.last_user and snap.last_user.valid then
            new_entity.last_user = snap.last_user
        end
        if new_entity and new_entity.valid and snap.to_be_deconstructed then
            local ordered = new_entity.order_deconstruction(snap.force)
            if not ordered then
                log("castra-prime: failed to restore deconstruction order for " .. snap.name)
            end
        end
        if new_entity and new_entity.valid and snap.upgrade_target then
            local ordered = new_entity.order_upgrade {
                force = snap.force,
                target = { name = snap.upgrade_target, quality = snap.upgrade_quality },
            }
            if not ordered then
                log("castra-prime: failed to restore upgrade order for " .. snap.name)
            end
        end
        if new_entity and new_entity.valid and snap.control_behavior then
            local control_behavior = new_entity.get_or_create_control_behavior()
            if new_entity.valid and control_behavior then
                control_behavior.output_signal = snap.control_behavior.output_signal
                control_behavior.read_charge = snap.control_behavior.read_charge
            end
        end
    end

    for _, snap in ipairs(to_rebuild) do
        local new_entity = snap.new_entity
        if new_entity and new_entity.valid then
            for _, wire in ipairs(snap.wires) do
                local target = rebuilt[wire.target_unit_number]
                if not target and wire.target_entity.valid then
                    target = wire.target_entity
                end
                if target and target.valid and new_entity.valid then
                    local source = new_entity.get_wire_connectors(true)[wire.connector_id]
                    local target_connector = target.get_wire_connectors(true)[wire.target_connector_id]
                    if source and target_connector then
                        if new_entity.valid and target.valid then
                            local connected = source.connect_to(target_connector, false, wire.origin)
                            if not connected and not source.is_connected_to(target_connector, wire.origin) then
                                log("castra-prime: failed to restore wire for " .. snap.name)
                            end
                        end
                    else
                        log("castra-prime: missing wire connector while restoring " .. snap.name)
                    end
                else
                    log("castra-prime: lost a wire of " .. snap.name .. " to a building that was not rebuilt")
                end
            end
        end
    end

    local rebuilt_count = 0
    local failed = 0
    for _, snap in ipairs(snapshots) do
        local success = snap.new_entity and snap.new_entity.valid and has_k2_part(surface, snap.new_entity, snap.part_spec)
        local gps = string.format("[gps=%s,%s,castra]", snap.position[1], snap.position[2])
        if success then
            rebuilt_count = rebuilt_count + 1
            if snap.name == "kr-planetary-teleporter" then
                snap.force.print { "castra-message.k2-teleporter-rebuilt", gps }
            end
        else
            failed = failed + 1
            if snap.rebuild_attempted and not snap.failure_handled then
                snap.drop_succeeded = drop_k2_building(surface, snap)
                snap.failure_handled = true
            elseif not snap.rebuild_attempted then
                log("castra-prime: could not remove " .. snap.name .. " at " .. snap.position[1] .. ", " .. snap.position[2])
            end
            if snap.drop_succeeded then
                snap.force.print { "castra-message.k2-building-rebuild-failed", gps }
            end
        end
    end

    if #snapshots > 0 then
        log("castra-prime: rebuilt " .. rebuilt_count .. " Krastorio 2 buildings on Castra, " .. failed .. " failed")
    end
end

script.on_configuration_changed(function()
    take_original_storage()

    -- The cached enemy data can name items that a mod or a startup setting has removed, such as Krastorio 2's rifle
    -- magazines after its realistic weapons are turned off
    if storage.castra and storage.castra.enemy then
        item_cache.restore_enemy_technologies()
        item_cache.update_castra_enemy_data()
    end

    local has_k2_buildings = false
    for name in pairs(k2_parts) do
        if prototypes.entity[name] then
            has_k2_buildings = true
            break
        end
    end
    if has_k2_buildings and game.surfaces["castra"] then
        storage.castra = storage.castra or {}
        storage.castra.rebuild_k2_buildings = true
    end
end)

-- on_tick for updating the combat roboport storage
script.on_event(defines.events.on_tick, function(event)
    if storage.castra and storage.castra.rebuild_k2_buildings then
        rebuild_k2_buildings()
    end
    update_castra_research_progress(event)
    on_tick_update_data_collectors(event)
    update_combat_roboports(event)
    randomly_upgrade_base(event)
    jammer_updates(event)
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.setting ~= "castra-prime-banned-technologies" then
        return
    end

    item_cache.update_castra_enemy_data()

    local _, unknown_names, protected_names = item_cache.read_banned_list()
    local recipient = event.player_index and game.players[event.player_index] or game
    if #unknown_names > 0 then
        recipient.print({ "castra-message.banned-unknown", table.concat(unknown_names, ", ") })
    end
    if #protected_names > 0 then
        recipient.print({ "castra-message.banned-protected", table.concat(protected_names, ", ") })
    end
end)

script.on_event(defines.events.on_lua_shortcut, function(event)
    -- Send the player a message an update on the enemy research progress
    if event.prototype_name == "castra-enemy-research" then
        local player = game.players[event.player_index]
        local surface = game.surfaces["castra"]
        if not item_cache.castra_exists() then
            player.print { "castra-message.castra-unavailable" }
            return
        end

        -- Check for player radars with power
        local radars = surface.find_entities_filtered { name = "radar", force = player.force }
        local hasRadar = false
    for _, radar in pairs(radars) do
            if radar.valid and radar.energy > 0 then
                hasRadar = true
                break
            end
        end
        if not hasRadar then
            player.print { "castra-message.research-needs-radar" }
            return
        end

        local enemy_force = game.forces["enemy"]
        local research_speed = math.floor(get_castra_research_speed() * 100) / 100
        local current_research_progress = 0
        if enemy_force.current_research then
            current_research_progress = math.floor(enemy_force.research_progress * 10000) / 100
            player.print { "castra-message.research-current", technology_tag(enemy_force.current_research),
                current_research_progress, research_speed }
        elseif storage.castra and storage.castra.trigger_research
            and enemy_force.technologies[storage.castra.trigger_research] then
            local trigger_technology = enemy_force.technologies[storage.castra.trigger_research]
            player.print { "castra-message.research-current-trigger", technology_tag(trigger_technology) }
        else
            player.print { "castra-message.research-none" }
        end
    end
end)

local function draw_rect_range(player, center, surface, range, color)
    -- Round to nearest 0.5
    local x = math.floor(center.x * 2 + 0.5) / 2
    local y = math.floor(center.y * 2 + 0.5) / 2

    local rectangle = rendering.draw_rectangle {
        color = color,
        filled = true,
        left_top = { x = x - range, y = y - range },
        right_bottom = { x = x + range, y = y + range },
        surface = surface,
        players = { player },
        draw_on_ground = true
    }
    storage.castra = storage.castra or {}
    storage.castra.rendering_range_players = storage.castra.rendering_range_players or {}
    storage.castra.rendering_range_players[player.index] = rectangle
end

local function clear_rect_range_render(player)
    if storage.castra and storage.castra.rendering_range_players and storage.castra.rendering_range_players[player.index] then
        storage.castra.rendering_range_players[player.index].destroy()
        storage.castra.rendering_range_players[player.index] = nil
    end
end

-- Draw combat roboport/jamming range when a roboport entity is selected
script.on_event(defines.events.on_selected_entity_changed, function(event)
    local player = game.players[event.player_index]
    if not player then
        return
    end

    clear_rect_range_render(player)

    local entity = player.selected
    if not entity then
        return
    end

    if entity.name == "combat-roboport" and entity.force == player.force then
        local range = get_combat_roboport_range(entity.quality)
        local color = { r = 1, g = 0, b = 0, a = 0.1 }
        draw_rect_range(player, entity.position, entity.surface, range, color)
    elseif entity.name == "jammer-radar" and entity.force == player.force and entity.surface.name == "castra" then
        local range = get_jamming_range(entity.quality)
        local color = { r = 0.5, g = 0, b = 0.5, a = 0.7 }
        draw_rect_range(player, entity.position, entity.surface, range, color)
    end
end)

-- Usage: /castra-spawn-base (admin only)
commands.add_command("castra-spawn-base", "[DEBUG] Spawn an enemy base at your position on Castra", function(event)
    local player = game.players[event.player_index]
    if not player.admin then
        player.print("This command requires admin privileges.")
        return
    end
    if not player.surface or player.surface.name ~= "castra" then
        player.print("Must be on Castra to use this command.")
        return
    end
    local pos = player.position
    local area = { left_top = { x = pos.x - 16, y = pos.y - 16 }, right_bottom = { x = pos.x + 16, y = pos.y + 16 } }
    base_gen.create_enemy_base(area)

    -- Provide infinite power for testing so electric turrets actually fire
    local substation = player.surface.create_entity { name = "substation", position = { x = pos.x + 4, y = pos.y + 4 }, force = "enemy", raise_built = true }
    local eei = player.surface.create_entity { name = "electric-energy-interface", position = { x = pos.x + 4, y = pos.y + 6 }, force = "enemy", raise_built = true }
    if eei then
        eei.power_production = 10000000  -- 10 MW, more than enough
        eei.energy = eei.electric_buffer_size
    end

    player.print("Spawned enemy base with power at current position.")
end)

---@param force LuaForce
---@param name string
local function get_research_line_level(force, name)
    local highest_level = nil
    for technology_name, technology in pairs(force.technologies) do
        local matches_name = technology_name == name
        if not matches_name and string.sub(technology_name, 1, #name + 1) == name .. "-" then
            matches_name = string.match(string.sub(technology_name, #name + 2), "^%d+$") ~= nil
        end

        if matches_name then
            local level = 0
            if technology.researched then
                level = technology.level
            elseif technology.level > technology.prototype.level then
                level = technology.level - 1
            end
            if highest_level == nil or level > highest_level then
                highest_level = level
            end
        end
    end
    return highest_level
end

-- Usage: /castra-research-status (admin only)
commands.add_command("castra-research-status", "[DEBUG] Show enemy military research levels", function(event)
    local player = game.players[event.player_index]
    if not player.admin then
        player.print("This command requires admin privileges.")
        return
    end
    local force = game.forces["enemy"]
    local entries = {
        { name = "physical-projectile-damage", label = "Gun turret damage" },
        { name = "stronger-explosives",        label = "Explosives damage (rockets/artillery shells)" },
        { name = "laser-weapons-damage",       label = "Laser damage" },
        { name = "electric-weapons-damage",    label = "Tesla damage" },
        { name = "refined-flammables",         label = "Flamethrower damage" },
        { name = "railgun-damage",             label = "Railgun damage" },
        { name = "artillery-shell-range",      label = "Artillery range" },
        { name = "artillery-shell-speed",      label = "Artillery shell speed" },
    }
    local lines = {"[SIMULAC] Military research levels:"}
    for _, entry in ipairs(entries) do
        local level = get_research_line_level(force, entry.name)
        if level ~= nil then
            table.insert(lines, string.format("  %s: Lv %d", entry.label, level))
        else
            table.insert(lines, string.format("  %s: (not in this modset)", entry.label))
        end
    end
    player.print(table.concat(lines, "\n"))
end)

-- Usage: /castra-debug
commands.add_command("castra-debug", "Print Castra Prime debug info", function(event)
    local player = game.players[event.player_index]
    if not storage.castra then
        player.print("storage.castra is nil - mod not yet initialized")
        return
    end
    if not storage.castra.enemy then
        player.print("storage.castra.enemy is nil - cache not yet built")
        return
    end
    player.print("=== Castra enemy capabilities ===")
    player.print(serpent.block(storage.castra.enemy))
    player.print("Data collectors tracked: " .. #(storage.castra.dataCollectors or {}))
    player.print("Research speed: " .. math.floor(get_castra_research_speed() * 100) / 100 .. "/m")
end)

---@param player LuaPlayer?
---@param message LocalisedString
local function print_command_result(player, message)
    if player then
        player.print(message)
    else
        localised_print(message)
        rcon.print(message)
    end
end

commands.add_command("castra-trim-turrets", { "castra-message.trim-turrets-help" }, function(event)
    local player = event.player_index and game.players[event.player_index]

    if player and not player.admin then
        print_command_result(player, { "castra-message.trim-turrets-admin" })
        return
    end
    if not item_cache.castra_exists() then
        print_command_result(player, { "castra-message.trim-turrets-none" })
        return
    end

    local excess_turrets = base_upgrades.find_excess_turrets()
    if #excess_turrets == 0 then
        print_command_result(player, { "castra-message.trim-turrets-none" })
        return
    end

    local parameter = event.parameter or ""
    parameter = string.gsub(parameter, "^%s*(.-)%s*$", "%1")
    if parameter ~= "confirm" then
        print_command_result(player, { "castra-message.trim-turrets-count", #excess_turrets })
        return
    end

    local removed = 0
    for _, turret in ipairs(excess_turrets) do
        if turret.valid and turret.destroy({ raise_destroy = true }) then
            removed = removed + 1
        end
    end
    print_command_result(player, { "castra-message.trim-turrets-done", removed })
end)

commands.add_command("castra-remove-banned", { "castra-message.remove-banned-help" }, function(event)
    local player = event.player_index and game.players[event.player_index]

    if player and not player.admin then
        print_command_result(player, { "castra-message.trim-turrets-admin" })
        return
    end

    local banned_types = {}
    if item_cache.is_technology_banned("artillery") then
        table.insert(banned_types, "artillery-turret")
    end
    if item_cache.is_technology_banned("land-mine") then
        table.insert(banned_types, "land-mine")
    end
    if #banned_types == 0 then
        print_command_result(player, { "castra-message.remove-banned-nothing-banned" })
        return
    end

    local surface = game.surfaces["castra"]
    local entities = surface and surface.find_entities_filtered({ type = banned_types, force = "enemy" }) or {}
    if #entities == 0 then
        print_command_result(player, { "castra-message.remove-banned-none" })
        return
    end

    local parameter = event.parameter or ""
    parameter = string.gsub(parameter, "^%s*(.-)%s*$", "%1")
    local confirmed = parameter == "confirm"

    local counts = { ["artillery-turret"] = 0, ["land-mine"] = 0 }
    for _, entity in ipairs(entities) do
        if entity.valid then
            local entity_type = entity.type
            if not confirmed or entity.destroy({ raise_destroy = true }) then
                counts[entity_type] = counts[entity_type] + 1
            end
        end
    end

    local key = confirmed and "castra-message.remove-banned-done" or "castra-message.remove-banned-count"
    print_command_result(player, { key, counts["artillery-turret"], counts["land-mine"] })
end)
