-- SaveMyOled / Pacific Drive
-- Hotbar shows on equip. Health shows on damage/heal. Separate idle.
-- Fade timing matches sub2 (FadeInSeconds / FadeOutSeconds).
return {
    IdleSeconds = 3.0,

    PollMs = 33,
    RebindMs = 5000,
    FadeInSeconds = 0.35,
    FadeOutSeconds = 0.55,

    -- hotbar only (equip)
    HotbarClasses = {
        "PDP_HotbarHUD_C",
    },

    -- health / rad cluster only (damage/heal)
    HealthClasses = {
        "UMG_PlayerStatus_C",
    },

    -- top-right objectives — hidden while collapsed, visible while expanded
    MissionClasses = {
        "UMG_Missions_Main_C",
    },

    -- always opacity 0 (never show)
    AlwaysHide = {
        -- bottom-right kick prompt (child of UMG_GenericActionPrompt)
        { class = "UMG_GenericActionPrompt_C", child = "Kick" },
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
