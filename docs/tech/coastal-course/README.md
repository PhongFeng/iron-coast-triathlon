# Coastal course rendering

The six static GLBs in the art manifest use the course sample frame. Their +Z fronts face approaching racers. Buoys share two 150 m MultiMesh batches. Palms are staggered every 30 m across the promenade, with one batch per side. Racks flank both gates at 300 and 1,400 m and repeat 4.2 m ahead so the posts leave the numbers visible. The arch spans the crest at 800 m. Tents sit 7.6 m off center on each pickup side. The finish arch shares the 2,000 m frame with the center row of checks.

Both water meshes use the opaque Compatibility shader in `game/shaders/coastal_water.gdshader`. The lagoon grid follows the route every 2 m, with finer spacing across the swim lanes. Its two swells reach a combined 23 mm above a base of −35 mm, below the current strips at +10 mm. The wider Atlantic grid carries a slower swell. Both use world coordinates for ripples, glint and foam.

The builder samples four limestone bluffs at 10–12 m intervals with nine vertices per cross section. WesternPeninsula and EasternSierra frame the route in world space. MistPeaksWest and MistPeaksEast sit farther offshore and inland. All eight indexed surfaces share a vertex-color material and are built once when the course loads.

## Review evidence

Godot 4.8 native Compatibility captures compare the checkout before the course changes with the updated view. Each pair shows the baseline on the left and the new course on the right. The camera snaps to the player at the same simulated station in both runs.

| Row | Left pair | Right pair |
| --- | --- | --- |
| 1 | Swim start | Adverse current at 90 m |
| 2 | Favorable current at 174 m | T1 |
| 3 | Bike aid approach at 535 m | Bridge climb at 765 m |
| 4 | T2 | Run aid approach at 1,565 m |
| 5 | Finish approach at 1,980 m | Results |

[1280 × 720 comparison](1280x720.jpg) · [1920 × 1080 comparison](1920x1080.jpg) · [Chrome WebGL title and Swim](web.jpg)

The current arrows, suit colors, numbered racks and transition prompts remain distinct. The HUD partly covers the arch lettering on the final approach, as in the baseline. The checkered uprights and line remain visible. Repeated captures at 90 m with simulation held still showed water motion at both resolutions.

The recursive tests count 65,726 course triangles and 137,766 with all six racers, including inactive gear, bicycles and wakes. The ghost and all VFX pools bring the total to 149,606. Run `smitharness-tool godot-verify --repo .` after changing prop density or tessellation.
