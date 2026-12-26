# Open items

What is known to be unresolved at version 1.0.0 (2026-10-22). Each entry says
what is wrong, where it lives and what settling it would take. Most of them
were found while porting to macOS and Windows and re-checking Linux; the
guides that record those sessions are in [`history/2026-10/`](history/2026-10/).
An item leaves this file when it is settled.

## Documentation and examples

- **Motion blur in video is described but does not exist.** `Scene` refuses
  `motion_blur > 1` and the CLI rejects `--motion-blur`; what exists is
  `render_frame_motion`, which averages several exposures into one still. The
  lessons in `examples/tutorial/c3_05_motion_blur/` and the demos
  `examples/demo/04_lorenz_glow.jl`, `10_motion_blur.jl` and
  `12_motion_blur.jl` still narrate the in-video version, and the CLI's TTY
  panel still shows `MOTION BLUR` and `SHUTTER` fields (the panel labels in
  `bin/janim`). Either bring the feature back or rewrite the lessons and the
  demos and drop the two fields.
- **Fonts the README does not install.** `c1_03_groups_and_text/03_text.jl`,
  `c3_05_motion_blur/05_physics_warning.jl` and `06_cli_and_farm.jl` ask for
  Liberation Serif and Liberation Mono; the README's requirements and its
  `dnf`/`apt`/`brew` lines only name DejaVu Sans. `examples/demo/12_motion_blur.jl`
  asks for «Fredoka Expanded», which no platform ships by default, so that
  demo fails on Windows and macOS (and on any Linux without the font).
  Options: add the fonts to the install lines (`liberation-fonts`,
  `fonts-liberation`, `font-liberation`), substitute DejaVu in the lessons,
  or ship them (both families are published under the SIL Open Font License).
- **The clone line still says `<user>`.** Both READMEs clone
  `https://github.com/<user>/Janim.jl.git` and then `cd Janim.jl`; the
  repository is `zavden/janim.jl`, so the directory a clone creates is
  `janim.jl`.
- **«One scene per file» is no longer the whole truth.**
  `docs/src/getting_started.md` and `docs/src/from_manim.md` say so, while
  the CLI addresses several `construct` functions in one file as
  `file.jl:name` (`examples/scenes/08_tux_wild.jl` has `construct_a`,
  `construct_b` and `construct_c`). Reword the two passages.
- **`SHA = "0.7.0"` in `[compat]`.** SHA is a standard library; developing
  the package into `docs/` makes Pkg print «Ignoring incompatible compat
  entry». Drop the entry or make it match the stdlib's version.

## Behaviour

- **`ShowCreationThenDestruction` stays on the stage, collapsed.** It is a
  `ShowCreation` with `there_and_back`, not a remover, so after it the
  mobject is still in the scene with every point on its start: invisible,
  and a later `add` shows nothing. In ManimGL it is a `ShowPassingFlash`
  (`indication.py:284`), a remover whose `finish` puts the path back whole as it
  leaves. `ShowCreationThenDestructionAround` already leaves (2026-11-22);
  making the plain one GL's changes an existing name, so it waits for a
  decision. Janim.py has the same item.
- **A scene path with spaces fails on Linux and macOS.** The daemon splits
  the request line on blanks. The Windows client encodes each space as `|`
  and `_serve` decodes it, both behind a platform gate (`_send` in
  `bin/janim`; `_serve` in `src/interactive/daemon.jl`). Removing the two
  gates fixes the other platforms at the cost of a `|` in a path, which Unix
  allows. Decide, then test with `mkdir "/tmp/with space"` and a scene
  inside.
- **GLFW 3.4.0 on Wayland can spin at 100 % CPU when a window closes fast.**
  Destroying the live window within milliseconds of its first presented frame
  can dispatch a queued `wp_fractional_scale_v1.preferred_scale` after
  `wl_surface.destroy`; the compositor answers `wl_display error: invalid
  object` and `glfwPollEvents` in `close_context`
  (`src/backend/glfw.jl`) never returns; SIGINT does not stop it. It
  reproduces on the code before the Windows port, not with sessions of 10 s
  or more, not on X11 and not in Janim.py (no JIT delay). Left as is for
  now; the Wayland trace is described in `history/2026-10/LINUX.md`.
- **No CPU route on macOS.** `JANIM_HEADLESS=1` fails with the adapter list
  on Metal, because there is no lavapipe or WARP equivalent there. By design,
  but the error could say so.
- **Windows needs Git Bash.** `bin/janim` is bash and has no PowerShell or
  `cmd` equivalent (Janim.py ships `bin/janim.cmd`).
- **Routes differ by a pixel at some edges.** Frames are reproducible within
  a route (RADV, lavapipe, Metal, DX12, WARP), not across them. Reference
  hashes, when they exist, have to be per route.
- **The typing cursor follows each glyph's height.** `TypeWithCursor` and
  `UntypeWithCursor` place the cursor with `next_to!(cursor, glyph, RIGHT)`,
  so it rises and drops with the glyphs (a «g» pulls it down). CE keeps the
  cursor's own height (`keep_cursor_y=True`) and hides it until the first
  glyph. Only `c4_02_animation_zoo/01_composed_animations.jl` uses them, so
  changing it now moves the frames of that lesson alone. Janim.py has the
  same item.

## Janim.jl against Janim.py

- **`Tex` glyph spacing.** Janim.jl's default route (MathTeXEngine) spreads
  the glyphs; Janim.py composes them with LaTeX's kerning. That alone makes
  demos `02`, `05` and `06` differ between the two libraries, while `01`,
  `03`, `04`, `07`, `10` and `11` are frame-identical on Linux and macOS
  (`08` and `09` differ only because their on-screen text names the
  language). Decide whether the spacing is intended.
- **Comparing mp4s across the libraries measures the encoder.** Janim.jl
  writes through FFMPEG_jll's ffmpeg (x264 core 164); Janim.py through the
  `PATH`'s (core 165 on Fedora and Homebrew). `11_chase_camera` differs in 28
  frames at 54–58 dB with identical raw frames. Compare raw frames (the
  `_FRAME_TAP` harness), or pin the encoder on both sides.
- **`get_graph_label` centres its label on the curve.** `get_graph_label`
  moves the label's centre to the curve point plus `buff`·`direction`
  (`src/core/axes.jl`), so a wide label sits on the curve. ManimGL 1.7 puts it
  beside the point, along the curve's upward normal (`next_to`, then
  `shift_onto_screen`), and ManimCE beside it in the given direction. Janim.py
  does the same as here and lists it as a trap by design; following GL moves
  every existing label, so it waits for a decision in both libraries.
- **No `time_span` on animations.** Janim.py's animations take
  `time_span=(start, end)`, and since 2026-12-05 its `AnimationGroup`,
  `Succession` and `LaggedStartMap` honour it as ManimGL master does
  (`b44ba3d4`); Janim.jl has no such keyword (a `MethodError`). Adding it is a
  feature of its own, with the group's clock mapped through the span.
- **Two small differences the 2026-12 round left between the twins.**
  `plot!(ax, graph, f)` without an `x_range` re-samples over the graph's own
  first and last x, read from its points, so a path drawn by hand keeps its
  range; Janim.py's `update_graph` reads the domain `plot` recorded and lays a
  hand-made path over the whole axis. And `set_fill!` on a `Group` reaches its
  `DotCloud`s here, while Janim.py's reaches only the vector members (its
  `llms.txt` says so). Either library can follow the other.
- **`Code` follows the Pygments that is installed.** Janim.py pins
  pygments 2.21.0; Janim.jl runs whatever `pygmentize` the `PATH` has. Under
  the same version the two build the same listing: the same points and the
  same colours, measured over 19 listings and 12 snippets in every style.
  Pygments 2.20 colours monokai's `Name.Builtin` differently and lacks the
  `night-owl` style. A `code_file` with no `language` goes through
  pygmentize's file-name lookup, which can pick another lexer than Janim.py's
  `guess_lexer_for_filename` for 5 of Pygments' 761 extensions (`.asm`, `.h`,
  `.hh`, `.i`, `.m`, depending on the content). Decide whether to ask for a
  minimum version.

## Testing and release

- **No reference hashes ship with the repository.** `test/runtests.jl` is the
  suite, and `test/frame_hashes.jl` takes the SHA-256 of every frame of the
  126 example scenes (640×360 at 10 fps) and compares two seals of one route,
  before and after a change, as the release was verified
  (`history/2026-10/LINUX.md`, §6). What is missing is a set of reference
  hashes per route to compare a clean checkout with, and a run on the three
  platforms.
- **Not in the General registry.** Installation is a clone plus
  `Pkg.instantiate()`; using Janim from another environment needs `] dev`.
  Registering needs the `[compat]` review above and a decision on the
  wgpu-native artifact (`Artifacts.toml` points at a GitHub release).
- **`examples/assets/linux.svg` has mixed line endings** (90 CRLF lines out
  of 91). Harmless; normalize it or declare it in `.gitattributes`.
