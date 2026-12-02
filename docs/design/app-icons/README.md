# WhiskyMac App icon review — 2026-11-28

Status: **UNAPPROVED, LOCAL REVIEW ONLY**. This directory is outside all Git worktrees and is not read by build/release scripts. No candidate is installed, registered with LaunchServices, added to a selector, exported as ICNS, or shipped.

## Existing default — editable reconstruction

No original layered App-icon source was found in the repository, local refs, or this conversation. The approved default is the raster `Assets/icon.png` / `Assets/icon.icns`. The historical image-generation master is also a PNG; `Assets/Symbols/WhiskyMac.svg` is a different menu-bar symbol and was not used as the default source.

- `sources/00-Default-Faithful-Redraw.svg`: newly reconstructed editable paths and gradients, **not** the original source. Named groups contain background, glass/stem/base, whisky, foam, lemon, aroma, and lighting/shadow.
- `renders/Original-Bundled-Default.png`: untouched copy of the release default.
- `renders/00-Default-Faithful-Redraw.png`: 1024 × 1024 reconstruction preview.
- `Default-Original-vs-Editable-Redraw.png`: original and reconstruction at equal size.

Geometry and shading are reconstructed. Slight outline irregularities and the original generated grain are simplified, not embedded as a bitmap. The reconstruction does not replace the current app resources.

## Four design directions

1. `01-Midnight-Heritage`: deep forest night, pale brass glass outline, original recognizable V-bowl and lemon garnish.
2. `02-Amber-Glass`: editable gradient glass planes and highlights, warm amber liquid, translucent-looking stem.
3. `03-Two-Tone-Geometry`: ivory/green split tile, bolder geometric bowl and solid stem/base for small Dock sizes.
4. `04-Citrus-Paper`: layered paper palette, oversized citrus medallion and a compact foreground glass.

Each has an editable `sources/<name>.svg` and a matching `renders/<name>.png` at 1024 × 1024. All drawing and gradients are native SVG; `vector-audit.json` confirms there are no `<image>` elements. Background, artwork, decoration and lighting/shadow are named groups.

`Candidates-Equal-Size.png` compares the four options at equal size.
`Dock-Light-Wallpaper.png` and `Dock-Dark-Wallpaper.png` are **simulated** Dock previews on authored light/dark wallpapers, at 24/32/48/64 actual image pixels. They do not claim to be screenshots of an installed candidate.

PNG rendering uses macOS Quick Look with an explicit alpha mask matching the SVG's rounded background tile (Quick Look itself adds a white matte). The original default remains unmodified. Every candidate PNG has transparent exterior corners.

## Affinity native sources

Affinity 3.3.3.5004 connected through MCP, but `Document.load` returned `PERMISSION_DENIED` for the owned review SVG. No native `.af` file is claimed or provided. The editable SVGs can be opened in a vector editor independently.

## Approval boundary and subsequent ICNS

Choose/approve a candidate before any app integration. After approval, keep the SVG master, render the final full-resolution image, produce the macOS multi-size ICNS representations (16 through 1024 pixels, including Retina pairs), decode/verify the ICNS and only then add the approved resource to the app catalog. No candidate ICNS exists in this delivery.

## Separate app-icon selection feature

The release implementation lives in `/private/tmp/whiskymac-app-icon-release` on `codex/app-icon-choice-release`, based on `origin/main` at `8a8b6c9`. The approved catalog exposes only Default. Selection persistence, reset and missing-resource fallback use in-memory fixtures confined to tests. It changes the running app's Dock icon via AppKit; Finder/LaunchServices continue to use the bundled default. Details are in the independent commit's `docs/APP-ICON-SELECTION.md`.
