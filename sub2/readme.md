## what hides

> for subnautica 2, default public version @ dec 3, 2026 - [build 26960618](https://steamdb.info/patchnotes/26960618/)/0.2.0.1-141370

| element | shows when |
|---|---|
| build number | hidden forever (be gone!) |
| hotbar | switching slots or pressing hotbar keys |
| health, food, water, oxygen, depth | below a certain threshold, see [config](#config) |
| center crosshair | any tool in hand + standing still for `StillSeconds` |
| tadpole health / battery / heat | below full, or for `TadpoleIdleSeconds` after a change |

## requirements

[ue4ss](https://www.nexusmods.com/subnautica2/mods/36) is required. `dwmapi.dll` must sit next to `Subnautica2-Win64-Shipping.exe`:

```console
Subnautica2/Subnautica2/Binaries/Win64/
├── Subnautica2-Win64-Shipping.exe
├── dwmapi.dll
└── ue4ss
    └── Mods
        └── SaveMyOled
            └── Scripts
                ├── widgets
                ├── config.lua
                ├── context.lua
                ├── hud.lua
                └── main.lua
```

make sure that `mods.txt` (`Subnautica2/Binaries/Win64/ue4ss/Mods/`) includes the mod:

```console
CheatManagerEnablerMod : 0
ConsoleCommandsMod : 0
ConsoleEnablerMod : 0
SplitScreenMod : 0
LineTraceMod : 0
BPML_GenericFunctions : 0
BPModLoaderMod : 0
SaveMyOled : 1
; Built-in keybinds, do not move up!
Keybinds : 1
```

or create an empty `enabled.txt` inside the `SaveMyOled` directory if load order doesn't matter:

```console
ue4ss/Mods/SaveMyOled
├── Scripts
└── enabled.txt
```

## config

you may find the configuration in `Subnautica2/Subnautica2/Binaries/Win64/ue4ss/Mods/SaveMyOled/Scripts/config.lua` - restart the game after changing values (or via `ue4ss` ingame through the "reload mods" button)

widgets that will be hidden by default consist of:
- `BuildNumber`
- `Health`
- `Food`
- `Water`
- `Oxygen`
- `Background`*
- `Depth`
- `Quickslot`
- `Tadpole`

> *`Background` means the dark plate behind the radial bars for food, oxygen, thirst; health

most widgets timings can be configured as well:

| key | type | desc |
|---|---|---|
| `TickFrames` | `int` | how often the hud will be updated |
| `IdleSeconds` | `int` | how long until all hidden elements disappear |
| `ReticleIdleSeconds` | `int` | how long until center crosshair fades after no mouse look |
| `ReticleFadeInSeconds`/`ReticleFadeOutSeconds` | `float` | crosshair fade times (`0` = instant) |
| `FadeInSeconds`/`FadeOutSeconds` | `float` | fade time in seconds, `0` = instant |
| `PeekKey` | `string` | key to reveal the hud, uses [unreal key](https://unrealcommunity.wiki/list-of-key/gamepad-input-names-j9c5mqou) names |
| `ShowWhilePda` | `bool` | show everything while the pda is open |
| `Health`/`Food`/`Water`/`Oxygen` | `float` | bars stay up while below this fraction (0-1) |
| `Depth` | `int` | depth meter will reveal below the value |
| `Debug` | `bool` | print binds and visibility fights to the ue4ss console |
