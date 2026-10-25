# Janim.jl on Linux · confirming the Windows port left it unchanged · suggestions for the agent

Written on 2026-10-22 on the Windows 11 machine where the Windows port has
just been completed (`WINDOWS.md`, “Results” section), **without testing
anything on Linux** since then. The port's rule was that Linux and macOS
must remain unchanged: all Windows code goes behind `Sys.iswindows()` in
Julia and `((WIN))` in `bin/janim`, and the code executed and frames
produced on Linux must match those from before. This file says where to
look to confirm that, what remains untested on Linux (the README
installation commands), and what to decide. What I could check from here
(the diff, sources) is marked “verified”. If anything proves false,
correct it here and say that it was false.

The sibling repo, Janim.py, has its own `LINUX.md`. Both libraries share
WGSL shaders, and the only shared shader that changed is the same in both
(§2). Comparison harnesses are in this repo's `MACOS.md`, §6.

## Results · 2026-10-22, Fedora 44, Ryzen 7 9700X, Radeon RX 9070 XT (RADV, Mesa 26.2.5), Julia 1.12.6 (juliaup), sway 1.11 (Wayland) + Xwayland

**Nothing changed on Linux.** Completed §1 (what could be checked without
reinstalling Julia), §2, §3, §4 and §5 between `0c63cf3` and `main`
(`a17ef2e`), with two clean clones and a dedicated depot, on 2026-10-22.

- **§1 · Install.** All eleven packages in the README's `dnf` command
  exist in Fedora 44 repositories (`dnf repoquery`; only
  `texlive-preview` was missing locally, and it exists). Those in the
  `apt` command exist in Debian (`packages.debian.org`); nothing was
  installed. `Pkg.instantiate()` in the new clone precompiles Janim in
  18 s. A detail from the sibling README (Janim.py) also applies here:
  lessons `03_text`, `05_physics_warning` and `06_cli_and_farm` require
  Liberation Serif and Mono, absent from the `dnf`/`apt` commands
  (`liberation-fonts` on Fedora, `fonts-liberation` on Debian);
  they were installed here.
- **§2 · Frames, byte for byte.** The 119 scenes in `examples/`
  (including the three `construct_a/b/c` in `scenes/08_tux_wild.jl`
  and the two named scenes in `07_multiscene.jl`): **123 renders,
  8,053 frames, identical** before and after at 640×360 and 10 fps on
  RADV (one SHA-256 per frame through `_FRAME_TAP`, one process per
  side with each scene in its own module). `06_broadcast`, the CRT
  demo, gives the same 198 frames: `select` has the same value as
  `grille[col] = 1.0`. Julia versus Python (Janim.py on `main`):
  `01`, `03`, `04`, `07`, `11` match as on Windows, as do `10`
  (90 frames) and `12` (66; Fredoka is installed here); `02`, `05`,
  `06`, `08` and `09` differ, as before the port (`MACOS.md` §6).
- **§3 · Shared code.** `include_dependency`: on `main`, adding a
  comment to `effects.wgsl` makes the next `using Janim` recompile
  Janim (18.7 s), and restoring the file recompiles again; without
  changes, 0.7 s. With `0c63cf3`, the same comment did NOT trigger
  recompilation (the bug found on Windows). `gpu_info()` reports
  `radv`, `vulkan`, `Mesa 26.2.5`, `:discrete`; with
  `JANIM_HEADLESS=1`, llvmpipe and `:cpu`. The `:win32` branch of
  `_create_surface` is inert: the window opens on Wayland and X11
  (below). The daemon responds as before; `_is_abs`, `abs_path`,
  `_reply_path` and `_send` give the same Linux results as the old
  code (tested individually and through the CLI).
- **§4 · CLI, daemon and window.** The whole list, with the daemon on
  7391 and `xdg-open` replaced by a stub logging calls: `-p` calls
  it with the correct path; `-o out.mp4 --out_dir` joins paths;
  `-o /abs.mp4 --out_dir` warns and the absolute path wins;
  `frame … --out_dir`; `-s --to 40`; `x.jl:construct -s --to 10`;
  `-j 2` (140 frames, 2 processes); `-t` (ProRes 4444); `states`;
  the LaTeX lesson; multi-scene `:intro`; `check` with only my daemon;
  a real orphan on 7400: `check` lists it as `orphan … listening`
  and exits 1, `finish` closes 1 (582 MB) and preserves mine.
  The window: `live()` on Wayland (147 frames in 10 s) and X11
  (two consecutive sessions), warm preview through the daemon closed
  with Esc, another warm preview closed by Ctrl-C (SIGINT to the job's
  process group, as sent by the terminal: CLI exits 130, the window
  closes and the daemon keeps responding), and cold preview without
  a daemon (`-e "live(…)"`) closed with Esc. The TTY panel was not
  tested: its code did not change.
- **One observed issue unrelated to the port**, reproduced with
  `0c63cf3`: if a window is destroyed a few milliseconds after its
  first presented frame (`live(…; max_seconds = 3)` with cold Julia,
  where JIT consumes the 3 s), GLFW 3.4.0 on Wayland dispatches a
  queued `wp_fractional_scale_v1.preferred_scale` after
  `glfwDestroyWindow` and requests `wl_surface.set_opaque_region` on
  the destroyed surface: `wl_display error 0: invalid object`.
  From then on, `glfwPollEvents` (called by `close_context`) spins
  forever with the display in an error state (100% CPU, SIGINT does
  not stop it). A 10 s session or manual close avoids this. Janim.py
  shares GLFW 3.4.0 and the same shutdown sequence, but without JIT its
  first frame arrives much earlier, so it does not trigger it.
  `WAYLAND_DEBUG=1` trace in the session report; Alex's decision
  (a GLFW issue, not a porting issue).
- **§5 · Timings.** Below, alongside Windows.

### §5 · Timings at 1920×1080 and 60 fps, Linux alongside Windows

Linux: Fedora 44, Ryzen 7 9700X, Radeon RX 9070 XT (RADV, Mesa 26.2.5),
`main` at `a17ef2e`, one render at a time, wall-clock time for the whole
process with `render-demo.jl` below (Julia starts in ~4 s; 04, 10 and 12
without their `motion_blur`), on 2026-10-22. Windows: the table in §5.
Demo 12 renders here: Fredoka is installed.

| demo | frames | Julia Linux | Julia Windows | Python Linux | Python Windows |
|---|---:|---:|---:|---:|---:|
| 01_multicam | 840 | 8.0 s | 10 s | 5.5 s | 7 s |
| 02_pendulum_glow | 1356 | 15.1 s | 18 s | 9.5 s | 12 s |
| 03_portals | 840 | 10.9 s | 13 s | 6.9 s | 8 s |
| 04_lorenz_glow | 1080 | 14.5 s | 16 s | 25.2 s | 61 s |
| 05_rack_focus | 756 | 9.0 s | 11 s | 5.3 s | 6 s |
| 06_broadcast | 1188 | 10.7 s | 13 s | 8.1 s | 8 s |
| 07_text_mask | 846 | 9.8 s | 12 s | 44.0 s | 51 s |
| 08_light_vs_pigment | 708 | 8.5 s | 10 s | 5.0 s | 5 s |
| 09_reflection | 768 | 9.6 s | 11 s | 5.7 s | 6 s |
| 10_motion_blur | 540 | 7.4 s | 9 s | 3.9 s | 4 s |
| 11_chase_camera | 1320 | 12.3 s | 15 s | 9.8 s | 12 s |
| 12_motion_blur | 396 | 5.8 s | fails (font) | 3.0 s | fails (font) |

Frame counts match Windows. At this resolution, through x264, Julia and
Python mp4s decode to the same frames (`ffmpeg -f framemd5`) in the
seven demos matching at 640×360 (`01`, `03`, `04`, `07`, `10`, `11`,
`12`); the other five pairs differ, as below.

**Two harness traps, if repeating this:** a background job launched by
a noninteractive shell starts with SIGINT ignored (POSIX), so
`kill -INT` does not simulate Ctrl-C unless using `set -m` and signaling
the group (`kill -INT -$pid`); and on Wayland, GLFW windows have no
`app_id`, only a title. **The decision on paths with spaces (§4) still
belongs to Alex**: it was left unchanged.

## 0 · Working rules

- **The goal** is to confirm that nothing changed on Linux: neither
  executed code nor frames. This is not a port: if everything matches,
  the work is short.
- **Before** is commit `0c63cf3` (“WINDOWS.md: suggestions for porting
  Janim.jl to Windows 11”), the last `main` before the port; **after**
  is `main`. The 12 commits between them: `git log --oneline 0c63cf3..main`.
- **Windows and macOS must not change** from here: there is no machine
  to test them. Any Linux fix goes behind a Linux guard, or outside
  all guards only if identical on all three.
- **Commits only with Alex's permission, and never push.** One commit
  per fix, in Spanish, explaining why. No new dependency without asking.
  Only text and SVG in git.
- **There are no reference frames in the repo, but here there is a before:**
  the same Linux, the same GPU, commit `0c63cf3`. Compare byte for byte (§2),
  not by eye.
- **Suggested order:** install from scratch with the README (§1), compare
  frames before and after (§2), review the rest of the shared code (§3),
  the CLI with its daemon and window (§4), then record timings (§5).

## 1 · Install from scratch: the README's Linux commands have not been tested

The README (`### Linux`) provides juliaup via `curl`, `dnf` for Fedora
and `apt` for Debian/Ubuntu, written without a Linux machine available:
package names, especially TeX Live's (`texlive-standalone`,
`texlive-preview`, `texlive-dvisvgm`), may not exist under those names
on your distribution. Follow the README exactly in a clean clone,
correct failing commands (in both languages), and run “Check it” after
the platform instructions: `gpu_info()` must say `backend = "vulkan"`,
the first lesson must render, and the CLI with its daemon must work too.

`Pkg.instantiate()` precompiles Janim with the new `include_dependency`
(§3): if precompilation fails, inspect this first.

## 2 · Frames: before and after, byte for byte

The only shared change that can move a pixel is in
`src/backend/wgpu/shaders/effects.wgsl`, in `fs_crt`: `grille[col] = 1.0`
(a write through a dynamic index, rejected by the DX12 compiler) became
a `select` with the same value:

```wgsl
let grille = select(vec3<f32>(1.0 - mask_depth * intensity), vec3<f32>(1.0),
                    vec3<bool>(col == 0, col == 1, col == 2));
```

The other shared changes (§3) do not touch any frames. Still, compare
more than one demo: the harness is cheap.

Use `tapf.jl` from `MACOS.md`, §6 (SHA-256 hashes per frame, 640×360
at 10 fps, one render per process), saved outside the repo, with two
clones or `git worktree add ../janim_jl-before 0c63cf3` (each with its
own `Pkg.instantiate()`; precompilation caches are per path, so they
do not mix). For each demo, produce a list of hashes in each checkout
and compare them frame by frame:

- **`06_broadcast`**: the CRT demo, the only one with a reason to change.
  It must produce the same list. Otherwise, inspect the shader:
  `select` must give exactly `1.0` in stripe `col` and
  `1.0 - mask_depth * intensity` in the other two.
- **`01_multicam`, `03_portals`, `04_lorenz_glow`, `07_text_mask`,
  `11_chase_camera`**: the five that match between Julia and Python
  on Linux; they serve as controls (they do not touch CRT) and also
  confirm that both libraries still match after the port (on Windows
  with DX12, all five continued to match byte for byte).

A difference here is a porting bug, not a driver issue: same machine,
same driver, one process per render.

## 3 · The rest of the shared code, file by file

All of this is verified in the diff (`git diff 0c63cf3..main -- src bin`);
what remains on Linux is to run it.

| file | change | what to check on Linux |
|---|---|---|
| `src/backend/wgpu/shaders/effects.wgsl` | CRT's `select` | §2 |
| `src/backend/wgpu/pipelines.jl`, `_wgsl` | `include_dependency` for the file and each insert: the `*_WGSL` constants bake shaders into the precompilation cache; without this, an edited `.wgsl` stayed stale until a `.jl` changed | `Pkg.instantiate()` precompiles; adding a comment to `effects.wgsl` then running `using Janim` recompiles Janim (20–25 s on Windows); frames do not change (§2) |
| `src/interactive/daemon.jl`, `_serve` | after `split`, `Sys.iswindows() && (parts = [replace(p, '\|' => ' ') for p in parts])`: on Windows the client sends path spaces as `\|`; `Sys.iswindows()` is a compile-time constant, so this line does not exist on Linux | the daemon responds as before (§4) |
| `src/backend/wgpu/bindings.jl` | new `struct WGPUSurfaceSourceWindowsHWND` after `WGPUSurfaceSourceMetalLayer` | it loads |
| `src/backend/wgpu/window.jl` | `platform` supports `:win32`; `create_window` accepts it; `_create_surface` gains an `elseif plat === :win32` with two `ccall`s (`glfwGetWin32Window` in libglfw, `GetModuleHandleW` in `kernel32`) absent on Linux. Julia resolves a `ccall` symbol when that call first executes, not when compiling the function, so the branch should be inert while `gl_platform()` is `:wayland` or `:x11` | **the first possible Linux failure:** open the live window on Wayland and X11. If Julia complains about `glfwGetWin32Window` or `kernel32`, wrap that `elseif` in `@static if Sys.iswindows()` (the Cocoa branch is equally unguarded and never caused trouble on Linux, so I do not expect this) |
| `bin/janim` | `WIN` comes from `$OSTYPE` (`linux-gnu` → 0); `_send` (on Linux, `echo "$*" >&3`, as before), `_is_abs` (on Linux, only `/*`), `_reply_path` (field 2 of the first line, like the old `awk`); `check` and `finish` read a sixth field, empty on Linux; `janim_root`, `abs_path`, `_can_see_sockets` and `_classify_daemons` begin with `((WIN)) && …`, doing nothing on Linux; `open_output` gains a `MINGW*\|MSYS*\|CYGWIN*` case; Linux's `finish` (TERM, one second, KILL) is inside an `else` | all of §4 |
| `.gitattributes` | `bin/janim text eol=lf` | nothing |
| `README*.md`, `WINDOWS.md` | documentation; Linux commands (§1) | §1 |

Unchanged: `glfw.jl`, `context.jl`, `live.jl`, `scene.jl`, `video.jl`
and everything else.

## 4 · The CLI, daemon and window

The three `bin/janim` refactors (`_send`, `_is_abs`, `_reply_path`)
produce identical Linux output, but are the only changes in that file
executed on Linux, so test the whole flow with the daemon started by
`setsid` (the Linux branch; macOS and Windows use `nohup`):

```bash
bin/janim daemon start
bin/janim ping; bin/janim daemon status
bin/janim render examples/demo/03_portals.jl -ql -p                       # xdg-open when finished (_reply_path)
bin/janim render examples/demo/03_portals.jl -qs -o out.mp4 --out_dir /tmp/j   # relative -o: joined
bin/janim render examples/demo/03_portals.jl -qs -o /tmp/abs.mp4 --out_dir /tmp/j   # absolute: WARN and wins (_is_abs)
bin/janim frame  examples/demo/03_portals.jl 60 f.png -ql --out_dir /tmp/j
bin/janim render examples/demo/03_portals.jl -s --to 40 -ql --no-tui
bin/janim render examples/demo/03_portals.jl:construct -s --to 10 -qs --no-tui
bin/janim render examples/demo/03_portals.jl -qs -j 2 -o /tmp/farm.mp4
bin/janim render examples/demo/03_portals.jl -qs -t -o /tmp/alpha.mov
bin/janim states examples/demo/03_portals.jl
bin/janim examples/demo/03_portals.jl          # warm window: keys, Esc; again, then Ctrl-C
bin/janim render examples/demo/03_portals.jl   # panel: ENTER, then again with Ctrl+S (janim.cfg)
bin/janim check
bin/janim daemon stop
```

For `check` and `finish`, manually start an orphan on another port
(`nohup julia --project=. -e 'using Janim; Janim.daemon(port = 7400)' &`):
`check` must list it as `orphan … listening` and exit 1; `finish` must
close it while preserving yours, and “closed N orphan daemon(s)” must say 1.

Test the window on Wayland and X11 if the machine has both. Cold preview
without a daemon (`bin/janim preview x.jl` with the daemon stopped) still
passes the path inside `-e "live(\"…\")"`, unchanged.

**Alex's decision, not yours:** the daemon protocol splits lines on
whitespace, so paths with spaces fail on Linux as they did on Windows.
On Windows the client sends each space as `|` and `_serve` restores it,
both behind their guards. Removing those guards (one line in `_send`,
another in `_serve`) would fix Linux and macOS too, at the cost of
breaking paths containing `|` (legal on Unix, not Windows). If Alex
requests it, test with `mkdir "/tmp/with space"` and a scene inside.

## 5 · Timings, for comparison with Windows

On Windows (Ryzen 7 9700X, Radeon RX 9070 XT, DX12, driver 32.0.32015.7029),
one render at a time, wall-clock time for the whole process (Julia starts
in 4–5 s; Python, ~1 s), measured on 2026-10-21 with `main` at `2a4a530`,
through a launcher that `include`s the demo and calls
`Scene(construct; output, fps, resolution)` (so 04, 10 and 12 run without
their `motion_blur`, and 06 without `encoder_threads = 1`):

| demo | frames | 1080p60 Julia | 1080p60 Python | 720p60 Julia | 720p60 Python |
|---|---:|---:|---:|---:|---:|
| 01_multicam | 840 | 10 s | 7 s | 7 s | 4 s |
| 02_pendulum_glow | 1356 | 18 s | 12 s | 13 s | 9 s |
| 03_portals | 840 | 13 s | 8 s | 10 s | 7 s |
| 04_lorenz_glow | 1080 | 16 s | 61 s | 11 s | 57 s |
| 05_rack_focus | 756 | 11 s | 6 s | 7 s | 3 s |
| 06_broadcast | 1188 | 13 s | 8 s | 9 s | 5 s |
| 07_text_mask | 846 | 12 s | 51 s | 8 s | 54 s |
| 08_light_vs_pigment | 708 | 10 s | 5 s | 8 s | 4 s |
| 09_reflection | 768 | 11 s | 6 s | 9 s | 4 s |
| 10_motion_blur | 540 | 9 s | 4 s | 7 s | 2 s |
| 11_chase_camera | 1320 | 15 s | 12 s | 11 s | 8 s |
| 12_motion_blur | — | fails | fails | fails | fails |

Demo 12 needs “Fredoka Expanded”, which was not installed. To repeat here,
in the same order and never two at once, use this launcher:

```julia
# render-demo.jl — julia --project=<Janim.jl> render-demo.jl DEMO.jl OUT.mp4 W H FPS
using Janim
path, out, w, h, fps = ARGS[1], ARGS[2], parse(Int, ARGS[3]), parse(Int, ARGS[4]), parse(Int, ARGS[5])
include(abspath(path))
Scene(construct; output = out, fps = fps, resolution = (w, h))
```

```bash
time julia --project=. render-demo.jl examples/demo/01_multicam.jl /tmp/01.mp4 1920 1080 60
```

Record the GPU, Mesa driver and timings at the start of this file,
alongside the result of §2.

## 6 · What is not a Linux problem

- `12_motion_blur` fails because of “Fredoka Expanded”; Alex said to
  ignore it, as with motion blur (`04`, `10`, `12`).
- Everything behind `Sys.iswindows()` and `((WIN))` cannot be tested
  here and should not be touched.

## 7 · When finished

Add a “Results” section at the start of this file with the distribution,
GPU, driver, what matched and what did not (as in `MACOS.md` and
`WINDOWS.md`). If the README's Linux commands changed, say which ones.
If everything matches, the port is complete on all three platforms and
Alex decides whether to push.
