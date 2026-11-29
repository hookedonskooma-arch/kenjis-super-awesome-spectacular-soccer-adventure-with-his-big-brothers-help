# Grau Academy | First Touch

Play as Kenji Grau #10 while Chris Grau #9 coaches your first session.

Powered by ChibiTek.

On 64-bit Windows, grab **Grau-Academy-Windows-x86_64.exe** from [GitHub Releases](https://github.com/hookedonskooma-arch/kenjis-super-awesome-spectacular-soccer-adventure-with-his-big-brothers-help/releases) and run it directly. For development, import **project.godot** in Godot 4.4 or newer, press F5, and select **Start Training**.

On iPhone or iPad, open the game in Safari and turn your device sideways. Tap **Start Training**, drag the left stick to run, hold **Sprint** to run faster, and tap **Pass** or **Shoot** when Coach Chris calls for it. [Play in your browser](https://hookedonskooma-arch.github.io/kenjis-super-awesome-spectacular-soccer-adventure-with-his-big-brothers-help/)

| Key | Action |
| --- | --- |
| WASD or arrow keys | Move |
| Ctrl | Walk |
| Shift | Sprint |
| Q | Thread Pass |
| Space | Shoot |
| V | Switch between close third-person and first-person |
| Mouse | Look around |
| F11 | Toggle full-screen. Maximizing the Windows game also enters full-screen. |
| F8 | Open or close Gnomo chat |
| Esc | Release the cursor. Click the pitch to resume mouse look. |
| R | Restart the session |

Coach Chris talks Kenji through three footwork gates, receiving a pass, threading the ball back, and finishing at the goal downfield. The tutorial takes place in the attacking half of Grau Academy's 105 × 68 m pitch. Movement follows the camera and the top-right arrow points toward the current drill target.

The close third-person camera turns behind Kenji as he runs, pulls back during a sprint, and adjusts the framing for the ball. Moving the mouse briefly takes over camera direction. An arrow points to the ball when it moves outside the frame. Full-screen uses the monitor's aspect ratio. Above 1440p, Godot scales the 3D scene to keep frame times down while drawing the interface at full display resolution.

Both characters use 45-bone Godot rigs, fitted to their textured Meshy meshes. Each rig includes three joints per digit, fitted elbows and wrists, and boot contact points for ball control. The `-Rig.scn` files under assets are the skinned Godot scenes used by gameplay. The source GLBs are the original textured meshes.

Idle, walk, jog, and sprint use in-place samples retargeted from Quaternius (CC0). The wrists and fingers are posed for relaxed hands at idle and natural arm swing in motion. During dribbling, the ball rolls between alternating boot touches. Passes and shots release when the striking boot reaches the ball. [Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html)

The upper-body pass and shot poses are retargeted samples of GameplayFootball's `pass/idle/000` and `shot/idle/020`, converted to GLB by SoccerViewer. GameplayFootball's originals use the Unlicense and SoccerViewer's conversions use MIT. [SoccerViewer asset notices](https://github.com/andrewRowlinson/soccerviewer/blob/main/THIRD_PARTY_NOTICES.md#1-3d-assets)

The stadium runoff uses the CC0 Ground 091 color map from ambientCG. [Ground 091](https://ambientcg.com/view?id=Ground091)

Gnomo answers common game questions in both versions. Open **Gnomo** and choose **Send feedback** in the browser to share an idea, report a problem, or describe a favorite moment. Sending a note requires the family code and adds a Grau Academy label in the [private feedback inbox](https://minas-world-rust.vercel.app/review.html).

To build the browser version, use the **Web** export preset with matching Godot export templates. Export `index.html` into an empty directory and serve that directory over HTTP. The **Publish browser game** GitHub Actions workflow exports and deploys the game to Pages when changes land on `main`.

The pitch uses Grass 006 and the uniforms sample Fabric 030 from ambientCG. The dusk sky uses Qwantani Dusk 2 (Pure Sky) by Greg Zaal and Jarod Guest, and the terraces use Concrete Wall 008 from the Ashen Survival asset library. These textures are CC0. [Grass 006](https://ambientcg.com/view?id=Grass006) · [Fabric 030](https://ambientcg.com/view?id=Fabric030) · [Qwantani Dusk 2](https://polyhaven.com/a/qwantani_dusk_2_puresky) · [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008)
