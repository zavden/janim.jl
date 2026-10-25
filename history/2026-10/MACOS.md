# Janim.jl on macOS (Apple Silicon) · suggestions for the agent

Written on 2026-10-21 on the Linux development machine (RADV, Fedora),
**without testing anything on a Mac**. These are suggestions, not fixed
instructions: each point says what I expect, where to look and how to
confirm it. If anything proves false, correct it here and say that it was false.

The sibling repo, Janim.py, has its own `MACOS.md`. Both libraries share
WGSL shaders and the major version of wgpu-native (v24), so what you learn
in one applies to the other. If you have both clones, read that file too.

## Results · 2026-10-21, macOS 26.6.2, Apple M1, Julia 1.12.6 (juliaup)

**The port is complete.** File rendering, the CLI with its daemon, and
the live window with keyboard and mouse were verified by Alex on
2026-10-21 on this M1 in both libraries; the first seven demos were
rendered at 1080p60 in both.

Tested on the Mac, section by section. Almost all expectations held;
differences are marked.

- **§1 · Prepare.** Confirmed. `brew install --cask font-dejavu` puts
  DejaVu fonts in `~/Library/Fonts`; `Pkg.instantiate()` downloads
  wgpu-native's `aarch64-apple-darwin` artifact and the rest, and
  Janim precompilation takes about 30 s. MacTeX's LaTeX and `dvisvgm`
  in `/Library/TeX/texbin` reach the daemon directly through `PATH`.
- **§2 · File rendering.** Works without code changes. The adapter is
  “Apple M1 · integrated · metal”, with empty `vendor` and
  `description` (slug `apple`, version `unknown`, as reported in the
  `# driver:` header). `JANIM_HEADLESS=1` gives the error listing
  adapters, as expected. No panics or absurd values: the bindings'
  ABI matches arm64, including callbacks taking `WGPUStringView` by
  value. Visually inspected and correct: `c1_01/01`, `c1_03/04_latex`,
  `c2_03/03_camera_3d`, `demo/03_portals`.
- **§3 · Metal.** Nothing looked WRONG in the tests, and §6 confirms
  it another way: pixel-for-pixel matches with Python in all five demos.
- **§4 · Daemon and CLI.** Confirmed: `daemon start` (2.4 s when warm
  with `nohup`), `render`, `frame`, `ping`, `status`, `check`
  (reports “yours” with `lsof`), `preview` and `stop`.
  Not tested: an orphan daemon.
- **§5 · The live window.** Implemented and tested. `bindings.jl` gains
  `struct WGPUSurfaceSourceMetalLayer`; `window.jl` gains
  `_cocoa_metal_layer!` and `_cocoa_sync_scale!`, using the Objective-C
  runtime through `ccall` (`/usr/lib/libobjc.A.dylib`), and
  `create_window` accepts `:cocoa`. QuartzCore required `dlopen`
  (GLFW links Cocoa and AppKit, not QuartzCore). The surface prefers
  `BGRA8UnormSrgb` (`BGRA8Unorm` is used), and offers Fifo and
  CopySrc. **Retina:** wgpu-native sets `drawableSize` to the
  framebuffer size (2560×1440 over 1280×720 points), and
  `contentsScale = backingScaleFactor` (2.0) is set on creation and
  reconfiguration, as GLFW does with Vulkan surfaces; in Janim.py,
  using the same layer, each frame pixel was measured to occupy
  exactly one 2×2 swapchain block. Two consecutive 3 s sessions
  (~27 fps) open and close cleanly; Wayland's focus drain does not
  interfere (no timeout); the `@async` playhead works on thread 1.
  From the daemon, two consecutive previews in the same daemon:
  the window opens from the `nohup` process, plays all 420 frames
  and closes with Esc (“OK preview closed”). **Keyboard and mouse:**
  tested manually by Alex, including camera movement: they work.
  Untested: closing via Ctrl-C in the daemon client.
- **§6 · Julia versus Python.** Done. Four demos matched byte for byte
  immediately; `11_chase_camera` differed in all 220 frames, and
  the cause was in Python: it merges consecutive meshes into one
  `draw_indexed`, and on Metal the interpolation of lit color depends
  on the call containing the triangle. Fixed in Janim.py (one call per
  mesh on Metal, as here); Janim.jl needed no changes. With that,
  all five demos match (140, 140, 180, 141 and 220 frames).
  Details are in Janim.py's `MACOS.md`, §7.
- **What proved false:** the panic, ABI and three suggested causes of
  discrepancies (fonts, libm, numpy) were not the problem.
- **Unchanged:** `glfw.jl`, `context.jl`, `live.jl`, `bin/janim`.

## Results · 2026-10-22, review after the Windows port (macOS 26.6.2, Apple M1, Julia 1.12.6)

**Nothing changed on the Mac.** Checked with a clean `main` clone
(`a17ef2e`) against the last `main` before the Windows port (`0c63cf3`),
following `LINUX.md` in this session:

- **Installation from scratch**: `Pkg.instantiate()` and Janim
  precompilation with the new `include_dependency` (30 s);
  `gpu_info()` reports “Apple M1 · metal · integrated”; cold rendering
  of `c1_01/01_how_janim_works.jl` from `julia --project=.` works.
- **Frames before and after, byte for byte** (`tapf.jl` from §6,
  640×360 at 10 fps): `01_multicam` (140), `03_portals` (140),
  `04_lorenz_glow` (180), `06_broadcast` (198, CRT with `select`),
  `07_text_mask` (141) and `11_chase_camera` (220) give the same
  hash lists in both checkouts. The five reference demos still match
  between Julia and Python.
- **CLI and daemon**, the full `LINUX.md` §4 pass except `-p` and
  the CLI window (they open something only Alex closes):
  `daemon start` (`nohup`), `ping`, `status`, `render -qs`,
  relative `-o` with `--out_dir` (joined), absolute `-o` with
  `--out_dir` (`_is_abs` WARN, absolute wins),
  `frame … --out_dir`, `-s --to 40 --no-tui`, the
  `file.jl:construct` address, `-j 2` (140 frames, 2 processes;
  same content as the single-process render, at 45 dB PSNR due to
  segment encoding, exactly as in Python), `-t` (ProRes 4444,
  `yuva444p12le`), `states`, and `check`/`finish` with an orphan
  daemon manually started on port 7400: `check` lists it as
  “orphan … listening” and exits 1; `finish` closes it
  (“closed 1 orphan daemon(s)”) while preserving yours, and
  `daemon stop` leaves no processes.
- **Live window** in-process (`setup_live` plus two sessions of
  `live(…; max_seconds = 3.0)`): Cocoa, `CAMetalLayer`,
  `contentsScale` 2.0, `drawableSize` 2560×1440 over 1280×720
  points, 82 presentations per session, no reconfigurations, closes
  cleanly. `JANIM_HEADLESS=1` still gives the error listing adapters.
- **All 12 demos at 1080p60** (`bin/janim render … -qh --only-cli`
  with the daemon), one at a time: 11 succeed; `12_motion_blur`
  fails because of “Fredoka Expanded”, as on Windows. Demos
  `01` through `07` match frame for frame with those rendered
  on 2026-10-21, before the Windows port.

**Julia versus Python in 1080p60 mp4s** (decoded and compared frame by
frame): `01`, `03`, `04`, `07` and `10` are identical.
`11_chase_camera` differs in 28 frames (972–1000, at 54–58 dB) despite
identical raw frames: the harness at 1920×1080/60 gives 1320 equal
hashes, and `frame 972` and `frame 990` through both CLIs give the
same pixels. The cause is the encoder: Janim.jl writes with FFMPEG_jll's
ffmpeg (x264 core 164), and Janim.py with the one on `PATH` (Homebrew
ffmpeg 9.0.1, x264 core 165). Use the harnesses to compare the libraries,
not mp4s. `02`, `05`, `06`, `08` and `09` differ in every frame,
as on Linux: in `08` and `09`, demo text names the language; in
`02`, `05` and `06`, the visible difference is `Tex` spacing
(Janim.jl separates glyphs; Python composes them with LaTeX kerning).
If unintended, this belongs to Janim.jl's `Tex`, not the port.

**1080p60 timings**, wall-clock time for the whole `bin/janim render`
process, one render at a time (Julia through the warm daemon, with
each file's settings); Windows figures are from `LINUX.md`, §5
(Ryzen 7 9700X, Radeon RX 9070 XT, DX12, cold Julia with the launcher):

| demo | frames | Mac Julia | Mac Python | Windows Julia | Windows Python |
|---|---:|---:|---:|---:|---:|
| 01_multicam | 840 | 9 s | 10 s | 10 s | 7 s |
| 02_pendulum_glow | 1356 | 82 s | 73 s | 18 s | 12 s |
| 03_portals | 840 | 16 s | 16 s | 13 s | 8 s |
| 04_lorenz_glow | 1080 | 163 s | 168 s | 16 s | 61 s |
| 05_rack_focus | 756 | 54 s | 54 s | 11 s | 6 s |
| 06_broadcast | 1188 | 11 s | 17 s | 13 s | 8 s |
| 07_text_mask | 846 | 38 s | 78 s | 12 s | 51 s |
| 08_light_vs_pigment | 708 | 40 s | 38 s | 10 s | 5 s |
| 09_reflection | 768 | 58 s | 59 s | 11 s | 6 s |
| 10_motion_blur | 540 | 6 s | 10 s | 9 s | 4 s |
| 11_chase_camera | 1320 | 15 s | 24 s | 15 s | 12 s |
| 12_motion_blur | — | fails | fails | fails | fails |
| total 01–11 | 10,242 | 492 s | 547 s | 138 s | 180 s |

In GPU-heavy demos (`02`, `04`, `05`, `08`, `09`), Julia and Python
take the same time on the M1: the bottleneck is the integrated GPU,
5 to 10 times slower than the RX 9070 XT.

## 0 · Working rules

- **The goal** is to make file rendering, the `bin/janim` CLI with
  its daemon, and the live window work on an M1.
- **Linux must not change.** Everything specific to macOS goes inside
  `Sys.isapple()`; on Linux, executed code and resulting frames must
  remain the same as today. Back on the Linux machine, repeat the
  frame comparison against the previous version.
- **There are no reference frames in the repo.** On Metal, many edges
  will shift by one pixel compared with Linux, so a byte difference
  is not a bug. Look for things that look WRONG. Inspect the scenes;
  exit 0 says nothing about what is on screen.
- **Commits only with Alex's permission, and never push.** One commit
  per fix, in Spanish, explaining why. No new dependency without asking.
  Only text and SVG in git.
- **Suggested order:**
  1. Install.
  2. Render a simple scene to a file.
  3. Test formulas, layers and 3D.
  4. Test the CLI and daemon.
  5. Leave the live window until last: it is all that remains to implement.

## 1 · Prepare the Mac

- **macOS 14 or later.** Janim.py requires it for its numpy wheel; Julia does not.
- **Julia 1.12 through juliaup**, native arm64. `Manifest.toml` was
  generated with 1.12.6.
- **Fonts:** `brew install --cask font-dejavu`. Examples require
  DejaVu Sans; a missing family or weight deliberately causes an ERROR,
  with no silent substitution. Some demos need other fonts, such as
  “Fredoka Expanded”; expect a named error if they are not installed.
- **LaTeX, optional, only for `Tex(…; via = :latex)`:** MacTeX or
  BasicTeX, plus `dvisvgm`. Both go in `/Library/TeX/texbin`.
  Check that directory is on the process's `PATH`, including the
  daemon's, not just the terminal's.
- **ffmpeg, Typst, FreeType, GLFW and wgpu-native** come as Julia
  artifacts with `aarch64-apple-darwin` versions. Homebrew is not
  needed for them.

## 2 · Install and render to a file (should already work)

```bash
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. examples/tutorial/c1_01_basics/01_how_janim_works.jl
```

What the code already handles for macOS:

- **Backend.** `src/backend/wgpu/context.jl:242`,
  `_instance_backends()`, selects Metal on macOS, DX12 on Windows
  and Vulkan on Linux.
- **Native library.** `Artifacts.toml` includes wgpu-native
  v24.0.0.1 for macOS aarch64, and
  `src/backend/wgpu/bindings.jl:16-17` opens
  `libwgpu_native.dylib`. It downloads with `Pkg.instantiate()`
  and opens on first use.
- **GLFW platform.** `src/backend/glfw.jl:186` only decides
  “no display” on Linux, and `glfw.jl:250` already maps Cocoa to `:cocoa`.
- **CLI.** `bin/janim` has already run on this M1 with Apple's bash 3.2.
  It uses:
  - `readlink -f` (`:270`), requiring macOS 12.3 or later;
  - `open` instead of `xdg-open` (`:301-316`);
  - `nohup` when `setsid` is absent (`:336-350`);
  - `lsof` when `ss` is absent (`:405-422`).

Expected failures, in order of likelihood:

1. **`JANIM_HEADLESS=1` does not work on macOS.** It requests Mesa's
   CPU adapter (lavapipe), absent on macOS. Without that variable,
   the M1's integrated GPU is selected: `_choose_adapter` in
   `context.jl`, below line 280. The error listing adapters is correct.
2. **A wgpu-native panic ABORTS the Julia process** without a Julia stacktrace.
   - Aborting wgpu-native functions were excluded from the bindings,
     but Metal has its own assertions that never fired on Vulkan.
   - If Julia dies abruptly, repeat with `JANIM_WGPU_LOG=info`
     (or `debug`) and inspect the last call.
3. **The bindings' ABI.** `bindings.jl` was generated by measuring
   the C ABI on Linux x86_64.
   - macOS arm64 is also LP64, so everything should match.
   - If errors are absurd (garbage fields, impossible states), compile
     minimal C with the artifact's `wgpu.h`
     (`~/.julia/artifacts/<hash>/include`) and print
     `sizeof`/`offsetof` for suspicious structs.
   - Callbacks receive `WGPUStringView` by value: on arm64 this
     travels in registers. Suspect this if a callback reads garbage.
4. **The driver slug** (around `context.jl:572`) only names the
   `# driver:` header. Make sure a new Metal name breaks nothing
   during rendering.

Once the first mp4 looks right, test in this order:

- **Formulas:** `examples/tutorial/c1_03_groups_and_text/06_tex_transformations.jl`,
  and with LaTeX, `…/04_latex.jl`.
- **Layers and effects:** `examples/gallery/06_effects.jl` and
  `examples/demo/03_portals.jl`.
- **3D:** `examples/tutorial/c2_03_camera/03_camera_3d.jl` and
  `examples/demo/07_text_mask.jl`.
- **Particles and Bloom:** `examples/demo/04_lorenz_glow.jl`.
  Its entry point uses `motion_blur = 4`, rejected on all platforms:
  remove it for testing, or use the scene through §6's harness.

Inspect each Transform's midpoint, the first frame and the last:

```bash
ffmpeg -i x.mp4 -vf "select='eq(n,K)'" -vframes 1 fK.png
```

## 3 · What may look WRONG on Metal (not just different)

- **Fills with holes or disappearing fills.** Filling uses
  stencil-then-cover (`shaders/stencil.wgsl` and `cover.wgsl`).
  - The curve is clipped with `sample_mask` under MSAA ×4.
  - The cover pass uses depth bias (`depthBiasSlopeScale = 1`),
    whose semantics differ between APIs.
- **Notched straight edges or stray triangles.** Thin fill triangles
  are discarded using a window-pixel threshold
  (`shaders/inserts/thin_triangle.wgsl`, τ = 2⁻⁹).
  It was measured on RADV and lavapipe, not Metal.
- **Odd stroke widths:** the `smoothstep` calls in `shaders/stroke.wgsl`.
- **Washed-out or changed layer colors:** the compositor works in
  linear light on `rgba16float` textures; sRGB conversions live in
  `shaders/inserts/srgb.wgsl`.
- **Precision:** naga translates WGSL to MSL, and Metal's
  transcendental functions (`pow`, `exp`, `sin`) may not produce
  the same bits as Vulkan.
- **What should not change:** geometry is computed on the CPU with
  Julia arithmetic, without system libm. If the last bit differs,
  suspect `muladd`: the M1 always has FMA, and LLVM may fuse
  differently across architectures.

## 4 · The daemon and CLI

```bash
bin/janim daemon start
bin/janim render examples/demo/03_portals.jl -ql -p     # -p opens with open
bin/janim frame examples/demo/03_portals.jl 60 f.png -ql
bin/janim ping
bin/janim daemon stop
```

- **Startup logs** go to `~/.cache/janim/daemon.log`. If the daemon
  dies on startup, the CLI prints the log's tail.
- **The daemon listens on `127.0.0.1:7318`.** `JANIM_PORT` changes it.
- **`bin/janim check`** uses `ps` and `lsof`. Check it with a live
  daemon and an orphan.

## 5 · The live window: what remains to implement

Currently `src/backend/wgpu/window.jl:105-116` creates surfaces only
for Wayland and X11. On macOS it reports “the preview surface on the
cocoa platform is not supported”. Suggested steps:

1. **The C struct.** `bindings.jl` already has
   `WGPUSType_SurfaceSourceMetalLayer` (line 367), but not the struct.
   Add it beside `WGPUSurfaceSourceXlibWindow` (around line 943),
   with the same layout:
   `struct WGPUSurfaceSourceMetalLayer; chain::WGPUChainedStruct; layer::Ptr{Cvoid}; end`.
2. **The CAMetalLayer**, using the Objective-C runtime through
   `ccall`. This is the wgpu-native example's recipe:
   - `ns_window = glfwGetCocoaWindow(handle)` (from `GLFW_jll.libglfw`);
   - `view = [ns_window contentView]`;
   - `layer = [CAMetalLayer layer]`;
   - `[view setWantsLayer:YES]` and `[view setLayer:layer]`.

   In Julia: `ccall((:objc_getClass, "libobjc"), …)`,
   `sel_registerName` and `objc_msgSend` with each message's signature.
   On arm64 there are no `_fpret`/`_stret` variants. Before requesting
   `CAMetalLayer`, load QuartzCore with
   `Libdl.dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore")`,
   or the class will not exist. The Python reference is the `darwin`
   branch of `get_surface_id_from_info` in
   `wgpu/backends/wgpu_native/_helpers.py` (wgpu-py 0.21.0).
3. **Retina.** The presenter already uses `_framebuffer_size`
   (physical pixels, `window.jl:229`, `:381`, `:400`): twice the
   window size on Retina. Also set
   `[layer setContentsScale: [ns_window backingScaleFactor]]`,
   or the image will be blurry or occupy a quarter of the window.
   In the OpenGL era, this error produced a black window on this M1.
4. **Format and mode.** `window.jl:164-191` reads surface
   capabilities: Metal's preferred format will be `bgra8unorm`,
   already handled, and Fifo mode exists.
5. **The main thread.** Cocoa requires windows and events on the main thread.
   - Preview advances with `@async` (`src/interactive/live.jl:273`),
     running on thread 1, which should work.
   - Encoder `Threads.@spawn` calls (`backend/video_impl.jl`,
     `wgpu/pipeline.jl:136`) do not touch GLFW.
   - If the window freezes or the process dies when opening it,
     first check for GLFW calls outside thread 1.
6. **The Wayland patch.** `close_context` (`glfw.jl:63-160`)
   hides the window and pumps events before destroying it, for
   GLFW's key-repeat timer on Wayland. If it interferes on macOS
   (close delays, odd events), restrict it to Linux.
7. **The mouse on Retina.** Cursor coordinates are logical; the
   framebuffer uses physical pixels. If orbiting or dragging runs
   at double or half speed, the mix is in `src/interactive/controls.jl`.
8. **Preview from the daemon.** The daemon starts with `nohup` and
   opens the window from its process. If `bin/janim preview x.jl`
   fails but `julia --project=. -e 'using Janim; live("x.jl")'` works,
   the background process is the cause. Start the daemon in the
   foreground to isolate it.

Test with `bin/janim examples/demo/03_portals.jl`: keys (space, `,`/`.`,
←/→, `[`/`]`, Esc), mouse, resizing if applicable, and opening and
closing two consecutive previews in the same daemon.

## 6 · A tool without Linux: Julia versus Python on the same Mac

On Linux (RADV, 640×360 at 10 fps), these five demos produce
**byte-identical frames** in Janim.jl and Janim.py, measured on 2026-10-21:

| demo | frames |
|---|---|
| `01_multicam` | 140 |
| `03_portals` | 140 |
| `04_lorenz_glow` | 180 |
| `07_text_mask` | 141 |
| `11_chase_camera` | 220 |

The others already differ on Linux: 08 because of on-screen text, and
02, 05, 06 and 09 for uninvestigated reasons. Do not use them for this.
Both libraries compile the same WGSL with wgpu-native v24, so they
should still match on the Mac.

- **If they match** and look right, that is strong evidence that the
  Metal path is correct in both.
- **If they differ on the Mac** but match on Linux, the difference
  lies in what each does differently on macOS: new platform code,
  or fonts. Python must search the same directories in the same
  order as FreeTypeAbstraction (see its `MACOS.md`).

Save these two harnesses outside the repo. Julia's:

```julia
# tapf.jl — julia --project=<Janim.jl> tapf.jl SCENE.jl OUTPUT.json
using Janim, SHA
path, out = ARGS
m = Module(:scene); Core.eval(m, :(include(x) = Base.include($m, x)))
include_string(m, read(path, String), path)
taps = String[]; lk = ReentrantLock()
Janim._FRAME_TAP[] = (k, b) -> lock(lk) do; push!(taps, bytes2hex(sha256(b))); end
Base.invokelatest(Janim.Scene, Base.invokelatest(getfield, m, :construct);
    output = joinpath(mktempdir(), "x.mp4"), fps = 10, resolution = (640, 360), progress = false)
write(out, "[" * join(repr.(taps), ", ") * "]")
```

Python's, using Janim.py's venv. Classes are `Multicam`, `Portals`,
`LorenzGlow`, `TextMask` and `ChaseCamera`:

```python
# tapf.py — <Janim.py>/.venv/bin/python tapf.py <Janim.py> SCENE.py Class OUTPUT.json
import hashlib, importlib.util, json, sys, tempfile
from pathlib import Path
root, path, cls, out = sys.argv[1], Path(sys.argv[2]), sys.argv[3], sys.argv[4]
sys.path.insert(0, root)
spec = importlib.util.spec_from_file_location("scene_under_test", path)
mod = importlib.util.module_from_spec(spec); sys.modules[spec.name] = mod
spec.loader.exec_module(mod)
taps = []
scene = getattr(mod, cls)(output=str(Path(tempfile.mkdtemp()) / "x.mp4"), fps=10,
    resolution=(640, 360), progress=False,
    frame_tap=lambda i, px: taps.append(hashlib.sha256(bytes(px)).hexdigest()))
scene.run()
Path(out).write_text(json.dumps(taps))
```

**Compare the lists frame by frame.** Each list is computed in its own
process; never run two renders in one.

**Determinism:** the same scene in two Mac processes must give the same
frames. This is Janim's central property and should not depend on the
GPU. Check a couple of scenes.

**Another possible reference:** Alex can render keyframe PNGs on Linux
and send them to you. They do not go in the repo. Compare those by eye
or with a measured tolerance, never byte for byte.

## 7 · What is not a Mac problem

- **Video motion blur does not exist** on any platform.
  `Scene` rejects `motion_blur > 1` and the CLI rejects
  `--motion-blur`. Demos 10 and 12 and the `c3_05_motion_blur`
  lessons explain this and fail the same way on Linux.
- **The manual says “one scene per file”**, but `file.jl:name` works.
- **A `gaussian-kernel-radius-limit` warning** in scenes with large
  Bloom is informational, not an error.

## 8 · When finished

Record here what you confirmed and what proved false, and replace
“Linux only” in the relevant README section with what actually works,
including the macOS version and chip tested.
