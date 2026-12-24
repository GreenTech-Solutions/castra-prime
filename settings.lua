
-- settings.lua
data:extend({
    {
        type = "bool-setting",
        name = "castra-prime-disable-artillery",
        setting_type = "startup",
        default_value = false,
        order = "a"
    },
    {
        type = "bool-setting",
        name = "castra-prime-buffed-forge",
        setting_type = "startup",
        default_value = false,
        order = "b"
    },
    {
        type = "bool-setting",
        name = "castra-prime-forge-glow",
        setting_type = "startup",
        default_value = true,
        order = "b"
    },
    {
        type = "bool-setting",
        name = "castra-prime-gates-progression",
        setting_type = "startup",
        default_value = true,
        order = "b"
    },
    {
        type = "bool-setting",
        name = "castra-prime-hide-research-msg",
        setting_type = "runtime-global",
        default_value = true,
        order = "b"
    },
    {
        type = "double-setting",
        name = "castra-prime-research-rate-multiplier",
        setting_type = "runtime-global",
        default_value = 1.0,
        minimum_value = 0.01,
        maximum_value = 100.0,
        order = "c"
    },
    {
        type = "int-setting",
        name = "castra-prime-repeatable-research-limit",
        setting_type = "runtime-global",
        default_value = 5,
        minimum_value = 0,
        order = "c-a"
    },
    {
        type = "int-setting",
        name = "castra-prime-artillery-range-limit",
        setting_type = "runtime-global",
        default_value = 2,
        minimum_value = 0,
        order = "c-b"
    },
    {
        type = "string-setting",
        name = "castra-prime-new-bases",
        setting_type = "runtime-global",
        default_value = "map",
        allowed_values = { "map", "on", "off" },
        order = "c-c"
    },
    {
        type = "string-setting",
        name = "castra-prime-banned-technologies",
        setting_type = "runtime-global",
        default_value = "",
        allow_blank = true,
        auto_trim = true,
        order = "d"
    },
    {
        type = "bool-setting",
        name = "castra-prime-disable-enemy-nukes",
        setting_type = "startup",
        default_value = false,
        order = "c"
    },
    {
        type = "bool-setting",
        name = "castra-prime-disable-land-mines",
        setting_type = "startup",
        default_value = false,
        order = "c"
    },
    {
        type = "bool-setting",
        name = "castra-prime-extend-data-spoilage",
        setting_type = "startup",
        default_value = false,
        order = "c"
    },
    {
        type = "bool-setting",
        name = "castra-prime-nerf-enemy-bases",
        setting_type = "startup",
        default_value = false,
        order = "c"
    },
    {
        type = "bool-setting",
        name = "castra-prime-nauvis-nukes",
        setting_type = "startup",
        default_value = false,
        order = "d"
    },
    {
        type = "bool-setting",
        name = "castra-prime-buff-equipment",
        setting_type = "startup",
        default_value = false,
        order = "d"
    }
})

