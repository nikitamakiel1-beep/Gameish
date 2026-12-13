# V9 room and chassis foundation (experimental)
Base: b2b15519daf341f959aa2d007012d45ef5c71519 (Art4). The public and production branches are unchanged.

## Implementation
- Eight orthogonal footprint families: hall, compact, gallery, L/elbow, T, cross, U/horseshoe, H/double-wing. Closed-edge requirements restrict H/U/gallery variants to compatible graph nodes. Dimensions and orientation vary within constraints. Rectangular special rooms are retained to preserve scripted encounters and interactions.
- The room recipe stores normalized cutout rectangles in the existing V8 world recipe, so active-run serialization uses the established JSON path. Existing actor/projectile sweeps receive the same cutouts as the final visual void. Overlapping cover is removed. Pickups are resolved at entry.
- Door traversal is constrained to the existing 86-unit visual aperture, with radius clearance; lateral arrival offset is preserved and a 180 ms reversal debounce is applied. This is not a continuous scrolling world or adjacent-room render cache.
- Twenty run-start receiver variants (four per five lineages) modify established fictional projectile, spread, damage, rate, speed, guidance, area or ricochet behavior. Existing canonical names, IDs, patterns and hero artwork remain; weapon dictionaries use the existing V4 persistence contract. No inventory replacement, drops, crafting or distinct receiver art yet.
- Existing stochastic creation, combat fairness, special-room choices, legacy save paths and release markers are retained.

## Research and evidence
- Dodge Roll interview: https://mcvuk.com/development-news/random-mechanics-and-the-art-of-being-predictably-unpredictable/ — constrain room type, weight, shape and difficulty; procedural assembly is not uncontrolled randomness.
- Unexplored cyclic generation: https://www.gamedeveloper.com/design/unexplored-s-secret-cyclic-dungeon-generation- — grammar and mission graph separation; future route loops should be audited independently.
- Nuclear Throne: https://www.nuclearthrone.com/ — weapon-role breadth and differentiated combat.
- NVIDIA Nsight Graphics: https://docs.nvidia.com/nsight-graphics/ — GPU capture, frame inspection.
- NVIDIA Nsight Systems: https://docs.nvidia.com/nsight-systems/UserGuide/ — frame pacing and CPU/GPU trace investigation.

## Qualification
Run: godot --headless --path . --script res://tests/v9_foundation_audit.gd
Then execute the existing exact-version Codespaces qualification and real-device playtests. Audit covers 2,048 recipe samples over all 16 door masks, all eight families, aperture checks, center-line clearance, projection and 20 chassis variants. Native execution is NOT claimed until a Godot receipt exists. Test especially room resizing, resume, AI navigation around concave boundaries, projectiles, dash crossings, special rooms, and long frame stalls. Do not publish an unqualified artifact.
