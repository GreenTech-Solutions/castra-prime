local planet_map_gen = {}

planet_map_gen.castra = function()
  return
  {
    aux_climate_control = true,
    property_expression_names = {},
    autoplace_controls =
    {
      ["millerite"] = {},
      ["gunpowder"] = {},
      ["hydrogen-sulfide-vent"] = {},
      ["copper-ore"] = {},
      ["stone"] = {},
      ["uranium-ore"] = {},
      ["rocks"] = {}
    },
    autoplace_settings =
    {
      ["tile"] =
      {
				treat_missing_as_default = false,
        settings =
        {
          --["red-desert-0"] = {},
          ["castra-plains"] = {},
          ["red-desert-1"] = {},
          ["red-desert-2"] = {},
          ["red-desert-3"] = {}, 
          ["nuclear-ground"] = {},
          ["light-oil-ocean-deep"] = {},
          ["light-oil-ocean-shore"] = {}
        }
      },
      ["decorative"] =
      {
				treat_missing_as_default = false,
        settings =
        {
          ["dark-mud-decal"] = {},
          ["light-mud-decal"] = {},
          ["cracked-mud-decal"] = {},
          ["red-desert-decal"] = {},
          ["sand-decal"] = {},
          ["sand-dune-decal"] = {},
          ["red-pita"] = {},
          ["red-croton"] = {},
          ["brown-fluff"] = {},
          ["brown-fluff-dry"] = {},
          ["red-desert-bush"] = {},
          ["white-desert-bush"] = {},
          ["garballo-mini-dry"] = {},
          --["garballo"] = {},
          --["green-bush-mini"] = {},
          ["medium-rock"] = {},
          ["small-rock"] = {},
          ["tiny-rock"] = {},
          ["medium-sand-rock"] = {},
          ["small-sand-rock"] = {}
        }
      },
      ["entity"] =
      {
				treat_missing_as_default = false,
        settings =
        {
          ["millerite"] = {},
          ["gunpowder"] = {},
          ["hydrogen-sulfide-vent"] = {},
          ["copper-ore"] = {},
          ["stone"] = {},
          ["uranium-ore"] = {},
          ["big-sand-rock"] = {},
          ["huge-rock"] = {},
          ["big-rock"] = {},
        }
      }
    }
  }
end

return planet_map_gen
