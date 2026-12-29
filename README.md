# Banner Clash

A multiplayer medieval brawler for Windows. Blue fights Red with fists, swords, axes, lances and shields, on foot or on horseback, in third or first person.

## Play

Download the newest zip from [Releases](https://github.com/vazcooez/first-fight/releases/latest), unzip it and run `BannerClash.exe`. There is nothing to install. The file is not code-signed, so Windows SmartScreen may warn about it: choose **More info**, then **Run anyway**.

- **Practice against bots**: offline match.
- **Host a game**: your PC runs the match. Allow it through Windows Firewall when asked.
- **Join a game**: pick a game found on your network, or type the host's IP address.

Everyone needs the same version of the game.

**Over the internet:** the host's router must forward **UDP port 24642** to the host's PC. The game asks the router to do this by itself (UPnP). If the router refuses, forward the port by hand and give friends your public IP address. A VPN such as Tailscale or ZeroTier also works: join with the host's VPN address.

## Controls

| Key | Action |
|---|---|
| W A S D, Shift, Space | Move, sprint (gallop), jump |
| Ctrl | Dodge |
| Left mouse | Attack |
| F or middle mouse | Heavy attack. Kick with bare fists |
| Right mouse | Block. A block just before the hit is a parry |
| F while blocking with a shield | Shield bash, on foot only |
| E | Pick up, mount, dismount |
| G | Drop weapon |
| V | Switch between first and third person |
| Tab, T, Esc | Scores, chat, menu |

On a horse with a lance, hold right mouse at speed to couch it. A couched hit does heavy damage and knocks riders off.

## Modes

- **Banner War**: teams score from kills and from holding the centre banner.
- **Free Fight**: everyone against everyone. First to the kill target wins.
- **Attack & Defend**: attackers take the centre banner, then the keep. Sides swap after round one.

## Maps

Twin Castles, Frostmere Pass (snow and a frozen lake), Sunfire Arena (desert colosseum), Nightfall Hamlet (village at night). Or rotate through all four.

## Dedicated server

```
BannerClash.exe --headless -- --server --port 24642 --bots 6 --map -1 --mode 0
```

| Option | Meaning |
|---|---|
| `--map` | 0 Twin Castles, 1 Frostmere, 2 Arena, 3 Hamlet, -1 rotate |
| `--mode` | 0 Banner War, 1 Free Fight, 2 Attack & Defend |
| `--bots` | Number of bots |
| `--limit` | Score needed to win |
| `--time` | Match length in seconds |

If the game does not start or draws badly on an old graphics card, try `BannerClash.exe --rendering-driver opengl3`.

## Change and rebuild

Open the folder in [Godot 4.7.2](https://godotengine.org/download/archive/). Rules are in `scripts/game.gd`, weapon numbers in `scripts/items.gd`, maps in `scripts/world.gd`. To rebuild, install the export templates and run:

```
godot --headless --export-release "Windows Desktop" build/BannerClash.exe
```

## Releases

Every merge to `main` runs `.github/workflows/release.yml`. It plays a short bot match, builds the Windows game and publishes it as release `v1.0.<run number>`. If the match or the build fails, nothing is published.

## Credits

- Characters, buildings, props: KayKit Adventurers, Dungeon Remastered and Medieval Hexagon by Kay Lousberg (CC0)
- Fonts: Cinzel and Alegreya Sans (SIL Open Font License, texts in `assets/fonts`)
- Engine: Godot (MIT)
- Horses, lance, rapier, katana, sounds and maps were made for this game
