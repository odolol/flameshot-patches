# Technical documentation

The two independent patches target Flameshot commit `00167c5ba50415aba3565e9751bdafa9130339d2`, also recorded in `upstream-base.txt`. See the [README](../README.md) for build, packaging and usage instructions.

## Smart Erase (0001)

Smart Erase is a native Qt annotation tool. It samples the original capture rather than the already annotated preview. The implementation uses the following precedence:

1. Compare the left and right inside columns for exact per-pixel equality, including alpha. If identical, retain the matching column as a one-pixel-wide strip and repeat it horizontally across the region.
2. Otherwise compare the top and bottom inside rows in the same way. If identical, retain the matching row and repeat it vertically.
3. Otherwise fill the selected rectangle with the opaque RGB color sampled at mouse-down.

The comparison uses no tolerance. Columns take precedence when both pairs match. Press-point sampling is independent of drag direction, uses midpoint-to-even rounding, falls back to the image origin for an out-of-range point, and forces alpha to 255 for the solid fallback. Strip painting does not use smoothing. There is no blur, inpainting, or full-region comparison against a reference color.

The finished annotation retains its resolved strip or fill color; moving it or undoing and redoing it does not sample the destination again. Later layers can paint over it. The tool uses Flameshot's native rectangle gestures and layer selection conventions rather than reproducing ShareX's selection-handle interface.

Smart Erase registers tool ID 25, toolbar priority 11 and default shortcut `W`. An explicitly customized toolbar may require enabling the button in Interface settings; existing shortcut assignments take precedence. The patch adds no runtime dependencies beyond upstream Qt.

Behavioral reference: [ShareX v22.5.0](https://github.com/ShareX/ShareX/tree/706503d26ebbbfc9d3b5a1130693c9c2733eaad5/ShareX.ImageEditor), notably `SmartEraserAnnotation.cs` (`ConfigureFill`) and `EditorCore.cs` (`SampleCanvasColor`, `GetSnapshot`). No ShareX code is bundled.

## Scrolling capture (0002)

### Build configuration

The feature uses Qt and Wayland client shared-memory capture. Its build dependencies include a pkg-config implementation (`pkgconf` on Arch/Artix), `wayland-client` development files and `wayland-scanner`. Runtime dependencies include the Wayland client library and `slurp`; the latter is required to select the region.

CMake probes `wayland-client` using `pkg_check_modules` and locates `wayland-scanner` using `find_program`. `ENABLE_SCROLL_CAPTURE` defaults to the result of that build-dependency detection. Explicitly setting `-DENABLE_SCROLL_CAPTURE=ON` requires both dependencies and makes configuration fail if either is unavailable. Build-time detection does not check runtime compositor protocol availability or the presence of `slurp`.

On Arch/Artix, the `wayland` package provides both the library and scanner. For the AUR recipe, add `wayland` and `slurp` to `depends` and `pkgconf` to `makedepends`.

### Wayland capture and region selection

`WlrRegionCapture` uses `zwlr_screencopy_manager_v1` v3 and `wl_output` v4. The screencopy protocol XML is bundled at `src/scrollcapture/protocols/wlr-screencopy-unstable-v1.xml` by patch 0002. The core `wl_output` protocol comes from libwayland.

Sway is the tested compositor. Other wlroots compositors may expose compatible protocols, but their behavior has not been verified. The capture does not use PipeWire, a desktop portal, automatic scrolling or direct input-device access.

The selector starts `slurp -f '%o %X %Y %w %h %W %H'` and uses its result to identify a single output and output-local region. Failure to start `slurp` prevents selection. Cross-output regions and output transforms other than `WL_OUTPUT_TRANSFORM_NORMAL` are unsupported.

The supported shared-memory formats are XRGB8888, ARGB8888, XBGR8888 and ABGR8888. Rotated/flipped outputs, HDR and 10-bit formats are unsupported. A frame is limited to 32,000 pixels along either axis.

### Session control and editor

`ScrollSession` manages the interactive capture lifecycle. The D-Bus service name is scoped to the Wayland display: `org.flameshot.Scroll.d` followed by the hexadecimal SHA-256 of the `WAYLAND_DISPLAY` value. This allows a command invocation to control the corresponding active session.

- `flameshot scroll` begins selection when no capture is active. Invoking it again during capture pauses capture and opens a preview of the last accepted frame.
- The paused preview provides **Resume**, **Finish** and **Cancel** controls. Resume returns to capture; Finish ends capture and opens the stitched annotation editor; Cancel discards the session.
- `flameshot scroll --finish` finishes the capture and opens the annotation editor, rather than immediately exporting an image.
- `flameshot scroll --cancel` cancels the session; `flameshot scroll --status` reports its state.

The editor displays the full-resolution stitched image on a scrollable canvas and uses existing annotation and export functionality. Scrollbars and wheel input navigate the canvas; Ctrl+wheel changes tool size. Smart Erase is available in the combined build, subject to toolbar settings. Optional Imgur export depends on the upstream build option.

### Vertical stitching

`VerticalStitcher` matches overlapping frames and appends verified vertical content. Row hashing helps identify candidate overlaps; ambiguous or missing matches must not be treated as new content. Duplicate frames are not appended. Reverse scrolling can reconnect with previously captured content before capture advances again. Fixed interface elements, repeating content and animation can complicate matching.

When overlap cannot be established, the last verified image is retained. Scroll back slowly to regain overlap or finish the verified partial image. Capture is manual: the application does not generate scroll input.

Limits on the final stitched image:

- Maximum area: `32 * 1024 * 1024` pixels (32 Mi pixels, not 32 MiB).
- Maximum axis length: 32,000 pixels, including cumulative stitched height.

The frame dimension limit is also 32,000 pixels per axis; it is not a substitute for the cumulative final-image checks.

## Patch and build helpers

### `apply.sh`

Usage: `apply.sh SOURCE [PATCH]`. The default is `0001-smart-erase.patch`; `0002-scrolling-capture.patch` selects the independent scrolling patch. The wrapper checks applicability in both directions and returns success without changing anything for an already-applied patch. It refuses forward application when affected target files have staged or unstaged modifications or colliding files, and declines renames. Smart Erase also performs Python-based registration collision checks for tool ID 25, priority 11 and shortcuts `w`/`W`; Python 3 is needed for these wrapper checks.

Both patches modify `src/widgets/capture/capturewidget.cpp`. For a combined build, use sequential plain `git apply` in a clean disposable worktree, as shown in the README. A second wrapper invocation on an uncommitted first patch is not the combined-application workflow. The wrapper does not commit, switch branches or install software.

### `build.sh`

Usage: `build.sh SOURCE [BUILD_DIR] [-- CMAKE_OPTIONS...]`.

The default build directory is `${XDG_CACHE_HOME:-$HOME/.cache}/flameshot-patches/<source-key>`, where the key is the first 16 hexadecimal characters of the SHA-256 of the resolved source path. The executable is `<build-dir>/src/flameshot` and the helper prints its path.

The helper uses an out-of-source CMake build, rejects unsafe or mismatched build directories and accepts only `-D` CMake arguments after `--`. Build parallelism follows `CMAKE_BUILD_PARALLEL_LEVEL` or defaults to `nproc`. It does not install software or start services. Explicitly pass `-DENABLE_SCROLL_CAPTURE=ON` for scrolling-only or combined builds; `-DENABLE_IMGUR=ON` is optional.

## Patch maintenance and verification

| Patch | MD5 |
| --- | --- |
| `0001-smart-erase.patch` | `785f4e4dedf39296057b1a8637d9dbe5` |
| `0002-scrolling-capture.patch` | `5922bde5273dc0f5241e954064ac93e2` |

These values correspond to the distributed patches and are used in the packaging example. They are not authenticity guarantees.

When upstream changes prevent a patch from applying, stop and inspect the conflict. Work in a disposable worktree, update the affected patch deliberately, and verify applicability and behavior before distributing an updated patch. Do not bypass a failed application check. For a new release, test each patch independently and both together against the intended upstream base.

Smart Erase regression coverage should include matching columns and rows, precedence, opaque fallback, reversed drags, clipping, alpha and layer undo/redo. Scrolling capture coverage should include exact overlap stitching, duplicate and reverse frames, lost overlap, repeated content, fixed interface elements, final-image limits, output selection and annotation/export. Test the combined build as well as the packaging recipe. A successful patch application alone does not establish runtime compatibility.

## Licensing and attribution

The patch collection is GPL-3.0-or-later; see [LICENSE](../LICENSE). The bundled wlr-screencopy XML retains its MIT license, with copyright notices for Simon Ser (2018) and Andri Yngvason (2019). Its source is [wlr-protocols](https://github.com/swaywm/wlr-protocols/blob/b010a03648b88d143236de193bddbfea0c08bc84/unstable/wlr-screencopy-unstable-v1.xml). ShareX v22.5.0 is a behavioral reference only.
