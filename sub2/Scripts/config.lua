-- configuration for each field may be found
-- here: <https://github.com/vahrina/hide-huds/tree/main/sub2>
return {
	Widgets = {
		BuildNumber = true,
		Health = true,
		Food = true,
		Water = true,
		Oxygen = true,
		Background = true,
		Depth = true,
		Quickslots = true,
		Biomod = true,
		Team = true,
		Compass = true,
		BasePower = true,
		Reticle = true,
		ToolHints = true,
		Tadpole = true,
	},
	TickFrames = 1,
	IdleSeconds = 3,
	-- tool keybind prompts (e.g. Toggle Lights) fade after this many seconds
	PromptIdleSeconds = 3,
	-- tadpole / seafrog gauges stay up this long after a value change
	TadpoleIdleSeconds = 6,
	-- seconds standing still (no mouse look) before center crosshair appears
	ReticleStillSeconds = 2,
	ReticleFadeInSeconds = 0.45,
	ReticleFadeOutSeconds = 0.5,
	PowerIdleSeconds = 10,
	FadeInSeconds = 0.15,
	FadeOutSeconds = 0.35,
	PeekKey = "LeftAlt",
	ShowWhilePda = true,
	Health = 0.7,
	Food = 0.5,
	Water = 0.5,
	Oxygen = 0.7,
	Depth = 150,
	Debug = false,
}
