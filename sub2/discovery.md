# sn2 discovery

live findings from stable SN2 + UE4SS v4.0.0, filled from `HideHudDiscovery` dumps (2026-12-04). HideHud binds only to names listed here

status: **done**, items marked *verify* get confirmed while building their phase

visibility enum: `0` Visible, `1` Collapsed, `2` Hidden, `3` HitTestInvisible, `4` SelfHitTestInvisible

live instances always live under `/Engine/Transient.`, anything under `/Game/...:WidgetTree.` is a blueprint template and must be skipped

## hud root

- `WBP_MainScreen_C` (game instance owned) holds everything
  - `WBP_TopHud_C` vitals, quickslots, base power, notifications, team list
  - `WBP_HUDScreen_C` biomods, compass, depth meter, hover info, temperature, ping
    - direct user widget children: `SN2PingScreenWidget`, `WBP_ActiveBioAbilities`, `WBP_BiomodInstalled`, `WBP_Compass`, `WBP_DepthMeter`, `WBP_HUD_PlayerTemperature`, `WBP_HoverTargetInfo`, `WBP_EdgeOfWorldHUD (WBP_OutOfBoundsHUD_C)`, `WBP_ProximityTextPopup`
  - `WBP_DebugInfoHud_C` build number
  - `WBP_PDAScreen_C` pda, created on first open
- player: `BP_Character_01_C` (pawn), `BP_SN2PlayerController_C`

## build watermark

- `WBP_BuildNumber_C`, path `WBP_MainScreen_C.WidgetTree.WBP_DebugInfoHud_C.WidgetTree.WBP_BuildNumber`
- default vis `4`
- no `WBP_Watermark` / `VersionInfo` widget exists in this build

## vitals

hud: `WBP_TopHud_C > WBP_HUD_RadialBars (WBP_HUD_RadialBars_C)`, one `WBP_RadialBar_Small_C` per vital

| vital | hud widget | attribute set (on pawn ASC `UWEAbilitySystemComponent`) | current / max |
|---|---|---|---|
| health | `WBP_RadialBar_Health` | `UWEHealthAttributeSet` | `Health` / `MaxHealth` |
| food | `WBP_RadialBar_Food` | `UWESurvivalAttributeSet` | `Food` / `MaxFood` |
| water | `WBP_RadialBar_Water` | `UWESurvivalAttributeSet` | `Water` / `MaxWater` |

- attributes are `FGameplayAttributeData` structs, generic dump could not read their fields. *verify* `set.Health.CurrentValue` in phase 2
- fallback: each bar's `Numeric_stat` text holds the value as 0-100 (seen `100`, `70`, `72`, ticking down live)
- oxygen: `WBP_HUD_RadialBars > Overlay_Oxygen` (plain `Overlay`), value `UWESurvivalAttributeSet.Oxygen` / `MaxOxygen`, its `TextBlock_Oxygen_Seconds` is seconds left, not a percentage
- dark plate behind all bars: `WBP_HUD_RadialBars > Overlay_22 > T_Icon_ResourceBarsBackground` (`Image`)
- confirmed live: `set.Health.CurrentValue` reads fine, pda open/close via `WBP_PDAScreen_C:IsActivated()` (pda screen only exists after first open, `Numeric_stat` flip covers before that)
- game has its own thresholds (`UWELow*ThresholdPct = 25`, `UWEHigh*ThresholdPct = 75`), not used

## quickslots

- hud widget: `WBP_TopHud_C > WBP_QuickSlotsBar (WBP_QuickSlotsBar_C)`, default vis `0`
  - children: `ToolBar > Slots (UWESimpleGrid) > WBP_QuickSlot_C` x6, plus `WBP_EquipmentAbilityBar` (tool abilities) and `Prompts`
- switch signal: pawn property `BP_SN2PlayerCharacter_C.NewTool` changes to the equipped tool actor (`null` -> `BP_SonicResonatorV2_C_...`)
- side effects on switch: a short `GE_GenericCooldown_C` (dur 1.0) appears in active effects, `WBP_ActiveAbility_C` entries get rebuilt
- per slot `ShowSelected` vis did not change on switch, not usable

## active biomod

- hud widget: `WBP_HUDScreen_C > WBP_ActiveBioAbilities (WBP_ActiveBioAbilities_C)`, entries are `WBP_ActiveBioAbility_C` (each has `CooldownText`)
- `WBP_RadialBar_Biomod` in the radial bars stays collapsed (`1`) the whole time, game self-hides it, leave alone
- cooldown source: gameplay effect on the pawn ASC
  - `GE_<Name>_ActiveBiomodCooldown_C` under `/Game/Blueprints/AbilitySystem/Effects/Biomods/Cooldowns/`
  - seen: `GE_ElectroStaticDischarge_ActiveBiomodCooldown_C`, `dur=10.0`, `StartWorldTime` readable
  - read via `ASC.ActiveGameplayEffects.GameplayEffects_Internal[i].Spec.Def` + `.Spec.Duration` + `.StartWorldTime`, now from `GameplayStatics:GetTimeSeconds(world)`
  - effect is removed when the cooldown ends, so "any def name containing `ActiveBiomodCooldown`" == cooldown running
- passive biomods (`GE_HardSkull_C`, `GE_SlowMetabolism_C`) are infinite effects under `Biomods/BioEffects/`, ignore
- reconfirmed 2026-12-06: cooldown effect present while running, gone after
- not biomod: `GE_FinsDash_Cooldown_C` (dur 5.0) is the fins dash, `GE_GenericCooldown_C` (dur 1.0) is tool switch

## depth meter

- `WBP_HUDScreen_C > WBP_DepthMeter (WBP_DepthMeter_C)`
- no current depth attribute or pawn property, value is read back from the first digit text inside the meter
- `SN2PlayerCharacter.SN2Depth_*` are fixed band limits (25 / 50 / 100 / 500 / 1500 / 3000 / 5000), not the current depth

## compass

- `WBP_HUDScreen_C > WBP_Compass (WBP_Compass_C)`, separate from the depth meter
- tree: `SizeBox_0 > Overlay_0 > Border_0 + SN2CompassStrip + Center`
- fading only `SN2CompassStrip` left `Border_0` / `Center` up; fade `Overlay_0`, then `Hidden` on outer as backup
- peek / pda only, no idle show

## resonator reticle

- `WBP_MainScreen_C > WBP_SonicResonatorReticle_C` (created on first equip), idle `vis=0 op=1`
- charge signal: `Sonic_side_left` / `Sonic_side_right` / `Arrow` go `Collapsed (1) -> SelfHitTestInvisible (4)`
- `Reticle_Center` stays Visible while equipped; hide whole reticle unless charging
- animations exist on the widget (`ReticleGrowth`, `ReticleColor`), ignore for v1

## base power

- `WBP_TopHud_C > WBP_HUD_BasePower (WBP_HUD_BasePower_C)`
- game collapses `MainOverlay` when not near a base (`vis=1`), shows it in base (`vis=4`)
- activity texts: `PowerGenerationText`, `PowerDrainText`, `StorageCapacity_Numbers`
- hide while those stay unchanged; show on any text change

## team list (multiplayer)

- `WBP_TopHud_C > WBP_TeamWidget (WBP_TeamWidget_C) > TeamMemberEntries > WBP_TeamMember_C`
- per member: `PlayerName`, `Platform` (xbox / pc icon), `SignalStrength`, `Icon_Health`, `Icon_Oxygen`, `DownedRoot`, `Audio`

## crosshair

- not found yet, no reticle / crosshair user widget in `WBP_HUDScreen_C`'s direct children
- tool reticles exist separately (`WBP_SonicResonatorReticle_C` under `WBP_MainScreen_C`, created on first equip)
- *todo*: dump the `WBP_HUDScreen_C` tree and diff while charging the resonator

## busy menus (pause idle / hide still-reticle)

- `ctx.busy` when mouse cursor shown (`bShowMouseCursor`) or known screens active: PDA, fabricator, builder, item exchange, refund, biolab, bioreactor
- pointing finger = `WBP_HoverTargetInfo` / `InteractionIcon` (world use prompt); hide whole HoverTargetInfo while busy so fabricator craft UI stays clean
- idle timers (hotbar, prompts, vitals pulse, base power, tadpole) pause while busy so they dont finish in the background

## pda / menus (force show)

- `WBP_PDAScreen_C` gets created on first open and stays alive after closing, vis unchanged, so existence is not a signal
- observed side effect of pda open: every radial bar flips `T_Icon` vis `4 -> 2` and `Numeric_stat` vis `2 -> 4` (icons swap to numbers), reverts on close
- *verify* in phase 2: `WBP_PDAScreen_C:IsActivated()` (CommonUI activatable), fallback the `Numeric_stat` flip on `WBP_RadialBar_Health`

## visibility fights

- unknown, *verify* per widget once hidden (watch whether the game writes vis back each frame)

## misc

- `UWEGameplayPlayerController.TimeSinceLastActionTriggered` resets on any input, possible generic activity source later
- `K2_GetComponentsByClass` returned nothing on the pawn, components were not listed (not needed)

## tadpole / seafrog gauges

- root: `WBP_TadpoleHUD_C` under `/Game/Blueprints/UI/Vehicle/` (live Transient while piloting)
- bars: `WBP_Tadpole_Attribute_RadialBar_C` named `WBP_Tadpole_Attribute_Health`, `WBP_Tadpole_Attribute_Energy`
- seafrog chassis adds heat/overheat radial (same class; name contains Heat/Temperature/Overheat) — textures `T_UI_Tadpole_HeatBar*`
- HideHud: fade each bar while full+stable; show `TadpoleIdleSeconds` (default 6) on change; heat treats empty/cool as full
