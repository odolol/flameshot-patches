# literally everything here is vibe coded with chatgpt and the documentation was written by qwen and edited by chatgpt LOL

Flameshot Patches

Unofficial patches for [Flameshot](https://github.com/flameshot-org/flameshot):

- **Smart Erase** fills a selected rectangle by repeating matching opposite edges, or with an opaque color sampled at mouse-down. Inspired by ShareX.
- **Scrolling Capture** stitches a manually scrolled region into a single image for annotation and export. Tested on Sway.

These are separate `git format-patch` files based on the upstream commit in `upstream-base.txt` (`00167c5ba50415aba3565e9751bdafa9130339d2`). Either patch can be used independently. See [technical documentation](docs/technical.md) for implementation details.

## Supported environments

| Feature | Requirements |
| --- | --- |
| Smart Erase | A working upstream Flameshot capture environment (X11 or Wayland). |
| Scrolling Capture | Sway, the Wayland protocols listed below, and `slurp`. Other wlroots compositors may work but have not been verified. |

## Dependencies

Use the normal upstream build dependencies, including a C++20 compiler, CMake, Git, Qt 6 development components (including SVG, D-Bus and LinguistTools), and upstream's configured dependencies. Smart Erase adds no runtime dependencies.

For scrolling capture:

- Build: `pkgconf` (or a compatible pkg-config implementation), `wayland-client` development files, and `wayland-scanner`.
- Runtime: `libwayland-client` and `slurp` (required for region selection).
- Compositor: `zwlr_screencopy_manager_v1` v3 and `wl_output` v4.

On Arch/Artix, `wayland` provides the client library and scanner; `qt6-tools` provides LinguistTools. The normal upstream capture backend is still required for ordinary screenshots.

## Apply both patches

From a directory containing this patch collection as `flameshot-patches/`:

```sh
git clone https://github.com/flameshot-org/flameshot.git flameshot
git -C flameshot worktree add --detach ../flameshot-local "$(cat flameshot-patches/upstream-base.txt)"
git -C flameshot-local apply --check ../flameshot-patches/patches/0001-smart-erase.patch && \
  git -C flameshot-local apply ../flameshot-patches/patches/0001-smart-erase.patch && \
  git -C flameshot-local apply --check ../flameshot-patches/patches/0002-scrolling-capture.patch && \
  git -C flameshot-local apply ../flameshot-patches/patches/0002-scrolling-capture.patch
```

Use a fresh worktree with no unrelated changes. Both patches touch `capturewidget.cpp`; plain sequential `git apply` permits these changes, while `apply.sh` refuses to forward-apply a patch to already modified target files. Do not run the wrapper twice on an uncommitted combined tree.

If an application fails, stop. Inspect the conflict and update the patch in a separate disposable worktree before retrying. Do not force a conflicting patch onto a checkout.

## Build and run

```sh
flameshot-patches/build.sh flameshot-local ./flameshot-local-build -- -DENABLE_SCROLL_CAPTURE=ON
./flameshot-local-build/src/flameshot gui
./flameshot-local-build/src/flameshot scroll
```

Run the commands after a successful patch application. Quit any running stock Flameshot instance normally before testing the patched executable, or use a separate desktop session. The build helper does not install the binary or start a daemon.

Usage: `build.sh SOURCE [BUILD_DIR] [-- CMAKE_OPTIONS...]`. If omitted, the build directory is `${XDG_CACHE_HOME:-$HOME/.cache}/flameshot-patches/` followed by the first 16 hexadecimal characters of the SHA-256 of the resolved source path. The executable is `src/flameshot` inside the chosen build directory. Use the printed path to run it.

CMake options after `--` must be `-D` arguments. For a combined build, explicitly enable scrolling capture so missing build dependencies cause an error rather than silently disabling it. `-DENABLE_IMGUR=ON` is optional. The build helper uses `CMAKE_BUILD_PARALLEL_LEVEL` if set, otherwise `nproc`.

## Apply a single patch

In a fresh checkout or disposable worktree, the wrapper defaults to Smart Erase:

```sh
flameshot-patches/apply.sh flameshot-local
```

For scrolling capture alone, use a separate clean worktree in place of `flameshot-local`, or start with a fresh one:

```sh
flameshot-patches/apply.sh flameshot-local 0002-scrolling-capture.patch
```

The wrapper checks applicability, treats an already-applied patch as a successful no-op, and protects modified target files. For a Smart Erase-only build, omit `-DENABLE_SCROLL_CAPTURE=ON`. For a scrolling-only build, explicitly enable it as above.

## Arch/Artix packaging with Paru

[Paru](https://github.com/Morganamilo/paru) can retrieve the AUR `flameshot-git` recipe:

```sh
paru -G flameshot-git
cd flameshot-git
cp ../flameshot-patches/patches/0001-smart-erase.patch .
cp ../flameshot-patches/patches/0002-scrolling-capture.patch .
```

The example assumes the patch collection is in a sibling directory. Review the downloaded PKGBUILD and keep its existing dependencies, sources, checksums and build options. Add the following after the existing array declarations (do not replace the existing entries):

```bash
depends+=('wayland' 'slurp')
makedepends+=('pkgconf')
source+=('0001-smart-erase.patch' '0002-scrolling-capture.patch')
md5sums+=('785f4e4dedf39296057b1a8637d9dbe5'
          '5922bde5273dc0f5241e954064ac93e2')
```

Add a `prepare()` function if none exists, or integrate these commands into the existing one after its source setup. The example uses the recipe's `_pkgname` source directory:

```bash
prepare() {
    cd "${srcdir}/${_pkgname}" || return 1
    git apply --check "${srcdir}/0001-smart-erase.patch" || return 1
    git apply "${srcdir}/0001-smart-erase.patch" || return 1
    git apply --check "${srcdir}/0002-scrolling-capture.patch" || return 1
    git apply "${srcdir}/0002-scrolling-capture.patch" || return 1
}
```

Add `-DENABLE_SCROLL_CAPTURE=ON` to the existing CMake configure command in `build()`, preserving its other arguments. The patches target a specific upstream commit, so review the recipe's Git source revision. A moving upstream branch may no longer accept them; pin the source to the documented base for reproducibility, or review and update the patches separately before building a newer revision.

Build and install from the modified recipe directory as an ordinary user:

```sh
makepkg -si
```

Alternatively, use `paru -Bi .`. The `flameshot-git` recipe declares `provides` and `conflicts` for `flameshot`; let the package manager handle replacement during installation.

## Keeping local packaging changes

Keep the modified PKGBUILD and both patch files together in a persistent checkout and back them up. Rebuild from that checkout when needed; a normal Paru upgrade does not automatically discover arbitrary local recipes.

For recipes managed in Paru's own clone directory, local commits can preserve recipe changes across updates, with Git attempting to merge incoming AUR changes. `SaveChanges` commits PKGBUILD edits made during Paru's review process; it is not a backup of arbitrary external files. Ensure the patch files are also preserved. `Devel` checks tracked Git-based AUR packages for upstream changes during upgrades; it does not update the patches or guarantee compatibility. See `paru(8)` and `paru.conf(5)`.

Review incoming changes, dependency lists, patch checksums and applicability before every rebuild. If a conflict occurs, stop and resolve it in a disposable worktree.

## Smart Erase

Open `flameshot gui`, select **Smart Erase** (default shortcut `W`), then click and drag. If the toolbar is customized, enable Smart Erase in Interface settings. Custom shortcut assignments take precedence.

The tool compares the left and right inside columns for exact pixel equality. If identical, it repeats the matching column across the rectangle. Otherwise, it compares the top and bottom rows and repeats the matching row if identical. If neither pair matches, it fills the rectangle with the opaque RGB color sampled at mouse-down. It does not blur or inpaint.

Shift constrains the rectangle to a square, Ctrl while dragging moves it, and right-click during the drag cancels. Finished annotations use Flameshot's normal layer selection, movement, undo and redo.

## Scrolling capture

Run `flameshot scroll`, select a rectangle using `slurp`, and manually scroll the target application. Move slowly enough that consecutive frames overlap.

| Command | Action |
| --- | --- |
| `flameshot scroll` | Start capture, or pause an active capture and open the preview with Resume, Finish and Cancel controls. |
| `flameshot scroll --finish` | Finish capture and open the stitched image in the annotation editor. |
| `flameshot scroll --cancel` | Cancel the capture. |
| `flameshot scroll --status` | Report the current session state. |

The paused preview shows the last accepted frame. Resume continues capture; Finish opens the full stitched image in the annotation editor. Use scrollbars or the mouse wheel to navigate the image and Ctrl+wheel to adjust tool size. Save and clipboard use Flameshot's export functionality; Imgur is available if enabled at build time.

Optional Sway bindings:

```sway
bindsym $mod+Shift+s exec flameshot scroll
bindsym $mod+Shift+Return exec flameshot scroll --finish
bindsym $mod+Shift+BackSpace exec flameshot scroll --cancel
```

If testing an uninstalled build, substitute the path to its executable. The patched tray menu also offers Scrolling Capture.

## Limitations and troubleshooting

- Scrolling capture is manual, vertical, and limited to a region on one output. Rotated or flipped outputs are unsupported.
- Supported shared-memory formats are XRGB8888, ARGB8888, XBGR8888 and ABGR8888. HDR and 10-bit capture are unsupported.
- The final stitched image is limited to 32 Mi pixels (33,554,432 pixels) and 32,000 pixels along either axis. Individual capture frames also have a 32,000-pixel per-axis limit.
- If overlap is lost or ambiguous, the last verified image is retained. Scroll back slowly to reconnect, or finish the partial capture. Repetitive content and animation can interfere with matching.
- Exclusive fullscreen windows can obscure the preview or editor; use a normal window when possible.
- If scrolling capture is missing, verify that it was enabled in the build, that `slurp` is installed, and that the compositor exposes the required protocols.
- If upstream changes break patch application, stop and inspect the conflict in a disposable worktree. Update and test the patch before using it on a newer revision.

## License and acknowledgments

The patch collection is licensed under GPL-3.0-or-later; see [LICENSE](LICENSE). The bundled wlr-screencopy protocol XML retains its MIT license and copyright notices for Simon Ser (2018) and Andri Yngvason (2019).

[ShareX v22.5.0](https://github.com/ShareX/ShareX/tree/706503d26ebbbfc9d3b5a1130693c9c2733eaad5/ShareX.ImageEditor) is a behavioral reference for Smart Erase; no ShareX code is bundled. This collection is not an official Flameshot or ShareX release.
