## what hides

> for pacific drive, default public version @ feb 23, 2026 - [build 21896301](https://steamdb.info/patchnotes/21896301/)/1.0.2d

| element | shows when |
|---|---|
| kick prompt | hidden forever |
| hotbar | equip / slot change |
| health | damage / heal |
| missions | holding tab |

## requirements

[ue4ss v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) is required. `dwmapi.dll` must sit next to `PenDriverPro-Win64-Shipping.exe`:

```console
Pacific Drive/PenDriverPro/Binaries/Win64/
├── PenDriverPro-Win64-Shipping.exe
├── dwmapi.dll
└── ue4ss
    └── Mods
        └── SaveMyOled
            └── Scripts
                ├── config.lua
                └── main.lua
```

make sure that `mods.txt` (`PenDriverPro/Binaries/Win64/ue4ss/Mods/`) includes the mod:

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

you may find the configuration in `PenDriverPro/Binaries/Win64/ue4ss/Mods/SaveMyOled/Scripts/config.lua` - restart the game after changing values (or via `ue4ss` ingame through the "reload mods" button if you're on a dev build)

| key | type | desc |
|---|---|---|
| `IdleSeconds` | `int` | how long until hotbar / health fade out |
| `PollMs` | `int` | how often the hud will be updated (ms) |
| `RebindMs` | `int` | how often widgets are rediscovered (ms) |
| `FadeInSeconds`/`FadeOutSeconds` | `float` | fade time in seconds, `0` = instant |
| `Debug` | `bool` | print binds and show/hide to the ue4ss console |

class lists (`HotbarClasses`, `HealthClasses`, `MissionClasses`, `AlwaysHide`, `RequireSubstring`, `ExcludeSubstrings`) are usually left alone
