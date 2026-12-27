# Store listing: XR Shape Draw

Draft for the Godot Asset Store (store.godotengine.org). Copy each field into
the asset's Settings, Media and Versions tabs.

## Settings

**Asset name:** XR Shape Draw

**Publisher:** Bearsif Industries

**Summary:** Draw in the air with a VR hand or controller and recognize the shape you drew (circle, star, arrow...) from SVG templates.

**Description:**

Draw a line in 3D with your VR hand and recognize the shape with the
**$P point-cloud recognizer**. Each match returns a confidence from 0 to 100%,
and you set the minimum threshold.

Shapes come from **SVG files in a folder**: drop `lightning.svg` into
`res://shapes/` and the drawer matches "lightning".

Works with **Godot XR Development Kit (GXDK)** (`GXDKCollisionHand`) and with any plain
`XRController3D`. The addon itself depends only on core Godot 4.7.

Install by copying `addons/xr_shape_draw` into your project's `addons` folder. Full documentation, a demo project and tests are in the source repository.

**Dependencies:** None required. Works with GXDK hands or plain XRController3D nodes.

**Asset type:** Addon

**Category:** 3D (pick the closest available)

**Tags:** vr, xr, gesture, recognition

**License:** MIT

**Source code link:** (the repository URL once it's published)

**AI usage disclosure:** Yes. Parts of this addon's code and documentation were written with AI assistance and then reviewed and tested. (The store makes this field mandatory when AI was used; adjust the wording if you prefer.)

## Media

**Thumbnail (16:9):** `media/thumbnail.png`

**Screenshots:** `media/screenshot_demo.png`, `media/screenshot_scene.png`

## Version 1.0.0

**Files:** the ZIP from `git archive` (see `RELEASING.md` in the parent folder); it contains only `addons/xr_shape_draw`.

**Minimum Godot version:** 4.7 (developed and tested on 4.7.2)

**Changelog:** see `CHANGELOG.md`.
