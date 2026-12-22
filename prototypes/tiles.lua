local tile_graphics = require("__base__/prototypes/tile/tile-graphics")
local tile_spritesheet_layout = tile_graphics.tile_spritesheet_layout

local function transition_masks()
  return {
    mask_spritesheet = "__base__/graphics/terrain/masks/transition-1.png",
    mask_layout =
    {
      scale = 0.5,
      inner_corner =
      {
        count = 8,
      },
      outer_corner =
      {
        count = 8,
        x = 64*9
      },
      side =
      {
        count = 8,
        x = 64*9*2
      },
      u_transition =
      {
        count = 1,
        x = 64*9*3
      },
      o_transition =
      {
        count = 1,
        x = 64*9*4
      }
    }
  }
end

data.raw["tile"]["nuclear-ground"].autoplace = {
    probability_expression = 'max(expression_in_range_base(-10, 0.25, 0.45, 0.3),\z
                                               expression_in_range_base(0.4, -10, 0.45, 0.25)) + noise_layer_noise(6)'
}

table.insert(water_tile_type_names, "light-oil-ocean-deep")

-- Copy the oil-ocean-deep and make light-oil-ocean-deep
local light_oil_ocean_deep = table.deepcopy(data.raw["tile"]["oil-ocean-deep"])
light_oil_ocean_deep.subgroup = "castra-tiles"
light_oil_ocean_deep.name = "light-oil-ocean-deep"
light_oil_ocean_deep.fluid = "light-oil"
light_oil_ocean_deep.autoplace = {
    probability_expression =
    "90 * fulgora_oil_mask * water_base(fulgora_coastline - 50 - fulgora_coastline_drop / 0.8, 1000)"
}
light_oil_ocean_deep.effect = "light-oil-deep"
light_oil_ocean_deep.effect_color = { 255, 235, 105 }
light_oil_ocean_deep.effect_color_secondary = {255, 235, 103}
light_oil_ocean_deep.map_color = { 255/256, 235/256, 103/256 }
light_oil_ocean_deep.variants = tile_variations_template_with_transitions(
    "__castra-prime-assets__/graphics/terrain/light-oil-ocean-deep.png",
    {
        max_size = 4,
        [1] = { weights = { 0.085, 0.085, 0.085, 0.085, 0.087, 0.085, 0.065, 0.085, 0.045, 0.045, 0.045, 0.045, 0.005, 0.025, 0.045, 0.045 } },
        [2] = { probability = 1, weights = { 0.018, 0.020, 0.015, 0.025, 0.015, 0.020, 0.025, 0.015, 0.025, 0.025, 0.010, 0.025, 0.020, 0.025, 0.025, 0.010 }, },
        [4] = { probability = 0.1, weights = { 0.018, 0.020, 0.015, 0.025, 0.015, 0.020, 0.025, 0.015, 0.025, 0.025, 0.010, 0.025, 0.020, 0.025, 0.025, 0.010 }, },
    }
)

local light_oil_ocean_effect =  {
    type = "tile-effect",
    name = "light-oil-deep",
    shader = "water",
    water =
    {
      shader_variation = "oil",
      noise_textures =
      {
        {
          filename = "__castra-prime-assets__/graphics/terrain/light-oilNoise.png",
          size = 512,
          color_channels = 3
        },
        --gradient map for thin film effect
        {
          filename = "__space-age__/graphics/terrain/oilGradient.png",
          width = 512,
          height = 32,
          color_channels = 3
        }
      },
      image_textures =
      {
        {
          filename = "__space-age__/graphics/terrain/oil-ocean-deep-shader.png"
        },
        --specular highligts
        {
          filename = "__castra-prime-assets__/graphics/terrain/light-oil-ocean-deep-spec.png"
        },
      },

      specular_lightness = {235, 235, 103}, --Luminance of specular map (rainbow lightness)
      foam_color = {255, 235, 103}, --Modifies hue of specular light (rainbow tint)
      foam_color_multiplier = 0.500, -- Multiplies foam_color (rainbow saturation)

      animation_speed = 20.000, --Wave animation duration. Higher is slower.
      animation_scale = 1, --Rainbow effect intensity

      dark_threshold = 0.5, --Rainbow effect noise scale. Higher covers more surface with rainbows.
      reflection_threshold = 2, --Shadow map scale. Higher is smaller.
      specular_threshold = 0, --Unused for oil shader
      tick_scale = 1.000, --Multiplies animation_speed by this factor of the current UPS

      near_zoom = 0.063, --Threshold: Zooming in closer than this will swap to the first of 2 values for the above effect settings.
      far_zoom = 0.063, --Threshold: Zooming out farther than this will swap to the second of 2 values for the above effect settings.
    }
  }

  local castra_sand_oil_transitions =
{
  {
    to_tiles = water_tile_type_names,
    transition_group = water_transition_group_id,

    background_layer_group = "water",
    background_layer_offset = -5,
    masked_background_layer_offset = 1,
    offset_background_layer_by_tile_layer = false,

    spritesheet = "__castra-prime-assets__/graphics/terrain/castra-rock-slab-transition.png",
    layout = tile_spritesheet_layout.transition_16_16_16_4_8_short,
    background_enabled = false,
    effect_map_layout =
    {
      spritesheet = "__space-age__/graphics/terrain/effect-maps/water-fulgora-sand-mask.png",
      inner_corner_tile_height = 2,
      outer_corner_tile_height = 2,
      side_tile_height = 2,
      u_transition_tile_height = 2,
      o_transition_count = 1
    },
    background_mask_layout = tile_spritesheet_layout.simple_white_mask
  },
  {
    to_tiles = out_of_map_tile_type_names,
    transition_group = out_of_map_transition_group_id,

    background_layer_offset = 1,
    background_layer_group = "zero",
    offset_background_layer_by_tile_layer = true,

    spritesheet = "__space-age__/graphics/terrain/out-of-map-transition/fulgora-out-of-map-transition.png",
    layout = tile_spritesheet_layout.transition_4_4_8_1_1,
    overlay_enabled = false
  }
}

  local castra_plains_transitions = {
  {
    to_tiles = water_tile_type_names,
    transition_group = water_transition_group_id,

    background_layer_group = "water",
    background_layer_offset = -5,
    masked_background_layer_offset = 1,
    offset_background_layer_by_tile_layer = false,

    spritesheet = "__castra-prime-assets__/graphics/terrain/castra-plains-transition.png",
    layout = tile_spritesheet_layout.transition_16_16_16_4_8_short,
    background_enabled = false,
    effect_map_layout =
    {
      spritesheet = "__space-age__/graphics/terrain/effect-maps/water-fulgora-sand-mask.png",
      inner_corner_tile_height = 2,
      outer_corner_tile_height = 2,
      side_tile_height = 2,
      u_transition_tile_height = 2,
      o_transition_count = 1
    },
    background_mask_layout = tile_spritesheet_layout.simple_white_mask
  },
  {
    to_tiles = out_of_map_tile_type_names,
    transition_group = out_of_map_transition_group_id,

    background_layer_offset = 1,
    background_layer_group = "zero",
    offset_background_layer_by_tile_layer = true,

    spritesheet = "__space-age__/graphics/terrain/out-of-map-transition/fulgora-out-of-map-transition.png",
    layout = tile_spritesheet_layout.transition_4_4_8_1_1,
    overlay_enabled = false
  }
}

  local light_oil_ocean_shore = table.deepcopy(data.raw["tile"]["fulgoran-dunes"])
  light_oil_ocean_shore.subgroup = "castra-tiles"
  light_oil_ocean_shore.name = "light-oil-ocean-shore"
  --light_oil_ocean_shore.factoriopedia_alternative = "tan-dirt-4"
  light_oil_ocean_shore.map_color = { 212/256, 202/256, 155/256 }
  light_oil_ocean_shore.autoplace = {
    probability_expression =
    "(90 * fulgora_oil_mask * water_base(fulgora_coastline - 48 - fulgora_coastline_drop / 0.8, 900))"
  }
  light_oil_ocean_shore.variants =
    {
      transition = transition_masks(),
      material_background =
      {
        picture = "__castra-prime-assets__/graphics/terrain/castra-dunes.png",
        line_length = 4,
        count = 16,
        scale = 0.5
      },
      material_texture_width_in_tiles = 10,
      material_texture_height_in_tiles = 7
    }
  light_oil_ocean_shore.transitions = castra_sand_oil_transitions
  light_oil_ocean_shore.transitions_between_transitions = fulgora_sand_transitions_between_transitions


  local castra_plains = table.deepcopy(data.raw["tile"]["fulgoran-dunes"])
  castra_plains.subgroup = "castra-tiles"
  castra_plains.name = "castra-plains"
  --castra_plains.factoriopedia_alternative = "beige-dirt-6"
  castra_plains.layer = 8
  castra_plains.map_color = { 147/256, 143/256, 127/256 }
  castra_plains.variants =
    {
      transition = transition_masks(),
      material_background =
      {
        picture = "__castra-prime-assets__/graphics/terrain/castra-plains.png",
        line_length = 4,
        count = 16,
        scale = 0.5
      },
      material_texture_width_in_tiles = 10,
      material_texture_height_in_tiles = 7
    }
    castra_plains.transitions = castra_plains_transitions
    castra_plains.transitions_between_transitions = fulgora_sand_transitions_between_transitions
    


data:extend({ light_oil_ocean_deep })
data:extend({ light_oil_ocean_effect })
data:extend({ light_oil_ocean_shore })
data:extend({ castra_plains })


-- Add { data = 0 } to all tiles absorptions_per_second
for _, tile in pairs(data.raw.tile) do
    if tile.absorptions_per_second then
        tile.absorptions_per_second.data = 0
    else
        tile.absorptions_per_second = { data = 0 }
    end
end