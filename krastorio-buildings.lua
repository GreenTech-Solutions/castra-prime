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

local function schedule_rebuild()
    local has_k2_buildings = false
    for name in pairs(k2_parts) do
        if prototypes.entity[name] then
            has_k2_buildings = true
            break
        end
    end
    if has_k2_buildings and game.surfaces["castra"] then
        storage.castra.rebuild_k2_buildings = true
    end
end

local function rebuild_if_scheduled()
    if storage.castra and storage.castra.rebuild_k2_buildings then
        rebuild_k2_buildings()
    end
end

return {
    schedule_rebuild = schedule_rebuild,
    rebuild_if_scheduled = rebuild_if_scheduled,
}
