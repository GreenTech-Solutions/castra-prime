data:extend (
{
    {
        type = "ambient-sound",
        name = "castra-hero-track",
        title = "Castra",
        planets = {"castra"},
        track_type = "hero-track",
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/Castra-hero.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "castra-1-reloader",
        title = "Reloader",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/Castra-1_reloader.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "2",
        title = "NIN 2",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/2.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "7",
        title = "NIN 7",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/7.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "14",
        title = "NIN 14",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/14.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "15",
        title = "NIN 15",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/15.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "20",
        title = "NIN 20",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/20.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "21",
        title = "NIN 21",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/21.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "28",
        title = "NIN 28",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/28.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "33",
        title = "NIN 33",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/38.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "40",
        title = "NIN 40",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/40.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "44",
        title = "NIN 44",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/44.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "45",
        title = "NIN 45",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/45.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "48",
        title = "NIN 48",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/48.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "52",
        title = "NIN 52",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/52.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "61",
        title = "NIN 61",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/61.ogg"
        }
    },
    {
        type = "ambient-sound",
        name = "64",
        title = "NIN 64",
        planets = {"castra"},
        track_type = "main-track",
        weight = 10,
        sound = {
            volume = 1.0,
            filename = "__castra-prime-assets__/sounds/music/NIN/64.ogg"
        }
    },
}
)

data.raw.planet["castra"].persistent_ambient_sounds = {
base_ambience = { filename = "__base__/sound/world/world_base_wind.ogg", volume = 0.3 },
    wind = {
        sound = {
            filename = "__base__/sound/wind/wind.ogg",
            volume = 1,
            speed = 0.5
        }
    },
    crossfade =
    {
        order = { "wind", "base_ambience" },
        curve_type = "cosine",
        from = { control = 0.35, volume_percentage = 0.0 },
        to = { control = 2, volume_percentage = 100.0 }
    }
}
