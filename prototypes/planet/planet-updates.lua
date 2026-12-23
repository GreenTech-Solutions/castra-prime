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

if not castra.platform_surface_render_parameters then
    local nauvis = data.raw["planet"]["nauvis"]
    if nauvis and nauvis.platform_surface_render_parameters and nauvis.platform_surface_render_parameters.platform_backdrop then
        -- Space Age sets these for its planets in data-updates, so the copy can't be made earlier
        castra.platform_surface_render_parameters = table.deepcopy(nauvis.platform_surface_render_parameters)
        local backdrop = castra.platform_surface_render_parameters.platform_backdrop
        backdrop.planet_surface = {
            filename = "__castra-prime-assets__/graphics/planet/castra-surface.png",
            width = 2048,
            height = 1024
        }
        backdrop.planet_normal = {
            filename = "__castra-prime-assets__/graphics/planet/castra-surface-normal.png",
            width = 2048,
            height = 1024
        }
        backdrop.global_cloud = {
            filename = "__castra-prime-assets__/graphics/planet/castra-cloud.png",
            width = 2048,
            height = 1024
        }
        backdrop.global_cloud_normal = {
            filename = "__castra-prime-assets__/graphics/planet/castra-cloud-normal.png",
            width = 2048,
            height = 1024
        }
        backdrop.global_cloud_flow = {
            filename = "__castra-prime-assets__/graphics/planet/castra-cloud-flow.png",
            width = 2048,
            height = 1024
        }
        backdrop.planet_reflectivity = nil
        backdrop.specular_intensity = 0
        backdrop.cloudiness = 0.8
        backdrop.atmosphere_color = { 0.07, 0.05, 0.028, 0.1 }
        backdrop.planet_axis = { -12, 9 }
    end
end
