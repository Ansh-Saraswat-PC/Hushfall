# Hushfall ❄︎

Snow for your Mac that falls, settles, slides and melts. Free and open source.

Hushfall is a Mac app with its own window for every setting and toy, and an optional snowflake in the menu bar. It comes with six original 4K winter wallpapers. Snow falls over your desktop and builds up on the tops of your windows and along the Dock. Shake a window and the snow flies off it. Leave a window in front and it slowly melts and drips.

The tree, snowmen, snowballs and presents are free objects with real physics. They aren't glued to anything: pick them up, throw them, stack them, bowl with them, or catapult them off a window. It also has the cozy toys: freeze your screen and scrape the ice off, bury the desktop and watch a plough dig it out, call Santa to drop a present on a window, light a campfire by the Dock, run a light show that pulses to your music, and roll snowballs into a snowman.

It was inspired by [CozyMac](https://cozymac.app). The aim here is snow that behaves like snow, and costs nothing.

## What's different

| | CozyMac | Hushfall |
|---|---|---|
| Price | $9.99, license key, one computer | Free, MIT licensed, no key, no account |
| Snow on windows | Piles up, comes off when you shake | Heightmap drifts that settle to an **angle of repose**, so they round off at the edges, and excess **slides off the corners** |
| Moving windows | Shake to knock snow off | Snow **rides along** with a gentle drag. A jerk or a shake knocks it loose in proportion to the **acceleration**, and it flies off **with the window's momentum** |
| Drift height | Not stated | A natural cap: at most **20 pt on window tops** and **24 pt along the Dock**, with the excess spilling off window corners. Only **Bury My Desktop in Snow** goes deeper |
| Overlapping windows | Not advertised | Snow never settles where a window in front covers another window's top edge, and the visible drift tapers off at that edge instead of ending in a cliff |
| Warmth | Fireplace toy melts snow | The **focused window is warm**. Its snow slowly melts, and drops bead on the edge before they fall |
| Wind | Weather presets | Gusty wind model. Small flakes ride it more than big ones. Strong gusts lift **spindrift** off the crests of drifts |
| Things on your desktop | Snowman, tree, presents | **Free bodies.** They rest on whatever is under them, and friction carries them when you drag a window gently. A jerk leaves them behind, and a window **flicked upward catapults them**. They fall, bounce and land on the next window down or the ground, and a snowman dropped from a height falls apart. **Click and drag** any of them to move it, and let go mid-swing to throw it |
| Bowling | Not advertised | A rolling or thrown snowball that hits a snowman fast enough knocks it over into its three balls, then carries on into the next one. Strike |
| Cursor | Snowballs and a snowman | Flakes swirl in the cursor's wake. **Hold ⌥ Option** and sweep through a drift to roll a snowball that really gathers the snow it rolls over. Drop it next to a ball or stack and it goes on top. You can also drag a ball over a stack and let go. Three makes a snowman with a hat, a scarf and a chime |
| Closing windows | Not advertised | Close a window and its snow tumbles down. Switch Spaces and the snow is kept and comes back with the windows |
| Snowplough | Snowplough digs out a buried desktop; snowcat clears the Dock | **Bury My Desktop in Snow** buries the Dock and the bottom of the desktop in a 120 pt bank of rolling drifts. Then a big truck cuts through it, throwing snow out of its chute. **Send in the Snowplough** sends a little tracked snowcat along the Dock to push the bank aside, and **Plough the Window Tops** sends smaller snowcats along your snowiest windows, spilling the snow off the end. With automatic ploughing on, they come out by themselves when the snow gets deep. Both blades really move the snow, both slow down in deep snow, and anything sitting in their way is lobbed over the cab to land safely behind |
| Freeze the screen | Freeze and scrape | A thin, clear film of ice creeps in from the edges, a little thicker towards the screen's border. Moving the pointer scrapes a thin line and dragging scrapes a wide one, and the scraped glass refreezes slowly. **Double-click** thaws it all. Leave your Mac alone for a while (5 minutes by default) and the screen frosts over by itself, then melts when you come back |
| Santa | Santa and his elves build a snowman | A sleigh and four reindeer, led by Rudolph, glide in and hover over one of your windows. Two elves drop three snowballs that stack into a snowman, then leave a present beside it. **Click the present** to unwrap a small surprise, or drag it somewhere else. Santa also visits by himself every half hour or so |
| Fire | Fireplace by the Dock melts snow | An open **campfire**: a teepee of burning logs in a ring of stones, with layered flames, sparks, a smoke plume, firelight on the snow and an optional crackle. Its **heat rises**: windows above and near it slowly melt and drip, and flakes that fall into it fizzle |
| Wallpapers | Ten 4K scenes | Six original 4K winter wallpapers (Moonlit Pines, Aurora Lake, Cabin Glow, Alpine Dawn, Quiet Snowfall, Blue Ridges). Set one with a click, and put your own back with **Restore My Wallpaper** |
| App | Menu bar only | A proper window with Snow, Toys, Decorations, Wallpapers and General pages. Close it and the snow keeps falling; click the Dock icon to come back. The menu bar snowflake is optional |
| Christmas tree | Decorate a tree in a wallpaper scene | Stands on your front window and catches falling snow on its branches. It **rocks on a spring** when you shake the window, and falls to the ground if you close the window |
| Lights | Fairy-light show that flashes to music | Bulbs swagged under the menu bar, in five patterns and three colour schemes. **Christmas Light Show** strings fairy lights along the tops of your windows: **Gentle Twinkle**, or **Pulse to Music**, which follows your Mac's audio and flashes on the beat |
| Energy | Low Power and Reduce Motion | The same, plus it **stops drawing completely** once the snow has melted and nothing is falling. GPU instanced rendering with Metal |
| Permissions | Not stated | **None by default.** Window positions come from `CGWindowList`, which needs no Accessibility or Screen Recording access, and there's no network access. Only **Pulse to Music** asks for Screen Recording, which macOS requires for listening to system audio. Without it, the lights twinkle instead |

## Build and run

You need macOS 14 (Sonoma) or later and Xcode 15 or later (or the Xcode command line tools).

```bash
cd Hushfall
./scripts/build-app.sh          # produces build/Hushfall.app
open build/Hushfall.app
```

To install it, copy `build/Hushfall.app` to `/Applications`. Then pick **Open at Login** from the snowflake menu.

For development:

```bash
swift build && swift run Hushfall   # run from the terminal
swift test                           # physics unit tests (SnowCore)
open Package.swift                   # or work on it in Xcode
```

Every push to GitHub runs `swift test` and the app build on a macOS runner (`.github/workflows/ci.yml`), and the built app is attached to the run.

The build is signed ad-hoc.

### Releasing

`scripts/release.sh` runs the tests, then builds the app and signs it with your Developer ID using the hardened runtime. It notarises the app with Apple, staples the ticket, and packs it into a signed, notarised DMG with an Applications shortcut. People can then open it without any Gatekeeper warning. The script's header lists the one-time setup: a Developer ID certificate and a `notarytool` keychain profile. To run it:

```bash
DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" VERSION=1.0.0 ./scripts/release.sh
```

To ship under a different name, set `APP_NAME` (and `BUNDLE_ID`) when you run `build-app.sh` or `release.sh`. The app reads its name from the bundle. That's fine for your own Mac. To share it with others, sign it with a Developer ID and notarize it.

## The app

The window has five pages:

- **Snow:** how hard it snows, the wind, where snow settles, and buttons to shake it off or clear the ground.
- **Toys:** Call Santa, the Campfire, Freeze the Screen, Bury My Desktop, the Snowplough, the Christmas Light Show, and snowmen.
- **Decorations:** string lights (pattern and colours) and the Christmas tree.
- **Wallpapers:** the six winter wallpapers, and a way to restore your own.
- **General:** open at login, show the window at launch, the menu bar snowflake, Santa's surprise visits, the automatic snowplough, and privacy.

The big **Snowing** switch sits at the bottom of the sidebar. Close the window whenever you like: the snow keeps falling.

## The menu bar snowflake (optional)

Turn it on under General. It has everything the window has, in a menu:

- **Let It Snow.** Turns snowfall on or off. When it's off, the snow already settled thaws away. After that the app goes idle and draws nothing.
- **Snowfall:** Flurries, Steady, Heavy or Blizzard.
- **Wind:** Still, Breezy, Gusty or Gale.
- **Settle on Windows.** Turning it off knocks all the snow off your windows.
- **Pile Up Along the Dock**
- **Active Window Melts Snow**
- **Cursor Stirs Snow.** Hold ⌥ to roll a snowball. Click and drag the tree, a snowman, a ball or a present to move or throw it.
- **Draw Behind Windows.** Flakes fall behind your windows. Drifts still sit on top.
- **Freeze the Screen / Thaw the Screen.** While the screen is frozen, clicks on the ice don't reach your apps, the way you can't see through a frozen windscreen. Scrape a path or double-click to thaw. The menu bar always works.
- **Bury My Desktop in Snow**
- **Call Santa**
- **Light the Campfire**, with **Crackling Sound**
- **Christmas Light Show:** Off, Gentle Twinkle, or Pulse to Music.
- **Send in the Snowplough** and **Plough the Window Tops**
- **Freeze When Idle** (Never, 2, 5, 10 or 15 minutes) and **Thaw When I'm Back**
- **Festive Lights:** on or off, a pattern, and a colour scheme.
- **Christmas Tree:** No Tree, On the Front Window, or On the Ground. **Move Tree to Front Window** moves it to whichever window you're using.
- **Snowplough When the Ground Gets Deep** and **Santa Visits Now and Then**
- **Shake Snow Off All Windows** and **Clear the Ground**
- **Open at Login**

Low Power Mode halves the snowfall and drops to 30 fps. Reduce Motion calms the wind and thins the snow. The app sleeps when the displays sleep or you switch user.

## How it works

```
Sources/
  SnowCore/          Pure Swift physics, no AppKit, fully unit-tested
    World.swift        simulation: spawn → integrate → collide → settle
    Surface.swift      a heightmap of 2 pt columns along a window's top edge
    Plough.swift       the plough truck, snowcats on the Dock and window tops, Bury My Desktop
    Decorations.swift  the tree, the string lights, the light show on windows
    Frost.swift        the thin ice field
    IdleFreeze.swift   when to freeze while you are away, and thaw when you are back
    Santa.swift        the sleigh, the reindeer, the presents
    Campfire.swift     the campfire and its rising heat
    Bodies.swift       free bodies: the tree, snowmen, snowballs, presents
    Snowman.swift      rolling snowballs with ⌥, and the snowman's outfit
    Support.swift      what's underneath a falling body
  Hushfall/         The macOS app
    SnowEngine.swift   display-link frame loop, one overlay per screen (click-through
                       except over a present or frost)
    WindowTracker.swift  CGWindowList → window rects, front to back
    Renderer.swift / Shaders.swift  Metal: one instanced draw plus a frost pass per screen
    AudioFX.swift      synthesised fire crackle and chimes (AVAudioEngine)
    AudioMeter.swift   system-audio loudness and beats (ScreenCaptureKit)
    GiftPopup.swift    the surprise card inside a present
    AppWindow.swift    the app's window (SwiftUI)
    WallpaperManager.swift  setting and restoring the desktop picture
Resources/Wallpapers/  six 4K JPEG wallpapers plus thumbnails
    MenuController.swift, Settings.swift, App.swift
```

**Flakes** relax toward a target velocity each frame. The target combines a terminal fall speed that grows with flake size, a size-weighted share of the current wind, and a sinusoidal flutter. The wind is a gust process: a slowly drifting prevailing direction plus random gusts every 2–7 seconds.

**Settling.** A flake that crosses a surface's snow line (the window top minus the drift height at that column) adds its compacted area to that column and the two beside it. It doesn't settle there if a window in front covers that spot.

**Angle of repose.** After each step, any neighbouring columns that differ by more than the repose slope trade snow until they're within it. The end columns of a window can't hold more than a small lip. Anything above that builds up as "edge loss" and falls off the corner as clumps.

**Shedding.** Windows are polled at 30 Hz. Each window's velocity and acceleration are measured from frame to frame. Above a threshold, a share of the drift, scaled by how hard the window was moved, turns into clumps. The clumps start with the window's previous velocity, which gives you inertia for free. Snow is stored relative to the window, so a slow drag carries it along.

**Drift caps.** Every step, a window column above the window cap spills its excess off the nearer corner as clumps. A ground column above the ground cap compacts smoothly back down to it. Nothing can build a wall, however the snow got there. Only a buried desktop is exempt, and it's exempt only until its plough has finished. The ground bank is never hidden behind windows: it's a band in front of everything, like snow on the Dock, so it can't leave cliffs along window edges.

**Melting.** The focused window loses snow at a slow, steady rate. The meltwater collects and is released as drops. Each drop hangs as a bead for half a second or more, then falls.

**The snowplough** drives along the ground of each screen, or along the top of a window. A window snowcat keeps its position relative to the window, so it rides along when you drag it, and vanishes in a puff of snow at the far end or if the window closes. Each frame it scrapes every column from its tailgate to its blade down to zero. The snow it collects goes into the column just ahead of the blade, up to a berm height. The angle-of-repose step then rolls that into a mound in front of the truck. Whatever won't fit leaves the chute as clumps with an upward, forward velocity. Those clumps pass through the ground, as if thrown into a ditch beside the road. The deeper the snow ahead, the slower the truck goes. Deep, packed ground snow can stand steeper than fresh powder, so a buried desktop forms a wall that the plough cuts into, not a ramp.

**The tree** stands at 78% of the way along its window's top edge. Its lean is a damped spring. Each change in the window's velocity kicks the spring, and the wind adds a slight lean. Flakes that drift into the branches stick and add to its snow cover. The shader draws that cover as snow lying along each tier's sloping edges. A hard jolt shakes the snow off as clumps. If the window disappears, the tree falls under gravity and lands with a wobble.

**Frost** is a coarse grid of ice thickness per screen, with a cell every 6 pt. Each cell freezes at a time set by its distance from the screen's edge, plus a little smooth noise, so the ice creeps inward with a soft, gently wavy front. The grid is uploaded as a small texture. A full-screen shader turns it into thin, clear ice: an even, faintly blue film (about 20% opaque), slightly thicker near the border, with only a whisper of grain and a faint lip along every scrape.

**Freeze when idle** asks Core Graphics how long it's been since the last keyboard, mouse or trackpad event (no permission needed), once a second. The decision lives in `IdleFreeze` in SnowCore, so it's unit-tested. It only thaws frost it made itself.

**Snowballs** gather snow from the columns under them as they roll, in proportion to the distance rolled and their own width. Bigger balls grow faster, up to a limit. Even a thin layer of snow is enough to start one. Let a ball go within one and a half times the two balls' radii of an unfinished stack, and it is lifted on top.

**Free bodies** (`Bodies.swift`). The tree, snowmen, snowballs and presents are each a body with a position, a velocity and a lean.

- **Resting:** a body tracks its velocity relative to the surface under it. When the surface changes speed the body doesn't, by inertia, so the difference shows up as relative motion. Friction then works that relative motion back to zero. A snowman or the tree grips hard, so a normal drag carries it and only a sudden jerk leaves it behind. A lone snowball rolls, so it barely grips and the window can be pulled out from under it.
- **Lift-off:** if a body ends up moving upward more than 250 pt/s faster than its surface, it leaves it. That's what happens when a window flicked upward stops dead: the catapult.
- **In the air:** gravity applies. Each step, a falling body looks for the highest surface directly beneath it whose top edge is visible: another window, or the ground. A window whose top edge is hidden behind another window can't catch anything, so the body passes in front of it. On impact a body either bounces, losing energy according to what it is, or lands, squashes and throws up a puff of powder. A snowman that lands faster than 750 pt/s falls apart.
- **Bodies meeting bodies:** bodies are approximated by circles and collide with impulses. A stack hit faster than 200 pt/s topples into its balls. It crumbles rather than pushing back, so the ball that hit it carries on into the next one. A lone ball dropping onto a standing stack goes on top.
- **Mouse and screen edges:** while you hold a body it follows the pointer with infinite mass, so you can knock things over with it. When you let go it keeps the pointer's velocity. The left and right edges of the screens are walls.

**The campfire's heat** is a Gaussian sideways falloff multiplied by a linear fade with height. Each window column above it melts at that rate, and the meltwater drips. The ground right by the hearth stays clear.

**The light show** listens to system audio through a ScreenCaptureKit stream that captures only sound. Its video is 2×2 pixels at 2 fps, so it costs almost nothing. It tracks a running average of loudness. A jump of 45% above that average is a beat. On each beat, one bulb in three flashes, and the flashing group moves along.

**Rendering.** Each frame produces a flat list of instances: flakes, clumps, drops, and one quad per drift column. That list is uploaded once to a triple-buffered Metal buffer and drawn with a single instanced call per screen. The truck, the tree and the lights are drawn from the same shape primitives, which keeps them sharp at any size: rounded rectangles, discs, triangles, glass bulbs, a star and additive glows. Drift columns are shaded by their absolute depth below the crust. That way neighbouring columns of different heights blend into a smooth bank, with a bright rim and blue shadows deeper in.

## Ideas for later

Seasons (petals, leaves, fireflies), weather that follows your city, and a Windows port. Contributions are welcome.

## License

MIT. See [LICENSE](LICENSE).
