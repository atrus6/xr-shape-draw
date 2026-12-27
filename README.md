# XR Shape Draw

Draw a line in 3D with your VR hand and recognize the shape with the
**$P point-cloud recognizer**. Each match returns a confidence from 0 to 100%,
and you set the minimum threshold.

![Screenshot](media/screenshot_demo.png)

Shapes come from **SVG files in a folder**: drop `lightning.svg` into
`res://shapes/` and the drawer matches "lightning".

Works with **Godot XR Development Kit (GXDK)** (`GXDKCollisionHand`) and with any plain
`XRController3D`. The addon itself depends only on core Godot 4.7.

## Quick start (XR Tools 2)

1. Copy `addons/xr_shape_draw` into your project and enable **XR Shape Draw**
   under *Project Settings → Plugins*.
2. Under your player's `RightCollisionHand`, add an `GXDKHandAttachment` with
   `bone_name = RightIndexTip`.
3. Add an **XRShapeDrawer** node as a child of that attachment.
4. Connect the signals:

```gdscript
$XRShapeDrawer.shape_recognized.connect(func(shape_name, confidence, result):
	print("%s (%.0f%%)" % [shape_name, confidence]))
$XRShapeDrawer.shape_rejected.connect(func(result):
	print("no match, closest was ", result))
```

Hold the trigger, or pinch your index finger when hand tracking, to draw.
Release to match.

With a plain `XRController3D`, add the drawer anywhere below the controller and
move it (or set `tip_offset`) to where the pen tip should be.

`res://demo/draw_stage.tscn` is a complete example. Pull either trigger (or pinch) to
draw with that index finger. On either thumbstick, up/down moves forward/backward
and left/right rotates. These are `GXDKDirectMovement` nodes with
`movement_action = "move"`, which must match the thumbstick action in your
OpenXR action map.

## Shapes from SVG files

1. Put `.svg` files in `res://shapes/` (subfolders are fine). Until that
   folder exists, the drawer uses the 11 example shapes in
   `addons/xr_shape_draw/example_shapes/` (arrow, check, circle, diamond,
   heart, lightning, spiral, square, star, triangle, zigzag); copy them to
   `res://shapes/` as a starting point. The filename
   without `.svg` is the shape name reported by `shape_recognized`.
2. That's it. Every `XRShapeDrawer` loads `shape_folder` (default
   `res://shapes`) when it starts.

What's read:
- `<path>` with every command (M L H V C S Q T A Z, relative or absolute),
  plus `<line>`, `<polyline>`, `<polygon>`, `<rect>`, `<circle>` and `<ellipse>`.
- `transform` on elements and groups.
- Things that are skipped: `<defs>`, `<text>`, `display:none`, and similar.
- Only geometry counts. Fill, stroke width, color and canvas size are
  ignored, and the shape is matched regardless of size or position.

Tips for drawing them:
- **Draw the centerline**, i.e. the line a person would trace with their
  finger, as a stroked path. Single-line icon sets like Lucide or Tabler are
  close to this. A *filled* glyph is read as its outline, which is a
  different shape from the one people draw.
- **One continuous path is best**, because players draw one continuous
  stroke. Separate paths in one file become separate strokes. That works:
  `arrow_right.svg` is two paths and still matches 20/20 in the tests. It
  isn't as close a fit, though.
- **Orientation matters**: "up" in the SVG is up for the player, so an arrow
  pointing right only matches when drawn pointing right. Tilts up to about
  `rotation_tolerance` (10°) are accepted.
- Direction and starting point don't matter.

**Exported games:** Godot normally exports only the texture it imports from an
SVG. The plugin's export hook also packs the raw `.svg` files from the folders
listed in *Project Settings → xr_shape_draw/svg_shape_folders* (default
`res://shapes`). If you use another folder, add it there. If an exported build
is missing them, the loader prints a warning naming the file.

**Runtime shapes:** point `shape_folder` at a `user://` folder to load SVGs
added after export (mods, downloads). Call `reload_shapes()` after adding
files.

## Options (Inspector)

| Group | Property | What it does |
|---|---|---|
| Input | `input_mode` | `ACTION` (hold `draw_action`) or `MANUAL` (call `start_stroke()` / `end_stroke()`) |
| | `draw_action`, `action_threshold` | Action to hold, either bool or float. The default `trigger` covers the controller trigger and the hand-tracking pinch |
| | `alt_draw_action` | A second action that also draws (default `trigger_click`, for click-only controllers) |
| | `input_source_path` | Override the auto-detected `XRController3D` / `GXDKCollisionHand` |
| | `use_input_map` | Also draw while the InputMap action is held (desktop testing) |
| | `tip_offset`, `min_point_distance` | Pen tip position; how far the hand must move before a point is added |
| Line | `line_visible`, `line_color`, `line_width`, `line_material` | How the line looks |
| | `clear_delay` | Seconds before the line clears (0 = immediately, <0 = keep) |
| | `show_result_color`, `recognized_color`, `rejected_color` | Tint the finished line by result |
| Length | `track_length` | Emit `length_changed(meters)`. The length is always in `current_length` |
| | `limit_length`, `max_length` | Cap the stroke length |
| | `length_limit_mode` | `STOP_DRAWING`, `TRIM_START` (snake-like tail), or `FINISH_STROKE` (auto-release and match) |
| Shape Matching | `shape_matching_enabled` | Turn all matching on or off |
| | `minimum_confidence` | Threshold in percent (default 65) |
| | `shape_folder` | Folder of `.svg` shapes (default `res://shapes`) |
| | `builtin_shapes` | Optional procedural shapes to add (off by default): circle, triangle, square, … |
| | `custom_shapes` | Extra `ShapeTemplate` resources |
| | `min_stroke_length` | Ignore taps and tiny strokes |
| | `trim_start_points` | Points dropped from the start of each stroke before matching (default 4, about 2 cm), which removes the tail made as the trigger/pinch engages |
| | `match_in_background` | Match on a worker thread (default on) so release never drops a frame |
| Tuning | `distance_tolerance` | How fast confidence falls off (lower = stricter) |
| | `rotation_tolerance` | Accept drawings tilted by up to about this many degrees (default 10) |
| | `corner_sensitivity` | Weight for each point's local bend vs. curves (0 = classic $P) |
| | `corner_weight` | Confidence lost per sharp corner of difference (default 0.15; 0 = off) |
| | `corner_tolerance` | Corners of difference allowed for free (default 1) |

## Adding and removing shapes

Normally you add or delete `.svg` files. From code:

```gdscript
drawer.shape_folder = "res://shapes/level_2"   # switch shape sets
drawer.reload_shapes()                         # re-scan after adding files
drawer.set_shape_enabled("heart", false)       # toggle any shape by name
drawer.remove_shape("spiral")
drawer.add_shape("L", PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(0.6, 0)]))
drawer.add_shape_template(preload("res://shapes/lightning.tres"))

# Record a shape in VR: draw it, then
var t := drawer.add_shape_from_last_stroke("my_rune")
ResourceSaver.save(t, "user://my_rune.tres")
```

Template points are 2D with +Y up, as the person drawing sees them. Several
templates can share a name; the best one wins.

## Debug view: the 2D plane representation

Turn on **`debug_view`** (Debug group) to show a panel after each match. It
shows what the recognizer actually saw:

- **Blue line:** your stroke flattened onto its best-fit plane. The dot marks
  where you started.
- **White dots:** the 32 resampled points $P compared.
- **Orange squares:** the sharp corners found, with "corners N (shape
  expects M)". Runners-up show their expected count in [brackets].
- **Circles:** the best-matching template, scaled onto your stroke. It's drawn
  in the rotation variant that won. Green means recognized, red means
  rejected.
- **Text:** the winner with its confidence and the threshold, plus the
  runners-up along the bottom. Faint axes show the plane's right and up.

`debug_view_placement` sets where the panel goes:
- `BESIDE_STROKE` (default) puts it next to your 3D line, on the same plane.
- `ON_STROKE` lays it exactly over the line, at the same scale.

For a fixed panel somewhere in the world, add a `ShapeDebugView` node
yourself, set its `drawer`, and use `placement = AT_NODE`.
`ShapeDebugView.get_texture()` returns the panel image, if you want it on a
2D UI too.

The same data is in every `ShapeMatchResult`: `stroke_2d`, `plane_origin`,
`plane_basis`, `candidate_cloud`, `template_cloud`, `cloud_scale` and
`cloud_center`.

## Signals and results

- `stroke_started`, `stroke_point_added(point)`, `stroke_finished(points)`
- `length_changed(length)`, `length_limit_reached`
- `shape_matched(result)` fires on every match. `shape_recognized(name, confidence, result)`
  fires when the match meets the threshold, and `shape_rejected(result)` when it doesn't.

`ShapeMatchResult` has `shape_name`, `confidence` (percent), `accepted`,
`scores` (percent per shape), `get_ranked_names()`, `stroke_2d` and `stroke_3d`.

`recognize(points3d)` matches any 3D stroke synchronously. With
`match_in_background` on, `end_stroke()` returns `null` and the result
arrives by signal.

## How it works

1. **Projection** (`StrokeProjector`): PCA finds the stroke's best-fit plane.
   The 2D axes come from the headset, so the result is right-reading and
   upright no matter where you face. Straight lines face the viewer, and
   shapes drawn flat on a table use "away from you" as up.
2. **Recognition** (`PointCloudRecognizer`): $P (Vatavu, Anthony & Wobbrock,
   2012). Each cloud is resampled to 32 points, scaled and centered, then
   compared with greedy weighted cloud matching. Stroke direction and start
   point don't matter. Two optional extras are on by default:
   - each template is also tried rotated ±`rotation_tolerance`°, so a slightly
     tilted square still beats a circle (plain $P is not rotation-invariant);
   - a turning-angle feature (from $P+) separates corners from curves.

   Set both to 0 for textbook $P.
3. **Corner check** (`CornerDetector`, based on ShortStraw/IStraw): counts the
   sharp corners in the drawing. It measures over a window of points, so
   jitter, start/end hooks and the seam of a closed shape aren't counted.
   This is what separates shapes $P finds similar, such as a circle (0
   corners) and a diamond (4).
   - **Expected range:** each template gets one, found by also counting
     corners on wobbly copies of it. Polygons stay exact (a diamond is 4),
     while tight curves widen (a spiral's centre gives 1–3).
   - **Penalty:** each corner outside the range, beyond `corner_tolerance`,
     costs `corner_weight` of that shape's confidence.
   - **Multi-stroke templates are not corner-checked.**
   - **Test results** (`tests/test_circle_diamond.gd`), with sloppy circles
     and diamonds: the median lead of the right shape over the other went from
     about +18 to about +45 points, and from +4 to +23 or more in the worst
     5% of drawings. Circles went from 96 to 100 out of 100 and diamonds from
     100 to 96. The new misses are diamonds so rounded they barely have
     corners, and most fall below the threshold.
4. **Confidence**: `(1 - avg_point_distance / distance_tolerance) × 100`,
   clamped, then multiplied by the corner penalty.
   In the bundled tests, distorted versions of the built-in shapes score 72–93%,
   and random scribbles score at most 33%.

## Tests

```
godot --headless --path . -s res://tests/test_svg.gd
godot --headless --path . -s res://tests/test_corners.gd
godot --headless --path . -s res://tests/test_circle_diamond.gd
godot --headless --path . -s res://tests/test_recognizer.gd
godot --headless --path . -s res://tests/test_drawer.gd
godot --headless --path . -s res://tests/test_demo_loads.gd
# Renders the debug panel to PNGs (needs a display):
godot --path . --xr-mode off -s res://tests/render_debug_view.gd -- /some/dir
```

## Demo

The demo is a VR scene and needs the [Godot XR Development Kit](https://github.com/GodotVR/godot-xr-development-kit) (GXDK). Clone it into `addons/godot-xr-development-kit` first:

```bash
git clone https://github.com/GodotVR/godot-xr-development-kit /tmp/gxdk
cp -r /tmp/gxdk/addons/godot-xr-development-kit addons/
```

Then enable it in **Project Settings > Plugins**.

## Tests

```bash
godot4 --headless --path . --script res://tests/test_recognizer.gd
godot4 --headless --path . --script res://tests/test_drawer.gd
godot4 --headless --path . --script res://tests/test_svg.gd
```

## License

MIT, see [LICENSE](LICENSE). Made by Bearsif Industries.
