# Banner Clash

A multiplayer medieval brawler for Windows. Blue fights Red with fists, feet, swords, axes, maces, lances, bows and shields, on foot or on horseback, in third or first person. Up to 40 fighters share a battle, and any two of them can settle things in a duel.

## Play

Download the newest zip from [Releases](https://github.com/vazcooez/first-fight/releases/latest), unzip it and run `BannerClash.exe`. There is nothing to install. The file is not code-signed, so Windows SmartScreen may warn about it: choose **More info**, then **Run anyway**.

- **Practice against bots**: offline match.
- **Host a game**: your PC runs the match. Allow it through Windows Firewall when asked. Choose what is allowed: **fists**, **weapons**, **feet and legs**, in any mix.
- **Join a game**: pick a game found on your network, or type the host's IP address.

A battle holds **40 fighters**, people and bots together. Everyone needs the same version of the game.

**Over the internet:** the host's router must forward **UDP port 24642** to the host's PC. The game asks the router to do this by itself (UPnP). If the router refuses, forward the port by hand and give friends your public IP address. A VPN such as Tailscale or ZeroTier also works: join with the host's VPN address.

## Controls

| Key | Action |
|---|---|
| W A S D, Shift, Space | Move, sprint (gallop), jump |
| Ctrl | Dodge |
| Left mouse | Strike. Move the mouse as you click to choose the blow: right, left, overhead (up) or thrust (down) |
| Q or middle mouse | Heavy blow, same directions |
| F | Kick. See below |
| C | Leg sweep: knocks the enemy down |
| Right mouse | Block. A block just before the hit is a parry |
| Left mouse while blocking with a shield | Shield bash, on foot only |
| B, N | Challenge or accept a duel, refuse a duel |
| E | Pick up, mount, dismount |
| G | Drop weapon |
| V | Switch between first and third person |
| Tab, T, Esc | Scores, chat, menu |
| H | Show or hide the list of controls on screen |

On a horse with a lance, hold right mouse at speed to couch it. A couched hit does heavy damage and knocks riders off.

### Bow and arrows

Pick up a longbow with **E**. Hold the left mouse button to draw, let go to shoot. A full draw takes about a second and hits hardest; a head shot does more damage. Right mouse lowers the bow without shooting. A bow comes with 12 arrows. Walk over a bundle of arrows for 12 more, up to 24. A raised shield stops arrows, and you can shoot from horseback.

### Healing

Walk over a red healing flask to get back 50 health. You cannot go above 100, and nobody can heal in the middle of a duel.

### Feet and legs

| Do this | Kick |
|---|---|
| F | Front kick: pushes the enemy back |
| Hold A or D, F | Roundhouse kick |
| Hold S, F | Low kick: slows the enemy |
| Hold W, F right up close | Knee strike |
| F while sprinting or in the air | Flying kick: knocks the enemy down |
| F next to a fallen enemy | Stomp |
| C | Sweep: knocks the enemy down |

### Duels

Aim at someone nearby and press **B**. If they accept with **B**, both are healed, a ring is drawn and a countdown starts. The battle goes on around you, but nobody outside can hurt a duellist and duellists can hurt nobody else. You win by killing the other or if they leave the ring for five seconds. After 90 seconds it is a draw. Friends can duel each other, and bots duel too.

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
| `--rules` | What is allowed, for example `fists,kicks`. Any of `fists`, `weapons`, `kicks`. Default: all |
| `--limit` | Score needed to win |
| `--time` | Match length in seconds |

A full battle of 40 needs roughly 5 Mbit/s of upload on the host's side.

If the game does not start or draws badly on an old graphics card, try `BannerClash.exe --rendering-driver opengl3`.

## Change and rebuild

Open the folder in [Godot 4.7.2](https://godotengine.org/download/archive/). Rules are in `scripts/game.gd`, weapon numbers in `scripts/items.gd`, maps in `scripts/world.gd`. To rebuild, install the export templates and run:

```
godot --headless --export-release "Windows Desktop" build/BannerClash.exe
```

## Releases

Every merge to `main` runs `.github/workflows/release.yml`. It plays a short bot match, checks the host rules, blows and duels, builds the Windows game and publishes it as release `v1.0.<run number>`. If a check or the build fails, nothing is published.

## Credits

- Buildings and props: KayKit Dungeon Remastered and Medieval Hexagon by Kay Lousberg (CC0)
- Warriors: bodies, clothes and skins from MakeHuman and MPFB2 and the MakeHuman community packs (CC0), assembled by `tools/warriors`
- Running, falling and some fighting moves: Universal Animation Library 1 and 2 by Quaternius (CC0). The other blows and kicks were made for this game
- Ground, stone, metal and wood textures, the estoc, katana, mace, war hammer and kite shield: Poly Haven (CC0)
- Fonts: Cinzel and Alegreya Sans (SIL Open Font License, texts in `assets/fonts`)
- Engine: Godot (MIT)
- Horses, pines, bow and arrows, healing flask, the other weapons and shields, sounds and maps were made for this game
