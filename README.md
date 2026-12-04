# Grau Academy | Match Day

Play a complete three-a-side match with Kenji and your recruited squad. The optional tutorial remains available from Match Day; PLAY MATCH starts the game immediately.

Powered by ChibiTek.

[Play Match Day in your browser](https://hookedonskooma-arch.github.io/kenjis-super-awesome-spectacular-soccer-adventure-with-his-big-brothers-help/). Touch devices use landscape, the left stick, and the on-screen Sprint, Pass, Shoot and Power controls. The older Windows download remains the original tutorial release.

Win a match to earn one recruitment ticket. Recruit one player for one ticket or ten for ten; ranks range from D to S+, with rarer ranks unlocking additional shots and dribble moves. LINEUP selects the starting goalkeeper and two outfield players. TEAM & KIT selects your team, opponent and kit colors. WEATHER and PITCH select match conditions.

Save Game, Load Game and automatic saves preserve your roster, tickets, team, kit and match progress. Continue Match restores the saved match's lineup and tactical roles; lineup changes apply to the next new match. Saves are local to the same browser/device and site, not synced between the two hosting addresses. Clearing site data removes local saves.

| Key | Action |
| --- | --- |
| WASD or arrow keys | Move |
| Ctrl | Walk |
| Shift | Sprint |
| Q | Pass to a teammate |
| E | Position power |
| C | Cycle unlocked shot types |
| F | Perform the next unlocked dribble skill |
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

To build the browser version, use the **Web** export preset with matching Godot export templates. Export `index.html` into an empty directory and serve that directory over HTTP. The **Publish browser game** workflow publishes an explicitly selected, checksum-verified prebuilt release. Main-branch pushes do not replace the tested release. See the release workflow for its artifact inputs. The public source uses a texture-free power-effect fallback; owned Motifect motion and Ashen effect inputs remain outside public source and are incorporated in the compiled release.

The pitch uses Grass 006 and the uniforms sample Fabric 030 from ambientCG. The dusk sky uses Qwantani Dusk 2 (Pure Sky) by Greg Zaal and Jarod Guest, and the terraces use Concrete Wall 008 from the Ashen Survival asset library. These textures are CC0. [Grass 006](https://ambientcg.com/view?id=Grass006) · [Fabric 030](https://ambientcg.com/view?id=Fabric030) · [Qwantani Dusk 2](https://polyhaven.com/a/qwantani_dusk_2_puresky) · [Concrete Wall 008](https://polyhaven.com/a/concrete_wall_008)
