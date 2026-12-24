# Iron Coast Triathlon • art bible

## Race readability

Build a low-poly Atlantic waterfront in clear morning light. Repeat a white lighthouse with a vermilion crown across the bay, cliff road and promenade so the player can track the course bending back toward town. Use large planes of warm limestone (#D9BC91), deep teal sea (#126476) and pale sky (#BDE6F2). Keep the horizon stable and the upper HUD corners quiet.

| Stage | Landmarks and motion | Gameplay cue |
|---|---|---|
| Swim | Paired orange buoys every 25 m, short foam ribbons at hand entry | Low chase camera clears wave crests, cap stays visible |
| T1 | Striped beach mat, rack and helmet | Show gear changes on the three beats below the prompt |
| Bike | Guardrails and cut rock frame the crest at 800 m | Two tapering mint wake lines, solid chevrons when charged |
| T2 | Numbered rack and shoe bench | Stop wheels before dismount, reveal running kit |
| Run and Finish | Paving bands, flags, overhead arch at 2000 m | Gold road stripe at 1900 m, checkerboard at Finish |

Player wears vermilion #FF573D with a white diagonal sash across suit and jersey. Carry that motif onto cap and helmet. Give Mara stripes, Ivo blocks, Sol dots, Nia chevrons and Theo a broad belt. Pair contrasting hues with these patterns. Ghost uses a pale cyan dithered silhouette and PB tag without a shadow or wake. Mark pickups with upright bottle or gel silhouettes and a white plus. Check occlusion from the chase camera at both lane edges.

Match hand entries and foot contacts to simulation beats. Drive wheel rotation by travel / wheel radius in radians. Keep feet planted at contacts and hands on bars. Use matte fabric (metallic 0, roughness 0.8), painted helmets (0, 0.35) and brushed crank metal (1, 0.4). Use a directional sun, soft ambient sky, cheap contact decals and shallow vertex ripples with Fresnel highlights. Keep water displacement below 0.12 m.

## Production gate

1. Run Blender 5.3 from repo root with `/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python art/blender/<id>.py`. Each script starts clean, fixes RNG seeds, names meshes/materials/actions and resolves paths relative to the script. One unit equals one metre. Apply mesh transforms, check normals and place origin at ground or water contact.
2. Unwrap each mesh to TEXCOORD_0. Export Principled BSDF as glTF pbrMetallicRoughness with base color, metallic and roughness. Embed textures. Include weighted armature and named baked animation clips for rigged assets. Export GLB with export_yup=True, Y up and −Z forward in Godot. Exclude authoring cameras and lights.
3. Write art/exports/<id>.glb and copy identical bytes to game/assets/models/<id>.glb. Compare with cmp. Instantiate the PackedScene in Godot and check scale, heading, seams, pivots and full animation loops.
4. Run `smitharness-tool blender-verify --repo . --glb art/exports/<id>.glb`. Store a rendered PNG sheet under art/previews/ showing 0°, 90°, 180° and 270° at constant framing and neutral light. Review silhouette and UVs. Record id, script, seed, export, game copy, preview, triangle count, materials and clips under assets in art/manifest.yaml.

Plan ≤12,000 triangles per athlete including kit and bicycle, ≤5,000 per prop. Seven athlete instances including ghost leave 66,000 triangles for terrain, scenery and effects at peak. Respect the [hard limits](../tech/budgets.yaml) of 25,000 per asset, 150,000 across visible instances and 35 MB for the whole Web bundle. Check the crowded rack view at 60 fps.
