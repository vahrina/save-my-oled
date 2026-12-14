## what hides

> for terraria, default public version @ dec 1 - [build](https://steamdb.info/patchnotes/27049944/)/v1.4.4.9
> in conjunction with tmodloader, default public version @ dec 1 - [build](https://steamdb.info/patchnotes/27054496/)/v2026.10.3.1

| element | shows when |
|---|---|
| hotbar | switching slots, hotbar keys or scrolling |
| hearts / mana | not at full health or just got hit, fades in and out |
| minimap | any activity, always shown with the overlay map (`mapstyle 1`) |
| info / builder accessories, radial hotbars | any activity |
| calamity flight | flying or wing time not full |
| calamity stealth | rogue stealth not full |
| calamity rage / adrenaline | any activity |

opening the inventory, fullscreen map or scrolling brings everything back

full layer list in [ui_list.md](ui_list.md)

## building

1. clone into `Documents\My Games\Terraria\tModLoader\ModSources\SaveMyOled`, without no repo/history if you prefer:

```ps1
git clone --depth 1 --filter=blob:none --sparse https://github.com/vahrina/save-my-oled.git tmp
git -C tmp sparse-checkout set terraria
mv .\tmp\terraria\ '.\Documents\My Games\Terraria\tModLoader\ModSources\SaveMyOled'
```

2. **start tModLoader once**, so it creates `ModSources\tModLoader.targets`
3. either build in game (workshop > develop mods > build) or run `dotnet build` in the `ModSources\SaveMyOled` directory

in both cases, building in game or through dotnet, the `.tmod` ends up in `Documents\My Games\Terraria\tModLoader\Mods`, enable it in the mods menu when done
