-- configuration for each field may be found
-- here: <https://github.com/vahrina/hide-huds/tree/main/pacific>
return {
	IdleSeconds = 3,
	TickFrames = 2,
	RebindSeconds = 10,
	FadeInSeconds = 0.35,
	FadeOutSeconds = 0.55,
	Debug = false,

	HotbarClasses = {
		"PDP_HotbarHUD_C",
	},
	HealthClasses = {
		"UMG_PlayerStatus_C",
	},
	MissionClasses = {
		"UMG_Missions_Main_C",
	},
	AlwaysHide = {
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
