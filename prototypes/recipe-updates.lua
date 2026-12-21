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

local recipes_by_result = {}
for _, recipe in pairs(data.raw["recipe"]) do
    if recipe.results then
        local indexed_results = {}
        for _, result in pairs(recipe.results) do
            if result.name and not indexed_results[result.name] then
                indexed_results[result.name] = true
                recipes_by_result[result.name] = recipes_by_result[result.name] or {}
                table.insert(recipes_by_result[result.name], recipe)
            end
        end
    end
end

-- Other mods add recipe categories and check the original categories, so add ours without replacing theirs.
-- castra_prime_ignore opts a recipe out of the Forge. Mods that create a recipe or replace its categories
-- after Castra Prime must add castra-forge themselves.
local function add_to_forge(item)
    for _, recipe in ipairs(recipes_by_result[item.name] or {}) do
        -- Ignore hidden, recycling, or explicitly opted-out recipes
        if not recipe.hidden and not (recipe.categories and containsValue(recipe.categories, "recycling")) and not recipe.castra_prime_ignore then
            if not recipe.categories then
                recipe.categories = {"crafting", "castra-forge"}
            elseif not containsValue(recipe.categories, "castra-forge") then
                recipe.categories = table.deepcopy(recipe.categories)
                table.insert(recipe.categories, "castra-forge")
            end
        end
    end
end

for _, item in pairs(data.raw["capsule"]) do
    -- Only include capsule actions with type "throw"
    if item.capsule_action and item.capsule_action.type == "throw" then
        add_to_forge(item)
    end
end

for _, item in pairs(data.raw["ammo"]) do
    add_to_forge(item)
end

for _, item in pairs(data.raw["gun"]) do
    add_to_forge(item)
end

for _, item in pairs(data.raw["armor"]) do
    add_to_forge(item)
end

local function get_prototype(base_type, name)
  for type_name in pairs(defines.prototypes[base_type]) do
    local prototypes = data.raw[type_name]
    if prototypes and prototypes[name] then
      return prototypes[name]
    end
  end
end

for _, item in pairs(data.raw["item"]) do
    -- Check item's place_result if it's a turret or a wall type
    if item.place_result then
        local entity = get_prototype("entity", item.place_result)
        if entity and entity.type and (entity.type == "wall" or string.find(entity.type, "turret") or entity.type == "gate") then
            add_to_forge(item)
            goto continueItem
        end
    end

    -- Add any equipment to forge
    if item.place_as_equipment_result then
        add_to_forge(item)
    end

    ::continueItem::
end

if settings.startup["castra-prime-buffed-forge"].value then
    for _, item_table in ipairs({data.raw["item"], data.raw["item-with-entity-data"]}) do
        for _, item in pairs(item_table) do
            if item.place_result then
                local entity = get_prototype("entity", item.place_result)
                if entity and (entity.type == "car" or entity.type == "spider-vehicle") then
                    add_to_forge(item)
                end
            end
        end
    end
end

add_to_forge(data.raw["item"]["military-science-pack"])

-- AAI Industry removes "crafting" from science packs and restores assemblers only when no category is left, so the recipe needs a second category that assemblers have.
local military_science_recipe = data.raw["recipe"]["military-science-pack"]
if military_science_recipe and military_science_recipe.categories
    and containsValue(military_science_recipe.categories, "castra-forge")
    and containsValue(military_science_recipe.categories, "crafting")
    and not containsValue(military_science_recipe.categories, "advanced-crafting") then
    military_science_recipe.categories = table.deepcopy(military_science_recipe.categories)
    table.insert(military_science_recipe.categories, "advanced-crafting")
end

-- Add any missing "castra-<name>" categories to the forge's crafting categories
local forge_entity = data.raw["assembling-machine"]["forge"]
if forge_entity.crafting_categories then
    for _, category in pairs(data.raw["recipe-category"]) do
        if string.find(category.name, "castra-") and not containsValue(forge_entity.crafting_categories, category.name) then
            table.insert(forge_entity.crafting_categories, category.name)
        end
    end
end

table.insert(data.raw.lab["lab"].inputs, "battlefield-science-pack")
table.insert(data.raw.lab["biolab"].inputs, "battlefield-science-pack")

-- gates-progression also gates battlefield science in promethium and research-productivity
-- tech ingredients; see prototypes/technology-updates.lua for those changes.
if settings.startup["castra-prime-gates-progression"].value then
    -- Add lithium battery to railgun and railgun turret
    table.insert(data.raw["recipe"]["railgun"].ingredients, { type="item", name="lithium-battery", amount=5 })
    table.insert(data.raw["recipe"]["railgun-turret"].ingredients, { type="item", name="lithium-battery", amount=20 })

    -- Add lithium battery to the promethium-science-pack recipe
    table.insert(data.raw["recipe"]["promethium-science-pack"].ingredients, { type="item", name="lithium-battery", amount=1 })
end

-- Replace battery-mk3-equipment supercapacitor with lithium battery
for _, recipe in pairs(data.raw["recipe"]) do
    if recipe.name == "battery-mk3-equipment" then
        for _, ingredient in pairs(recipe.ingredients) do
            if ingredient.name == "supercapacitor" then
                ingredient.name = "lithium-battery"
            end
        end
    end
end

if mods["planet-muluna"] then
    -- Nerf electric-engine-unit-from-carbon time to x3 since it overshadows the normal lubricant recipe castra uses
    local recipe = data.raw["recipe"]["electric-engine-unit-from-carbon"]
    if recipe then
        recipe.energy_required = recipe.energy_required * 3
    end
end

if mods["modules-t4"] then
    -- Replace tungsten-carbide with millerite in the tier 4 speed module recipe if it exists
    local recipe = data.raw["recipe"]["speed-module-4"]
    if recipe then
        for _, ingredient in pairs(recipe.ingredients) do
            if ingredient.name == "tungsten-carbide" then
                ingredient.name = "millerite"
            end
        end
    end
end

local function get_surface_condition(recipe, condition_type)
    if recipe.surface_conditions then
        for _, condition in pairs(recipe.surface_conditions) do
            if condition.property == condition_type then
                return condition
            end
        end
    end
    -- If the condition doesn't exist, add it and return it
    local new_condition = { property = condition_type }
    table.insert(recipe.surface_conditions, new_condition)
    return new_condition
end

-- Limit rocket-fuel-sulfur recipe to >= 255 K if cerys is installed.
-- NOTE: "temperature" is a Cerys-defined surface property, not vanilla. If Castra's temperature
-- defaults below 255 (because we don't define it), this condition could block the recipe on
-- Castra itself. Unconfirmed in practice — if reports emerge, fix is to add a temperature
-- surface property to Castra's planet definition when Cerys is installed.
if mods["Cerys-Moon-of-Fulgora"] then
    local recipe = data.raw["recipe"]["rocket-fuel-sulfur"]
    if recipe then
        if not recipe.surface_conditions then
            recipe.surface_conditions = {}
        end
        local temperature_condition = get_surface_condition(recipe, "temperature")
        if temperature_condition.min == nil or temperature_condition.min < 255 then
            temperature_condition.min = 255
        end
    end
end
