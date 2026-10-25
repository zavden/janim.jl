# Janim.jl on Windows 11 · suggestions for the agent

Written on 2026-10-21 on the Mac M1 where the macOS port has just been
completed (`MACOS.md`), **without testing anything on Windows**. These
are suggestions, not fixed instructions: each point says what I expect,
where to look and how to confirm it. What I could check from here
(artifacts, headers, code) is marked “verified”. If anything proves
false, correct it here and say that it was false.

The sibling repo, Janim.py, has its own `WINDOWS.md`. Both libraries
share WGSL shaders and the major version of wgpu-native (v24), so
what you learn in one applies to the other. Also read this repo's
`MACOS.md`: the macOS port is the precedent, and the Windows live
window is implemented in the same place and shape as Cocoa's.

## Results · 2026-10-21, Windows 11 Home 25H2, Ryzen 7 9700X, Radeon RX 9070 XT, Julia 1.12.7 (juliaup)

**§2, §3, §4, §5 and §6 are complete.** File rendering, the twelve
demos at 720p60 and 1080p60, the CLI with its daemon under Git Bash,
the live window with keyboard and mouse, and Julia versus Python
were checked on this machine on 2026-10-21 and 22 (the window manually
by Alex). The Linux and macOS frame comparison required by §0 remains,
because a shared shader changed.

- **§1 · Prepare.** The winget ID was `Julialang.Juliaup`, not
  `Julia.Julialang` (corrected below). juliaup installs 1.13 by default;
  `juliaup add 1.12` and `juliaup default 1.12` select 1.12.7, used
  for everything here. Git 2.56 with `core.autocrlf=true` checked out
  `bin/janim` with CRLF, as expected; the new `.gitattributes` prevents
  this. DejaVu 2.37 and Liberation 2.1.5 installed for the user in
  `%LOCALAPPDATA%\Microsoft\Windows\Fonts`.
- **§2 · Install and render.** `Pkg.instantiate()` takes 1:37
  (203 packages precompiled; Janim, 25 s). **Unexpected:** the first
  `julia … 01_how_janim_works.jl` died with
  `could not load library "…\.julia\artifacts\330a41ac…\lib\wgpu_native.dll"`
  and “Access denied”. WGPUNative.jl 0.1.5's
  `WGPU.v24.0.0.1.x86_64-windows.tar.gz` tarball stores the DLL with
  mode `-rw-rw-rw-`, without an executable bit; Julia's `Tar` on
  Windows (`extract.jl:109-121`, `chmod` with 0o644) translates
  this into an explicit `(R,WA)` ACL without execution permission,
  and `LoadLibrary` fails with error 5. BinaryBuilder DLLs use
  0755 and get `(RX,WA)`: of the depot's 57 DLLs, this is the only
  real one without X. The README's documented fix is
  `icacls <dll> /grant "*S-1-1-0:(RX)"`, once per depot.
  Alternatives: repackage the Windows tarball with 0755 (another
  artifact in `Artifacts.toml`) or request it from WGPUNative.jl.
  With the permission, the mp4 renders in 7 s (854×480, 114 frames
  at 30 fps, h264) and looks good. The twelve demos at 1280×720
  and 60 fps render in 7–13 s each (12 requires “Fredoka Expanded”,
  not installed; 04, 10 and 12 without their `motion_blur`).
  - **§2.1, confirmed:** `JANIM_HEADLESS=1` works: WARP appears as
    “Microsoft Basic Render Driver”, `kind = :cpu`; the same mp4
    takes 6 s and produces different bytes from the GPU.
  - **§2.2:** no panics.
  - **§2.3:** the ABI matches: no callback garbage or absurd values.
  - **§2.4, false:** DX12 does not provide the vendor name.
    wgpu-native puts the driver version (“32.0.32015.7029”) in
    `vendor` and leaves `description` empty: the slug is
    `320320157029` (WARP: `100261009711`, the Windows build), and
    the version `unknown`, as in Janim.py. Nothing breaks, but
    it changes with each driver; if it matters, derive it from `vendor_id`.
  - **§2.5, confirmed:** BaseDirs 1.4 (`nt.jl:271`) includes the
    user directory, and “DejaVu Sans” is found without variables.
- **§3 · DX12.** One thing looked WRONG, by more than a pixel:
  FXC cannot compile `effects.wgsl`, which wrote `grille[col] = 1.0`
  (a dynamically indexed `vec3` component), and demo 06 died when
  CRT started with `X3500: array reference cannot be used as an l-value`.
  It is now a `select` with the same value in both libraries.
  **Beware:** `_wgsl` reads shaders at precompilation without
  `include_dependency`, so an edited `.wgsl` only takes effect when
  another `.jl` invalidates the cache; the first test of the fix
  still failed for that reason (fixed on the 22nd, below).
- **§4 · Daemon and CLI.** Done on 2026-10-22, entirely from
  Git Bash (Git 2.56, `uname -s` = `MINGW64_NT-10.0-26200`;
  beware, this bash reports `$OSTYPE` = `cygwin`, not `msys`:
  the `WIN` guard accepts both). Following the list below:
  1. **Paths**, as expected: `abs_path` uses `cygpath -ma`
     (mixed form, including nonexistent files; accepts `/c/x`,
     `C:\x` and `C:/x`); the address's `:scene` is separated
     first because cygpath eats the colon (`x.jl:intro` →
     `x.jlintro`). Bash accepts `C:/…` in `[[ -f ]]`,
     `mkdir -p` and redirections, so `janim.cfg`, `--out_dir`
     and `-o` need nothing else; `_is_abs` recognizes `C:\…`
     and `C:/…` as absolute (the `--out_dir` warning works).
  2. **`--project`**: MSYS does convert `--project=/c/…`
     (verified with `Base.active_project()`), but `janim_root`
     supplies mixed form anyway to avoid relying on it.
  3. **`/dev/tcp` works**: `_connect3` is unchanged.
  4. **`daemon start`** uses `nohup` and responds after 4.4 s.
     `$!` is bash's PID, not Windows' (913 versus WINPID 4440):
     `kill -0`, `wait` and timeout `kill` work on it, and that
     `kill` stops both launcher and real Julia (verified);
     the pidfile stores it as-is. **Unexpected:** `julia` on
     PATH is `julialauncher.exe` (winget installs the Store MSIX);
     the launcher carries `daemon(port = N)` in its command line
     and starts real Julia as a child with an empty command line
     (only the `.exe`).
  5. **`check` and `finish`**: a Windows branch with one PowerShell
     call (≈0.8 s: `Win32_Process` for `julia.exe` and
     `julialauncher.exe`, plus `Get-NetTCPConnection -State Listen`)
     reports the child (which listens and holds the memory) and
     saves the launcher as field six so `finish` closes it too,
     using `taskkill /F /T` (no TERM). The pidfile's PID is mapped
     to WINPID with `ps -p`. Tested with a manually started orphan
     on 7400: `check` sees it and exits 1; `finish` closes it
     while preserving yours.
  6. **`-p`**: `cmd.exe /c start "" "$(cygpath -w path)"`,
     prefixed with `MSYS2_ARG_CONV_EXCL='*'`, as with `finish`'s
     `taskkill /F /T`: MSYS converts a standalone `/c` to a path
     (`tasklist /FI` arrived as `C:/Program Files/Git/FI`),
     and the variable prevents that. `//c` would also prevent it,
     but Cygwin, which converts nothing, would pass it literally
     to cmd, which ignores it and opens an interactive cmd;
     taskkill rejects `//F` (verified by passing them literally
     from PowerShell). Since Cygwin ignores the variable, the
     same text works in Git Bash, MSYS2 and Cygwin; the latter
     two were not tested here (MSYS2 also does not inherit the
     user PATH with `MSYS2_PATH_TYPE=minimal`, so it cannot find
     `julia` without `inherit`). WSL is Linux, outside this port.
  7. **The panel**: untested here (batch jobs have no TTY);
     Alex should test it in Windows Terminal, alongside manually
     closing `preview` and using Ctrl-C.
  8. **The daemon**: unchanged except for one **unexpected, crucial
     issue: spaces.** The protocol splits lines on whitespace, and
     the user directory is `C:/Users/Alexander Vazquez`: no command
     arrived intact. `_send` (client, Windows only) sends each space
     in a field as `|`, illegal in Win32 filenames, and `_serve`
     (daemon, behind `Sys.iswindows()`) restores them; `-p`
     reads the response path up to the note's ` (`. Linux and
     macOS send and receive the original line, retaining their
     failure for paths with spaces: removing the guard is one
     line on each side, and Alex's decision.

  Everything tested through the daemon in `renders/cli dir/`
  (deliberately containing a space): `render -ql` (9 s including
  scene compilation, then under 1 s), `-o "03 with spaces.mp4"`,
  `frame … 60`, `-s --to 40`, `x.jl:construct -s --to 10`,
  `-j 2` (8 s, 140 frames: the farm starts its Julias with
  `Sys.BINDIR/julia` without `.exe`, and Windows finds it),
  `-t` (ProRes, 46 MB), `-o 'C:\…\abs win.mp4'` with
  `--out_dir` (warns, absolute wins), `states`, `status`,
  warm preview through the socket capped at 3 s, `-p` (opens the
  player), and `daemon stop` (removes the pidfile).
  `bin/janim` changes in `((WIN))` branches and three refactors
  with identical output (`_send`, `_is_abs`, `_reply_path`;
  `check`/`finish` read a sixth field, empty on Linux).
  **Tested by Alex on the 22nd:** the daemon survives closing
  the Git Bash window that started it and keeps responding from a new one.
- **§5 · The window.** Implemented as expected: `bindings.jl`
  gains `WGPUSurfaceSourceWindowsHWND`; `_create_surface` fills
  it with `glfwGetWin32Window` and `GetModuleHandleW`;
  `create_window` accepts `:win32`. The surface uses
  `BGRA8Unorm` with CopySrc, and `_framebuffer_size` is
  `(854, 480)` for an 854×480 window. The live loop with
  `03_portals` at 15 fps presented 188 frames in 20 s without
  reconfiguring (the first seconds are compilation).
  **Keyboard and mouse:** tested manually by Alex on 2026-10-22:
  they work. From the daemon, socket preview opens and closes
  correctly (3 s cap); daemon keyboard controls remain for Alex to test.
- **§6 · Julia versus Python.** Done with `MACOS.md`'s harnesses,
  at 640×360 and 10 fps, one process per render: the five demos give
  **byte-identical frames** on DX12 (140, 140, 180, 141 and 220).
- **Unchanged:** `glfw.jl`, `context.jl`, `live.jl`.
  **Shared changes:** CRT's `select` in `effects.wgsl` (§3)
  and `include_dependency` for `.wgsl` files in `_wgsl`
  (`pipelines.jl`), which touches no frames: editing
  `effects.wgsl` alone now recompiles Janim (20–25 s, verified).

## 0 · Working rules

- **The goal** is to make file rendering, the `bin/janim` CLI with
  its daemon, and the live window work on Windows 11 with the machine's GPU.
- **Linux and macOS must not change.** Everything specific to Windows
  goes inside `Sys.iswindows()`; code executed and frames produced
  on Linux and macOS must remain the same as today. Back on those
  machines, repeat the frame comparison against the previous version.
- **There are no reference frames in the repo.** On DX12, many edges
  will shift by one pixel compared with Linux and Metal, so a byte
  difference is not a bug. Look for things that look WRONG.
  Inspect scenes; exit 0 says nothing about what is on screen.
- **Commits only with Alex's permission, and never push.** One commit
  per fix, in Spanish, explaining why. No new dependency without asking.
  Only text and SVG in git.
- **Suggested order:**
  1. Install and render to a file from `julia` (§2): this should already work.
  2. Test formulas, layers and 3D.
  3. CLI and daemon under Git Bash (§4): the longest part.
  4. The live window (§5): all that remains to implement.
  5. Julia versus Python on the same machine (§6).

## 1 · Prepare Windows

- **Windows 11** (or Windows 10 with DX12). Any GPU with a WDDM
  driver and Direct3D 12; without a GPU, DX12 offers WARP,
  Microsoft's software rasterizer (§2.1).
- **Julia 1.12 through juliaup** (`winget install -e --id Julialang.Juliaup`,
  then `juliaup add 1.12` and `juliaup default 1.12`; this file
  previously said `Julia.Julialang`, which does not exist), x86-64.
  `Manifest.toml` was generated with 1.12.6.
- **Git for Windows**, for Git Bash: `bin/janim` is bash and has
  no PowerShell equivalent (§4). Watch `core.autocrlf`: if `true`
  (the installer's default), `bin/janim` gets CRLF and bash dies
  with `$'\r': command not found`. A `.gitattributes` containing
  `bin/janim text eol=lf` prevents it; ask permission, as this is
  a new file in git.
- **Fonts:** Windows does not include DejaVu. Download it from
  dejavu-fonts.github.io and install “for all users”
  (`C:\Windows\Fonts`) or just yourself
  (`%LOCALAPPDATA%\Microsoft\Windows\Fonts`).
  FreeTypeAbstraction searches both (§2.5). Some demos need other
  fonts, such as “Fredoka Expanded”; expect a named error if absent.
- **LaTeX, optional, only for `Tex(…; via = :latex)`:** MiKTeX
  (includes `dvisvgm`) or TeX Live, with `latex.exe` and
  `dvisvgm.exe` on the daemon's `PATH`, not just the terminal's.
  In MiKTeX, set missing-package installation to “always”, or the
  first `Tex` waits for a dialog nobody sees.
- **ffmpeg, Typst, FreeType, GLFW and wgpu-native** come as Julia
  artifacts. Verified on the Mac: `Artifacts.toml` includes
  wgpu-native v24.0.0.1 for `x86_64-windows`, and the depot's
  GLFW_jll, FFMPEG_jll and Typst_jll `Artifacts.toml` files have
  `os = "windows"` entries. None needs manual installation.
- **Windows Terminal**: the progress bar and CLI panel use ANSI
  sequences unsupported by old conhost.

## 2 · Install and render to a file (should already work)

```bat
julia --project=. -e "using Pkg; Pkg.instantiate()"
julia --project=. examples\tutorial\c1_01_basics\01_how_janim_works.jl
```

What the code already handles for Windows:

- **Backend.** `src/backend/wgpu/context.jl:242`,
  `_instance_backends()`, selects DX12 on Windows (verified).
  The shader compiler remains `WGPUDx12Compiler_Undefined`
  (`_create_instance`), which means FXC in wgpu
  (`d3dcompiler_47.dll`, included with Windows); DXC would need
  `dxcompiler.dll` and `dxil.dll`. Do not change it; if you do,
  change Janim.py too.
- **Native library.** `src/backend/wgpu/bindings.jl:16` opens
  `wgpu_native.dll` (verified) from the `x86_64-windows` artifact.
- **GLFW platform.** `src/backend/glfw.jl:186` only decides
  “no display” on Linux; `_wayland_env` is Linux-only, and
  `gl_platform()` already maps Win32 to `:win32` (line 249).
  GLFW.jl selects `ANY_PLATFORM` outside Linux and respects
  `JULIA_GLFW_PLATFORM=win32`.
- **Paths.** `abspath`, `mtime`, `homedir()`, `mktempdir` and
  the LaTeX cache (`src/text/text.jl:142`, `~/.cache/janim/tex` →
  `C:\Users\<you>\.cache\janim\tex`) work on Windows.
  `_scene_address` splits `C:\x.jl:name` at the LAST `:` whose
  left side ends in `.jl`, so the drive letter survives; check this.

Expected failures, in order of likelihood:

1. **`JANIM_HEADLESS=1` may WORK here**, unlike macOS:
   DX12 enumerates WARP (“Microsoft Basic Render Driver”), and
   wgpu reports it as a `:cpu` adapter, which `_choose_adapter`
   seeks. If it works, the slug comes from `vendor`
   (“Microsoft” → `microsoft`), and READMEs can no longer call
   headless mode Linux-only.
2. **A wgpu-native panic ABORTS the Julia process** without a stacktrace.
   If Julia dies abruptly, repeat with `JANIM_WGPU_LOG=info`
   (or `debug`) and inspect the last call.
3. **The bindings' ABI.** `bindings.jl` was generated by measuring
   the C ABI on Linux x86_64 (LP64). Windows x64 is LLP64:
   `long` is 32 bits. WebGPU headers use fixed-width types
   (`uint32_t`, `uint64_t`, `size_t`), so structs should match;
   the code's only `Culong` is X11's `xid`, never executed on
   Windows. Calling conventions differ (on Win64 a 16-byte struct
   such as `WGPUStringView` travels by hidden reference, not in
   two registers), but `ccall` and `@cfunction` apply the platform
   ABI: if a callback reads garbage, suspect this and compile
   minimal C with the artifact's `wgpu.h`
   (`~/.julia/artifacts/<hash>/include`), printing `sizeof`/`offsetof`.
4. **Driver identity** (`driver_slug_wgpu`, `context.jl` around
   line 572): DX12 provides vendor names (“NVIDIA”, “Advanced
   Micro Devices, Inc.”, “Intel”), so the slug will be `nvidia`,
   `advancedmicrodevicesinc` or `intel`. Make sure new names
   break nothing in the `# driver:` header.
5. **Fonts.** FreeTypeAbstraction uses `BaseDirs.fonts()`, which on
   Windows (verified in `nt.jl`) is the system `Fonts` directory
   followed by `%LOCALAPPDATA%\Microsoft\Windows\Fonts`, without
   subdirectories (recursion is only for
   `Sys.isunix() && !Sys.isapple()`). Nothing to implement; check
   “DejaVu Sans” resolves to `DejaVuSans.ttf`, not a bitmap `.fon`
   in `C:\Windows\Fonts` with a similar family name.

Once the first mp4 looks right, test in this order:

- **Formulas:** `examples/tutorial/c1_03_groups_and_text/06_tex_transformations.jl`,
  and with LaTeX, `…/04_latex.jl`.
- **Layers and effects:** `examples/gallery/06_effects.jl` and
  `examples/demo/03_portals.jl`.
- **3D:** `examples/tutorial/c2_03_camera/03_camera_3d.jl` and
  `examples/demo/07_text_mask.jl`.
- **Particles and Bloom:** `examples/demo/04_lorenz_glow.jl`.

Inspect each Transform's midpoint, the first frame and the last:

```bash
ffmpeg -i x.mp4 -vf "select='eq(n,K)'" -vframes 1 fK.png
```

## 3 · What may look WRONG on DX12 (not just different)

This is the list from `MACOS.md` §3, with DX12 specifics:

- **Fills with holes or disappearing fills.** Filling uses
  stencil-then-cover (`shaders/stencil.wgsl` and `cover.wgsl`),
  with `sample_mask` under MSAA ×4 and a depth bias
  (`depthBiasSlopeScale = 1`) whose semantics differ between APIs.
- **Notched straight edges or stray triangles.** The thin-triangle
  threshold (`shaders/inserts/thin_triangle.wgsl`, τ = 2⁻⁹)
  was measured on RADV and lavapipe; it caused no problems on Metal.
- **Precision:** naga translates WGSL to HLSL, which FXC compiles.
  FXC contracts `mul`+`add` into `fma` unless HLSL says
  `precise`, and its `pow`, `exp` and `sin` may differ in bits
  from Vulkan or Metal. It is reproducible within a route;
  what matters is matching Janim.py (§6).
- **Washed-out layer colors:** the compositor works in linear light
  on `rgba16float` with conversions from `shaders/inserts/srgb.wgsl`.
- **What should not change:** geometry is computed on the CPU with
  Julia arithmetic, without system libm. FMA is not guaranteed on
  x86-64, unlike the M1: if CPU results differ from Linux by one bit,
  suspect a `muladd` fused differently by LLVM on different CPUs.

## 4 · The daemon and CLI under Git Bash

`bin/janim` is “pure bash + /dev/tcp”, designed for Linux and macOS.
Under Git Bash (MSYS2), almost everything exists, but not everything
behaves the same. Test it like this:

```bash
bin/janim daemon start
bin/janim render examples/demo/03_portals.jl -ql -p
bin/janim frame examples/demo/03_portals.jl 60 f.png -ql
bin/janim ping
bin/janim check
bin/janim daemon stop
```

Expectations, in order of failure likelihood:

1. **Paths crossing the socket.** `abs_path` (line 276) builds
   `$PWD/x.jl`; in Git Bash, `$PWD` is `/c/Users/…`:
   the daemon, a Windows Julia, computes `abspath("/c/Users/…")`
   → `C:\c\Users\…` and cannot find the file. Convert with
   `cygpath -m` (mixed form, `C:/Users/…`, accepted by Julia
   with no backslashes to escape) when `uname -s` begins with
   `MINGW` or `MSYS`. Do the same for `-o`, `--out_dir` and
   the `janim.cfg` path.
2. **`--project="$root"`.** `janim_root` uses `readlink -f`
   (available in Git Bash) and returns `/c/Users/…`.
   MSYS automatically converts `--option=/path` arguments when
   launching a native executable such as `julia.exe`; check with
   `julia --project=/c/… -e 'println(Base.active_project())'`.
   It does NOT convert text inside `-e "live(\"${scene}\")"`
   (line 1019, preview without a daemon): that path must already
   be in mixed form.
3. **`/dev/tcp`.** MSYS2 bash is built with network redirections,
   so `exec 3<>/dev/tcp/127.0.0.1/7318` should work. Check this
   first with a live daemon; otherwise the entire CLI needs another
   transport (PowerShell or a minimal Julia client), a discussion
   with Alex rather than a fix.
4. **`daemon start`.** No `setsid`; it falls back to `nohup`,
   available in Git Bash (as on macOS). `kill -0 $pid` works on
   an MSYS child. The log goes to `~/.cache/janim/daemon.log`,
   which in Git Bash is `C:\Users\<you>\.cache\janim\daemon.log`.
5. **`check` and `finish`.** They use `ps -eo pid=,rss=,args=`
   (line 442) and `ss` or `lsof` (line 410). MSYS `ps` does
   not support `-o`, and neither `ss` nor `lsof` exists, so
   `_can_see_sockets` will be false and `check` will report
   that it cannot distinguish a live daemon from a dead one.
   A Windows branch could use `netstat -ano` (PIDs with
   `LISTENING`) and PowerShell
   (`Get-CimInstance Win32_Process -Filter "Name='julia.exe'"`
   gives the command line, containing `daemon(port = N)`, and
   `WorkingSetSize`). `wmic` would also work, but Windows 11
   is retiring it.
6. **`-p`.** `open_output` (line 301) checks `uname -s`:
   Git Bash reports `MINGW64_NT-…`, falls through to the general
   case, finds neither `xdg-open` nor `open` and warns.
   Add a `MINGW*|MSYS*)` case with
   `cmd.exe /c start "" "$(cygpath -w "$path")"` (or `explorer.exe`).
7. **The CLI panel** (`read -rsn2 -t 0.02`, line 880) works in
   mintty and Windows Terminal with Git Bash; in a pipe it does
   not appear, as usual. `--only-cli` skips it.
8. **The daemon itself** (`src/interactive/daemon.jl:492`,
   `listen(IPv4(127, 0, 0, 1), port)`) uses nothing Unix-specific;
   Revise works on Windows. The firewall does not prompt for loopback.

A medium-term alternative is `bin/janim.ps1` speaking the same
one-line socket protocol; before implementing it, make Git Bash
work: it needs less code and serves as a reference.

## 5 · The live window: what remains to implement

Currently `src/backend/wgpu/window.jl` creates surfaces for Wayland,
X11 and Cocoa. On Windows, `create_window` will report
“the preview surface on the win32 platform is not supported”.
Steps, following the `:cocoa` branch:

1. **The C struct.** `bindings.jl` has
   `WGPUSType_SurfaceSourceWindowsHWND` (line 368, verified)
   but not the struct. Add it beside `WGPUSurfaceSourceMetalLayer`:
   `struct WGPUSurfaceSourceWindowsHWND; chain::WGPUChainedStruct; hinstance::Ptr{Cvoid}; hwnd::Ptr{Cvoid}; end`
   (`hinstance`, `hwnd` is the order in `webgpu.h`).
2. **Handles.** `hwnd = ccall((:glfwGetWin32Window, GLFW_jll.libglfw),
   Ptr{Cvoid}, (Ptr{Cvoid},), handle)` and
   `hinstance = ccall((:GetModuleHandleW, "kernel32"), Ptr{Cvoid}, (Ptr{Cvoid},), C_NULL)`
   (no separate `stdcall` on x64). Add a `plat === :win32`
   branch in `_create_surface` and accept `:win32` in `create_window`.
3. **No Retina step.** GLFW declares the process per-monitor
   DPI-aware; with `GLFW_SCALE_TO_MONITOR` off, the window is
   created at the requested pixel size: `_framebuffer_size` is
   `(1280, 720)` and presentation is 1:1. On a 4K screen the
   window looks small; this is not a bug. `_cocoa_sync_scale!`
   is not called outside `:cocoa`.
4. **Format and mode.** `_configure!` reads capabilities:
   DX12 prefers `BGRA8Unorm` (or its sRGB variant;
   `_plain_format` handles both), Fifo exists, and CopySrc
   is usually offered.
5. **Threading.** Win32 delivers a window's messages to its
   creating thread. The playhead uses `@async` on thread 1,
   as does the window; encoder `Threads.@spawn` calls do not
   touch GLFW. Check this first if the window freezes on opening.
6. **Modal loops.** Dragging the title bar puts Windows in a modal
   loop blocking `glfwPollEvents` until release: preview freezes
   during the drag and resumes afterward. This is normal.
7. **The Wayland patch** (`_drain_focus!`, `glfw.jl:100`)
   hides the window and pumps events before destroying it;
   it did not interfere on Cocoa. If it causes flicker or delays
   on Windows, restrict it to Linux.
8. **Preview from the daemon.** The daemon starts with `nohup`
   from Git Bash and opens the window from its process.
   If `bin/janim preview x.jl` fails but
   `julia --project=. -e 'using Janim; live("x.jl")'` works,
   the cause is in §4 (paths) or the background process.

Test with `bin/janim examples/demo/03_portals.jl`: keys (space,
`,`/`.`, ←/→, `[`/`]`, Esc), mouse, and opening and closing two
consecutive previews in the same daemon. When the scene finishes,
the window holds the last frame until Esc: it is not hung.

## 6 · A tool without Linux: Julia versus Python on the same Windows machine

This is `MACOS.md` §6, using the same two harnesses
(`tapf.jl` and `tapf.py`, included there). On Linux (RADV) and
macOS (Metal), the five demos `01_multicam`, `03_portals`,
`04_lorenz_glow`, `07_text_mask` and `11_chase_camera` produce
byte-identical frames in Janim.jl and Janim.py; on Windows,
with both using DX12, they should still match.

**What we learned on macOS.** Demo 11 differed in all 220 frames
because Python merges consecutive meshes into one `draw_indexed`,
and Metal interpolates lit color differently depending on the call
containing the triangle; Julia issues one call per mesh and was
unchanged. The fix was on Python's side (`_MERGE_MESH_DRAWS`),
and if DX12 does the same, the fix again belongs there: described
in Janim.py's `WINDOWS.md`, §8. If more demos differ, suspect
fonts first (§2.5), then the shader compiler (§2).

**Determinism:** the same scene in two processes on the same machine
must produce the same frames. Check a couple of scenes, and WARP
if §2.1 works.

## 7 · What is not a Windows problem

- **Video motion blur does not exist** on any platform:
  `Scene` rejects `motion_blur > 1` and the CLI rejects
  `--motion-blur`. Demos 10 and 12 and the `c3_05_motion_blur`
  lessons explain this and fail the same way on Linux and macOS.
- **The manual says “one scene per file”**, but `file.jl:name` works.
- **A `gaussian-kernel-radius-limit` warning** in scenes with
  large Bloom is informational, not an error.

## 8 · WSL2 is a shortcut, not the port

The Linux version runs unchanged in WSL2 (Ubuntu) with lavapipe
(`JANIM_HEADLESS=1`); with WSLg it opens a Wayland window.
`bin/janim` and the daemon work there unchanged. GPU access
through Vulkan inside WSL2 depends on Mesa's experimental `dzn`
driver (Vulkan over D3D12). It helps with comparisons and getting
unstuck, but is not this file's goal: the goal is native Windows
with DX12.

## 9 · When finished

Record here what you confirmed and what proved false (as in
`MACOS.md`, with a results section at the start), and in both
READMEs' “Known limitations” sections replace “Linux and macOS”
with what actually works, including the Windows version and GPU tested.
