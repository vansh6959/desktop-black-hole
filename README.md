# Desktop Black Hole

A black hole that lives on your Windows desktop. It bends the light of your real, live screen, slows down time near its edge, and can swallow your windows.

![The black hole in its different looks](preview.png)

## What it does

| Shortcut | Action |
|---|---|
| Ctrl+Alt+B | Show or hide the black hole |
| Ctrl+Alt+F | Fall inside |
| Ctrl+Alt+Shift+F | Endless fall |
| Ctrl+Alt+C | Creation: a dying star becomes a black hole |
| Ctrl+Alt+D | Mirror Dimension |
| Ctrl+Alt+X | End of the World: the hole eats the whole screen |
| Ctrl+Alt+M | Mute |
| Esc | Stop a full-screen scene |
| Ctrl+Alt+Q | Quit |

Throw a window into the hole and it stretches and vanishes. The app asks before it closes anything.

![Falling in](preview-fall.png)

## Build

You need Windows 10 version 2004 or newer, a dedicated graphics card, and the Visual Studio C++ Build Tools.

```powershell
./build.ps1
```

This creates `build\BlackHole.exe`.

## Folders

- `src`: the app (C++ and HLSL, Direct3D 11)
- `city`, `sounds`: data built into the app
- `film`: Blender scripts for a Mirror Dimension short film, still in progress
- `layouts`: early design pictures
- `archive`: source of older versions

The film's models, textures, recordings and scenes are not in this repository, so the film scripts will not run from a fresh clone. `CREDITS.md` lists where most of them come from.

## Credits

See [CREDITS.md](CREDITS.md).
