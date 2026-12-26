# Visible Line DXF Exporter for SketchUp 8

A lightweight Ruby plugin for **Google SketchUp 8 (Ruby 1.8.6)** that extracts only the **visible model edges** from the current camera view and exports them as a clean **2D DXF** file.

No hidden back lines. No external dependencies. Just what you see on screen, ready for 2D CAD editing.
<img width="889" height="430" alt="image" src="https://github.com/user-attachments/assets/7e087114-8dca-4205-8ab5-78ebf264843d" />

## Features

- **SketchUp 8 / Ruby 1.8.6 Compatible:** Built and tested specifically for legacy SketchUp 8 environments.
- **Hidden-Line Removal via Raycasting:** Projects 3D edges to the current viewport and filters out occluded segments using `model.raytest`.
- **Perspective-Accurate Sampling:** Interpolates points in 3D space before projecting them to 2D screen coordinates.
- **Nested Groups & Components Support:** Recursively traverses groups and component instances while respecting hidden entities and layer visibility.
- **2D Segment Deduplication:** Automatically removes overlapping 2D line segments.
- **CAD-Ready Output:** Exports standard `LINE` entities on the `VISIBLE_EDGES` layer in millimeters (scaled at 96 dpi based on screen pixels).

## Installation

1. Download `visible_line_dxf.rb`.
2. Place it into your SketchUp 8 `Plugins` folder:
   - **Windows (default):** `C:\Program Files (x86)\Google\Google SketchUp 8\Plugins\`
   - **macOS:** `/Library/Application Support/Google SketchUp 8/SketchUp/Plugins/`
3. Restart SketchUp 8.

## Usage

1. Open your model in SketchUp 8.
2. Adjust the camera to the exact angle you want to export.
3. Go to **Plugins** → **Export Visible Lines to DXF**.
4. Choose a destination and save the `.dxf` file.

> **Note:** Output coordinates represent the current screen view in millimeters at 96 dpi (`1 px = 0.264583 mm`), not true 1:1 physical model dimensions.

## Tuning Parameters

If you encounter minor gaps on grazing outer edges or slight bleed-through in complex geometry, you can tweak the constants at the top of `visible_line_dxf.rb`:

| Constant | Default | Description |
| :--- | :---: | :--- |
| `SAMPLE_PIXELS` | `3.0` | Sampling interval in screen pixels along each edge. Lower values increase accuracy but slow down export. |
| `DEPTH_TOLERANCE` | `0.12` | Distance tolerance in SketchUp internal inches. Increase slightly if visible outer edges break up. |
| `EYE_PULL_RATIO` | `0.006` | Pulls the raytest target slightly toward the camera to prevent false self-occlusion on shared edges. |
| `STRICT_CENTER_RAY` | `true` | Requires the center ray to be unoccluded. Prevents bleeding through holes and sharp corners. |
| `CULL_ALL_BACKFACE_EDGES` | `false` | Set to `true` to skip edges where all adjacent faces point away from the camera. Keep `false` if inner walls of through-holes should be exported. |
| `DEDUPLICATE_2D` | `true` | Removes duplicate 2D line segments rounded to 0.01 mm. |

## Limitations

- Exported lines are subdivided into small `LINE` segments due to pixel-based raycast sampling.
- Sketchy Edges / artistic stroke styles are not reproduced; the plugin exports the underlying geometric edges.
- Very large models may take longer to process depending on `SAMPLE_PIXELS` and total edge count.

## License

MIT License
