-- SaveMyOled / Pacific Drive
-- Hotbar shows on equip. Health shows on damage/heal. Separate idle.
return {
    IdleSeconds = 3.0,

    PollMs = 100,
    RebindMs = 5000,

    -- hotbar only (equip)
    HotbarClasses = {
        "PDP_HotbarHUD_C",
    },

    -- health / rad cluster only (damage/heal)
    HealthClasses = {
        "UMG_PlayerStatus_C",
    },

    RequireSubstring = "PDP_PlayerHUD_Main",

    ExcludeSubstrings = {
        "PlayerMenu",
        "Inventory",
        "Garage",
        "RunPlanner",
        "Console",
        "UE4SS",
    },
}
