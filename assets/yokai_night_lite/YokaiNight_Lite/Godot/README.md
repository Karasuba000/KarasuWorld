# Yokai Night Lite for Godot 4

Open this folder as a Godot 4.3+ project to see the demo maps (6 scenes in `demo/`: per map a day
scene, a lit scene and a night scene with lights). To use the assets in your own project, copy `yokai_night/` into
your project root: every resource uses `res://yokai_night/` paths.

- `<size>/tileset.tres`: one TileSet per size (32 and 16). Terrain set 0 (Match Corners) holds the terrains; their
  ids run from high to low rank (grass first, water last) so a painted cell keeps its own terrain. Paint with the
  terrain tools of a TileMapLayer; fill variants are picked by probability, weight-0 variants are for hand placement.
  Water tiles are animated (4 frames).
- `<size>/heroes|enemies|bosses/<name>/<name>.tscn`: an AnimatedSprite2D per character with one animation per
  action and direction (`walk_south_east`, ...), offset so the node position is the foot point.
- `<size>/props/<zone>/<name>.tscn` (lit), `<name>_unlit.tscn` for lamps, `<name>_body.tscn` with a StaticBody2D
  and the collision rectangle; `<size>/buildings/<name>.tscn` (day) and `<name>_lit.tscn` (night, with lights).
- `<size>/fx/heroes|enemies|world/`: effect scenes (AnimatedSprite2D).
- `<size>/lights/`: light scenes per kind: `light_warm_s|m|l`, `light_onibi_s|m|l`, `light_window` (PointLight2D).

Night: the demo night scenes put the lit map under a CanvasModulate and place the light scenes at the map's light
points. Set the texture filter to Nearest (the project already does).
