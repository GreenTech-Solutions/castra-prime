local castra = data.raw["planet"]["castra"]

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

data.raw.planet["castra"].platform_surface_render_parameters = util.table.deepcopy(data.raw.planet["nauvis"].platform_surface_render_parameters)
data.raw.planet["castra"].platform_surface_render_parameters.platform_backdrop =
{
  emission_scales_with_shadow = false,
  radius = 680,
  rotation_seconds = data.raw.planet["nauvis"].platform_surface_render_parameters.platform_backdrop.rotation_seconds * 2.57,
  light_radius = data.raw.planet["nauvis"].platform_surface_render_parameters.platform_backdrop.light_radius * 1,
  cloudiness = 0.6,
  surface_vertical_offset = 0.1,
  cloud_vertical_offset = 0.05,
  specular_intensity = 1,
  atmosphere_color = {0.053, 0.060, 0.03715, 0.1},
  cloud_flow_intensity = 0.8,
  cloud_panning_rate = -0.01,
  planet_axis = {-37.0, 18.0},
  planet_axis_deviation_amplitude = {10.0, 10.0},
  planet_axis_deviation_seconds = {890.5/0.6, 753.7/0.6},
  position = {-680, 601},
  parallax_strength = {0.95, 0.95},
  light_direction = {-0.42, 0.23, 0.67},
  light_intensity_contrast = 0.3,
  light_radius = 13.9,
  planet_surface =
  {
    filename = "__castra-prime-assets__/graphics/space/castra.png",
    width = 2048,
    height = 1024
  },
  planet_normal = nil,
  planet_reflectivity =
  {
    filename = "__castra-prime-assets__/graphics/space/castra-reflectivity.png",
    width = 2048,
    height = 1024
  },
  global_cloud =
  {
    filename = "__castra-prime-assets__/graphics/space/castra-cloud.png",
    width = 2048,
    height = 1024
  },
  global_cloud_normal =
  {
    filename = "__castra-prime-assets__/graphics/space/castra-cloud-normal.png",
    width = 2048,
    height = 1024
  },
  global_cloud_flow =
  {
    filename = "__castra-prime-assets__/graphics/space/castra-cloud-flow.png",
    width = 2048,
    height = 1024
  }
}