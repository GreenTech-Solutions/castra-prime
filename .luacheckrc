-- Runs on top of the base config of factorio-mod-tools (lua/luacheckrc.lua), which sets std, the Factorio globals and
-- allow_defined_top: add to its tables here.
-- data-stage helpers of __base__ that the prototypes use as globals
for _, name in ipairs({
  "belt_reader_gfx", "biterattackanimation", "circuit_connector_definitions", "default_circuit_wire_max_distance",
  "item_tints", "make_rotated_animation_variations_from_sheet", "pipecoverspictures", "small_biter_scale",
  "small_biter_tint1", "small_biter_tint2", "tile_variations_template_with_transitions",
  "transport_belt_circuit_wire_max_distance", "transport_belt_connector_frame_sprites", "volume_multiplier",
  "water_tile_type_names",
}) do
  read_globals[#read_globals + 1] = name
end
-- Inherited code, left as it is until the code review of the mod: unused values, shadowing, whitespace
for _, code in ipairs({ "211", "212", "213", "311", "421", "611", "612", "614" }) do
  ignore[#ignore + 1] = code
end
-- research_progress, researched, enabled and saved_progress are writable, the std marks game read-only
files["control.lua"] = { ignore = { "122" } }
files["castra-cache.lua"] = { ignore = { "122" } }
