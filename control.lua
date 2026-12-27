local item_cache = require("castra-cache")
local research_limits = require("research-limits")
local base_gen = require("base-generator")
local base_expansion = require("base-expansion")
local base_upgrades = require("base-upgrades")
local castra_storage = require("castra-storage")
local krastorio_buildings = require("krastorio-buildings")

-- Prepare the list while the game loads, building it takes a noticeable pause in large modpacks
item_cache.get_recipe_items()

script.on_init(function()
    castra_storage.ensure()
    base_expansion.init_counters()
end)

remote.add_interface("castra-prime", {
    set_enemy_ammo_types = function(category, ammo_list)
        castra_storage.ensure()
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

---@param event table
local function get_command_player(event)
    if not event.player_index then
        return nil, true
    end

    local player = game.players[event.player_index]
    if not player.admin then
        print_command_result(player, { "castra-message.trim-turrets-admin" })
        return player, false
    end

    return player, true
end

-- Event: on_chunk_generated
script.on_event(defines.events.on_chunk_generated, function(event)
    local surface = event.surface
    if surface.name == "castra" then
        -- Create an enemy base if there are any ores in the chunk
        local resources = surface.find_entities_filtered { type = "resource", area = event.area }
        local distance_from_center = math.sqrt(event.area.left_top.x ^ 2 + event.area.left_top.y ^ 2)
        if (#resources > 0 or math.random() < 0.04 * math.log(distance_from_center / 40, 5)) and distance_from_center > 200 then
            if base_gen.create_enemy_base(event.area) then
                base_expansion.count_map_collector()
            end
        end

        -- Remove decorations on light-oil-ocean-deep tiles and nuclear-ground
        local invalidTiles = surface.find_tiles_filtered { area = event.area, name = "light-oil-ocean-deep" }
        for _, tile in pairs(surface.find_tiles_filtered { area = event.area, name = "nuclear-ground" }) do
            table.insert(invalidTiles, tile)
        end

        -- Select 3 random tiles and remove decorations around it in 16 radius
        if #invalidTiles > 0 then
            for _ = 1, 3 do
                local randomTile = invalidTiles[math.random(1, #invalidTiles)]
                surface.destroy_decoratives { area = { { x = randomTile.position.x - 16, y = randomTile.position.y - 16 },
                    { x = randomTile.position.x + 16, y = randomTile.position.y + 16 } } }
            end
        end
    end
end)

---@param data_collector LuaEntity
local function get_surrounding_pollution(data_collector)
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

---@param event EventData.on_entity_spawned
local function on_data_collector_item_spawned(event)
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
    local quality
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

---@param surface LuaSurface
local function tank_distraction(surface)
    -- Distracted by any entity, tanks would shoot rails and belts on their way. by_enemy makes them attack on peaceful maps too
    if surface.peaceful_mode then
        return defines.distraction.by_damage
    end
    return defines.distraction.by_enemy
end

---@param surface LuaSurface
local function wander_command(surface)
    local command = { type = defines.command.wander, distraction = tank_distraction(surface) }
    -- A tank attacks what is near when its order ends, so on peaceful maps the order has no end
    if not surface.peaceful_mode then
        command.ticks_to_wait = math.random(600, 5000)
    end
    return command
end

---@param tank LuaEntity
---@param selection number?
local function give_tank_random_command(tank, selection)
    -- 80% to wander
    -- 5% to make a new base
    -- 10% to move to another data collector
    -- 4% to attack a player military entity nearby
    -- 1% to attack nearest player entity nearby

    if not tank.valid then
        return
    end

    local randSelection = selection or math.random()
    if randSelection < 0.80 or tank.surface.peaceful_mode then
        -- Wander
        tank.commandable.set_command(wander_command(tank.surface))
        return
    elseif randSelection < 0.85 then
        -- Expansion
        base_expansion.try_tank_base(tank)
        -- Wander again
        tank.commandable.set_command(wander_command(tank.surface))
    elseif randSelection < 0.95 then
        -- Pick a random data collector to go to from storage
        if storage.castra and storage.castra.dataCollectors and #storage.castra.dataCollectors > 0 then
            local dataCollector = storage.castra.dataCollectors[math.random(1, #storage.castra.dataCollectors)]
            if dataCollector.valid then
                -- The destination is inside the collector, so without a radius the order fails at once
                tank.commandable.set_command { type = defines.command.go_to_location, destination = dataCollector.position, radius = 8, distraction = tank_distraction(tank.surface) }
                return
            end
        end
    elseif randSelection < 0.99 then
        -- Find a player military entity nearby
        local playerForce = game.forces["player"]
        local entities = tank.surface.find_entities_filtered { force = playerForce, area = { { tank.position.x - 100, tank.position.y - 100 }, { tank.position.x + 100, tank.position.y + 100 } }, is_military_target = true, limit = 1 }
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
    tank.commandable.set_command(wander_command(tank.surface))
end

-- on_tick command to track all data-collector entities and keep in storage
---@param event EventData.on_tick
local function on_tick_update_data_collectors(event)
    -- Update pollution storage every 10 ticks for the next data collector in the list
    if event.tick % 10 == 3 then
        item_cache.build_pollution_cache()
    end

    -- Check for any wandering tanks and give them a random command
    if event.tick % 2000 == 1277 then
        castra_storage.prune()
        if not item_cache.castra_exists() then
            return
        end

        if #storage.castra.dataCollectors == 0 then
            return
        end

        local surface = game.surfaces["castra"]
        ---@type LuaEntity
        local collector = storage.castra.dataCollectors[math.random(1, #storage.castra.dataCollectors)]

        local tanks = surface.find_entities_filtered { name = "castra-enemy-tank", area = { { collector.position.x - 100, collector.position.y - 100 }, { collector.position.x + 100, collector.position.y + 100 } } }
        for _, tank in pairs(tanks) do
            if tank.valid and tank.commandable and not tank.commandable.parent_group then
                local command = tank.commandable.command
                if command and command.type == defines.command.wander then
                    -- Give attack command to either a military target or any player entity, or full random
                    if math.random() < 0.5 then
                        give_tank_random_command(tank, 0.97)
                    elseif math.random() < 0.5 then
                        give_tank_random_command(tank, 1)
                    else
                        give_tank_random_command(tank, nil)
                    end
                elseif not command or command.type == defines.command.compound then
                    -- Some tanks stay in a compound command after an order and never move again
                    give_tank_random_command(tank, math.random() < 0.89 and 0 or 0.9)
                end
            end
        end
    end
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
                unit.commandable.set_command(wander_command(unit.surface))
            end
        end
    elseif event.unit and event.unit.valid and event.unit.surface.name == "castra" and event.unit.commandable then
        event.unit.commandable.set_command(wander_command(event.unit.surface))
    end
end)

-- In case a base gets built all the same, remove it: Castra's own bases are only placed by script.
script.on_event(defines.events.on_biter_base_built, function(event)
    local entity = event.entity
    if entity and entity.valid and entity.surface.name == "castra" and entity.name ~= "data-collector" then
        entity.destroy()
    end
end)

-- Research units per minute: evolution * 90, raised by lab speed and productivity research, module tiers and quality,
-- divided by log2(number of science packs) + 1. At least 5 before the map setting multiplies it.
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
    if storage.castra.enemy.speed_module_tier and storage.castra.enemy.speed_module_tier > 0 then
        research_speed = research_speed * (1 + math.pow(2, storage.castra.enemy.speed_module_tier - 1) * 0.05)
    end

    -- Include a bonus based on productivity module tier: 1 = 2%, 2 = 4%, 3 = 8%
    if storage.castra.enemy.productivity_module_tier and storage.castra.enemy.productivity_module_tier > 0 then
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

-- Marking a technology with several levels as researched would grant all of them at once
---@param technology LuaTechnology
local function complete_level(technology)
    local max_level = technology.prototype.max_level
    if max_level ~= 4294967295 and technology.level < max_level then
        technology.level = technology.level + 1
    else
        technology.researched = true
    end
end

--on_tick update enemy research progress based on the evolution on castra
local function update_castra_research_progress(event)
    if event.tick % 3600 == 2759 then
        if not item_cache.castra_exists() then
            return
        end

        -- Bans can change the current technology, so they are applied before the limits are checked
        item_cache.build_cache_if_needed()

        local enemy_force = game.forces["enemy"]
        if storage.castra.trigger_research then
            local pending_tech = enemy_force.technologies[storage.castra.trigger_research]
            if not pending_tech or pending_tech.prototype.hidden or pending_tech.researched or not pending_tech.enabled
                or research_limits.is_limit_reached(pending_tech) then
                storage.castra.trigger_research = nil
            end
        end
        enemy_force.enable_research()
        while enemy_force.current_research and research_limits.is_limit_reached(enemy_force.current_research) do
            enemy_force.cancel_current_research()
        end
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
                complete_level(enemy_force.current_research)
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

                    if allPrereqs and allSciencePacks and not research_limits.is_limit_reached(research) then
                        table.insert(valid, research)
                    end
                end
            end

            if #valid == 0 and not storage.castra.trigger_research then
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
                    complete_level(nextResearch)
                    if not nextResearch.researched then
                        nextResearch.saved_progress = 0
                    end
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

local ROBOPORT_CHECK_INTERVAL = 300

-- Every 5 seconds, for every combat roboport, check if there are any enemies nearby and spawn 5 combat robots.
-- Each tick takes its own part of the list, as checking hundreds of roboports at once causes a stutter
---@param event EventData.on_tick
local function update_combat_roboports(event)
    local roboports = storage.castra.combat_roboports
    for i = event.tick % ROBOPORT_CHECK_INTERVAL + 1, #roboports, ROBOPORT_CHECK_INTERVAL do
        local roboport = roboports[i]
        if not (roboport and roboport.valid) then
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
                for _ = 1, 5 + roboport.quality.level do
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
        local jammers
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
    castra_storage.ensure()
    if event.entity.name == "combat-roboport" then
        table.insert(storage.castra.combat_roboports, event.entity)
    end
    if event.entity.surface.name == "castra" then
        if event.entity.name == "data-collector" and event.entity.force.name == "enemy" then
            table.insert(storage.castra.dataCollectors, event.entity)

            -- Add any player jammer radars in range
            for _, jammer in pairs(storage.castra.jammers) do
                add_jammer_to_data_collector(event.entity, jammer)
            end
        end

        if (event.entity.name == "jammed-data-collector" or event.entity.name == "player-jammed-data-collector") and event.entity.force.name == "player" then
            table.insert(storage.castra.jammed_data_collectors, event.entity)

            -- Add any player jammer radars in range
            for _, jammer in pairs(storage.castra.jammers) do
                add_jammer_to_data_collector(event.entity, jammer)
            end
        end

        -- Add player jammer-radars to data collector
        if event.entity.name == "jammer-radar" and event.entity.force.name == "player" then
            table.insert(storage.castra.jammers, event.entity)

            -- Find enemy data collectors in box range
            for _, dataCollector in pairs(storage.castra.dataCollectors) do
                add_jammer_to_data_collector(dataCollector, event.entity)
            end

            for _, dataCollector in pairs(storage.castra.jammed_data_collectors) do
                add_jammer_to_data_collector(dataCollector, event.entity)
            end
        end
    end
end

-- built_event and destroyed_event only track these. The game skips the handlers for everything else, there can be
-- dozens of such events every tick
local TRACKED_ENTITIES = {
    { filter = "name", name = "combat-roboport" },
    { filter = "name", name = "data-collector" },
    { filter = "name", name = "jammed-data-collector" },
    { filter = "name", name = "player-jammed-data-collector" },
    { filter = "name", name = "jammer-radar" },
}

script.on_event(defines.events.on_built_entity, function(event)
    built_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.on_robot_built_entity, function(event)
    built_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.on_space_platform_built_entity, function(event)
    built_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.script_raised_built, function(event)
    built_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.script_raised_revive, function(event)
    built_event(event)
end, TRACKED_ENTITIES)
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
    castra_storage.ensure()

    if event.entity.name == "combat-roboport" then
        local roboports = storage.castra.combat_roboports
        for i = #roboports, 1, -1 do
            if roboports[i] == event.entity then
                -- Moving only the last one keeps the turn of the others in update_combat_roboports
                roboports[i] = roboports[#roboports]
                roboports[#roboports] = nil
            end
        end
    end
    if event.entity.surface.name == "castra" then
        if event.entity.name == "data-collector" and event.entity.force.name == "enemy" then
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

            for i = #storage.castra.dataCollectors, 1, -1 do
                if storage.castra.dataCollectors[i] == event.entity then
                    table.remove(storage.castra.dataCollectors, i)
                end
            end

            -- Clear other data collector storage for this entity
            storage.castra.data_collectors_jammers[event.entity.unit_number] = nil

            -- Clear pollution storage for this entity
            storage.castra.dataCollectorsPollution[event.entity.unit_number] = nil
        end

        if (event.entity.name == "jammed-data-collector" or event.entity.name == "player-jammed-data-collector") and event.entity.force.name == "player" then
            for i = #storage.castra.jammed_data_collectors, 1, -1 do
                if storage.castra.jammed_data_collectors[i] == event.entity then
                    table.remove(storage.castra.jammed_data_collectors, i)
                end
            end

            -- Clear other data collector storage for this entity
            storage.castra.jammed_data_collectors_jammers[event.entity.unit_number] = nil

            if event.buffer then
                local count = event.buffer.get_item_count("jammer-interference")
                if count > 0 then
                    event.buffer.remove { name = "jammer-interference", count = count }
                end
            end
        end

        if event.entity.name == "jammer-radar" and event.entity.force.name == "player" then
            for i = #storage.castra.jammers, 1, -1 do
                if storage.castra.jammers[i] == event.entity then
                    table.remove(storage.castra.jammers, i)
                end
            end

            -- Remove this jammer from all data collectors and jammed data collectors
            for _, jammers in pairs(storage.castra.data_collectors_jammers) do
                for i = #jammers, 1, -1 do
                    if jammers[i] == event.entity then
                        table.remove(jammers, i)
                    end
                end
            end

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
        castra_storage.ensure()
        storage.castra.player_collector_positions[collector_position_key(event.entity)] = true
    end
    destroyed_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.on_player_mined_entity, function(event)
    destroyed_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.on_robot_mined_entity, function(event)
    destroyed_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.script_raised_destroy, function(event)
    destroyed_event(event)
end, TRACKED_ENTITIES)
script.on_event(defines.events.on_space_platform_mined_entity, function(event)
    destroyed_event(event)
end, TRACKED_ENTITIES)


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
        local surface = game.surfaces["castra"]
        local dataCollectors = storage.castra.dataCollectors or {}

        if #dataCollectors > 0 then
            local dataCollector = dataCollectors[math.random(1, #dataCollectors)]
            if dataCollector.valid then
                local city_created = base_expansion.try_city(dataCollector)
                local position = dataCollector.position
                if not city_created then
                    local possible = get_available_upgrades()
                    if #possible > 0 then
                        local upgrade_type = possible[math.random(1, #possible)]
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

---@param jammer_lists table<number, LuaEntity[]>
local function has_powered_jammer(jammer_lists)
    for _, jammers in pairs(jammer_lists) do
        for _, jammer in pairs(jammers) do
            if jammer.valid and jammer.energy > 0 then
                return true
            end
        end
    end
    return false
end

local function jammer_updates(event)
    -- Every 60 ticks, add 1 jammer-interference item to jammed-data-collectors and convert data-collectors to jammed-data-collectors
    if event.tick % 60 == 41 then
        if not item_cache.castra_exists() then
            return
        end

        -- Convert 1 data collector to jammed-data-collector
        -- Going through thousands of collectors causes a stutter, so do it only when there is one to capture
        if has_powered_jammer(storage.castra.data_collectors_jammers) then
            -- destroyed_event removes the captured collector from this list
            for i = #storage.castra.dataCollectors, 1, -1 do
                local dataCollector = storage.castra.dataCollectors[i]
                if dataCollector and dataCollector.valid then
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

script.on_configuration_changed(function()
    castra_storage.ensure()
    base_expansion.init_counters()

    -- The cached enemy data can name items that a mod or a startup setting has removed, such as Krastorio 2's rifle
    -- magazines after its realistic weapons are turned off
    if storage.castra and storage.castra.enemy then
        item_cache.restore_enemy_technologies()
        item_cache.update_castra_enemy_data()
    end

    -- Ranges are part of the prototypes now, a rectangle that the script drew earlier would stay on the map for good
    if storage.castra and storage.castra.rendering_range_players then
        for _, rectangle in pairs(storage.castra.rendering_range_players) do
            if rectangle.valid then
                rectangle.destroy()
            end
        end
        storage.castra.rendering_range_players = nil
    end

    -- A saved order keeps its old distraction. Tanks in a group are left alone, the group gets them a new order when
    -- it arrives to build
    local surface = game.surfaces["castra"]
    if surface and storage.castra and not storage.castra.tank_orders_reset then
        for _, tank in pairs(surface.find_entities_filtered { name = "castra-enemy-tank", force = "enemy" }) do
            if tank.valid and tank.commandable and not tank.commandable.parent_group then
                tank.commandable.set_command(wander_command(surface))
            end
        end
        storage.castra.tank_orders_reset = true
    end

    krastorio_buildings.schedule_rebuild()
end)

script.on_event(defines.events.on_research_finished, function(event)
    if event.research.force.name == "enemy" then
        item_cache.mark_enemy_data_outdated()
    end
end)

script.on_event(defines.events.on_research_reversed, function(event)
    if event.research.force.name == "enemy" then
        item_cache.mark_enemy_data_outdated()
    end
end)

script.on_event(defines.events.on_technology_effects_reset, function(event)
    if event.force.name == "enemy" then
        item_cache.mark_enemy_data_outdated()
    end
end)

script.on_event(defines.events.on_force_reset, function(event)
    if event.force.name == "enemy" then
        item_cache.mark_enemy_data_outdated()
    end
end)

-- on_tick for updating the combat roboport storage
script.on_event(defines.events.on_tick, function(event)
    krastorio_buildings.rebuild_if_scheduled()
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
        if enemy_force.current_research then
            local current_research_progress = math.floor(enemy_force.research_progress * 10000) / 100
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

-- Usage: /castra-spawn-base (admin only)
commands.add_command("castra-spawn-base", "[DEBUG] Spawn an enemy base at your position on Castra", function(event)
    local player, permitted = get_command_player(event)
    if not permitted then
        return
    end
    if not player then
        print_command_result(nil, { "castra-message.command-needs-player" })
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
    player.surface.create_entity { name = "substation", position = { x = pos.x + 4, y = pos.y + 4 }, force = "enemy", raise_built = true }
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
    local player, permitted = get_command_player(event)
    if not permitted then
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
    print_command_result(player, table.concat(lines, "\n"))
end)

-- Usage: /castra-debug
commands.add_command("castra-debug", "Print Castra Prime debug info", function(event)
    local player, permitted = get_command_player(event)
    if not permitted then
        return
    end
    if not storage.castra then
        print_command_result(player, "storage.castra is nil - mod not yet initialized")
        return
    end
    if not storage.castra.enemy then
        print_command_result(player, "storage.castra.enemy is nil - cache not yet built")
        return
    end
    print_command_result(player, "=== Castra enemy capabilities ===")
    print_command_result(player, serpent.block(storage.castra.enemy))
    print_command_result(player, "Data collectors tracked: " .. #(storage.castra.dataCollectors or {}))
    print_command_result(player, "Research speed: " .. math.floor(get_castra_research_speed() * 100) / 100 .. "/m")
end)

commands.add_command("castra-trim-turrets", { "castra-message.trim-turrets-help" }, function(event)
    local player, permitted = get_command_player(event)
    if not permitted then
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
    local player, permitted = get_command_player(event)
    if not permitted then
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
