local castra = data.raw["planet"]["castra"]

if data.raw["surface-property"]["temperature"] then
    castra.surface_properties = castra.surface_properties or {}
    if castra.surface_properties.temperature == nil then
        castra.surface_properties.temperature = 288
    end
end

-- Remove any non existing decoratives from map gen settings
for key, _ in pairs(castra.map_gen_settings.autoplace_settings.decorative.settings) do
  if not data.raw["optimized-decorative"][key] or not data.raw["optimized-decorative"][key].autoplace then
    log("Removing non existing decorative from castra map gen settings: " .. key)
    castra.map_gen_settings.autoplace_settings.decorative.settings[key] = nil
  end
end

-- Remove any non existing entities from map gen settings
for key, _ in pairs(castra.map_gen_settings.autoplace_settings.entity.settings) do
  if (not data.raw["simple-entity"][key] or not data.raw["simple-entity"][key].autoplace) and not data.raw["resource"][key] then
    log("Removing non existing entity from castra map gen settings: " .. key)
    castra.map_gen_settings.autoplace_settings.entity.settings[key] = nil
  end
end
