# improvements-2026-12: what the branch holds, for whoever reviews and merges it

Written on 2026-12-26 on the machine where it was made (Ryzen 5 5600G, integrated Radeon, RADV, Mesa 26.2.8, Julia
1.12.6). The branch starts at `main` 6824860. **Nobody has merged anything into `main`: that is the reader's job.**
The commits carry the reasons in more detail.

**The rule all of it follows: without asking for anything, every frame is the one `main` draws, to the bit.**

| Branch | What | |
|---|---|---|
| `j0-frame-hashes` | `test/frame_hashes.jl`, the twin of Janim.py's harness: the SHA-256 of every frame of `examples/`; and tests that were missing | first of all, so that the rest can be measured |
| `j1-time-span` | `time_span = (start, stop)` on every animation and group (ManimGL's name) | `AnimBase` has a tenth field |
| `j2-unboxed-variables` | Variables that a closure boxed: stream lines 85 → 0.6 ms | same bits |
| `j3-faster-drawing` | What changes in a frame goes up to the card together: 1 000 live squares 29 → 7 ms, 1 000 letters 51 → 7 | same pixels |
| `j3b-first-frame` | The first frame of a new process: 10.7 → 1.8 s through the card (a workload in the precompilation, and signatures that do not specialise) | animating costs 0.1 → 0.3 µs a shape and frame |
| `j4-grow-arrow-along` | `GrowArrow(a; along = true)`, and `GrowArrow(DoubleArrow(…))` | as in Janim.py; the owner has confirmed that the changes to arrows go in |
| `j5-r3-short-fixes` | `DashedVMobject(m; by_length = true)`; **a line bent the other way loses the same buff; a curve whose handle sits on its end anchor draws its last stretch** | the two in bold change such lines and curves; no example has one |
| `j6-span` | `span(m, "piece")`: the glyphs of a piece of a text, as drawn | |
| `j7-missing-names` | Names that a scene written for Manim or Janim.py asks for | `flatten` or `interp` clash if the scene loads another package that exports them |
| `j8-ordered-sums` | Long sums added in one order on every processor | moves no example |
| `m8-tracks` | `Track`: one motion through all its keys | same numbers as Janim.py |
| `j10-video-colour` | `JANIM_VIDEO_COLOR=bt709`: the mp4 says which colours it has, and has them | off by default; travels with the request to the daemon |

The two series touched the same places of `expanded.jl`, `fields.jl` and `runtests.jl`; `98a7208` resolves them.

**Kept apart, in `j9-own-ode`, not in this branch:** a Tsit5 of Janim's own, for scenes that do not want SciML. The
owner has not decided whether he wants it.

## Three demos

`examples/demo/13` to `15`, each with its Spanish twin and its row in both READMEs: four mirror balls traced in a layer
effect; a million copies of three bodies, counted as light; and a double pendulum in every pixel (921 600), with the
inequality that bounds the calm island. The simulation runs inside the scene. Janim.py has two more, for the clip
plane and for effects that read a table.

## What was checked on the branch itself

- All 27 test files pass, through the card and through lavapipe, with one thread.
- With nothing switched on, through the card: 125 example scenes, 8 281 frames, all the same as `main`'s. (Three
  earlier states of the union were sealed through lavapipe too, with one thread and with four: also the same.)
- The three new demos seal without an error, and a single frame is the frame of the video, to the byte.

Before the union, each topic had new tests that fail without the change and pass with it, and errors put in on
purpose: 49 of 49 caught in one series, 89 of 91 in the other (the two left change nothing that can be seen).

**Not checked:** other cards and systems, another version of Julia, building the documentation (Documenter is not
installed here), and a machine without DejaVu Sans, where the precompilation falls back to a square.

## What Janim.py has and this does not

The eleven engine errors fixed in Janim.py's branch of the same name are here too, except the paused render: nine of
them can take the same change, and the shaders are the same files (`quad.wgsl`, `image.wgsl`). The motion trail, the
clip plane, the averaged pictures, the tone curve with its three blends, and the effect that reads a table are not
ported either.

## What the owner has not decided

1. Whether `JANIM_VIDEO_COLOR` is on by default; if it is, in both engines at once.
2. Whether `get_fill_color` and `get_stroke_color` answer a `Vec4f`, as `get_color` does here, or a hexadecimal, as in
   Manim and Janim.py. They answer a `Vec4f`.
3. Whether `j9-own-ode` goes in.

## Review list

Files are under `src/`; tests, under `test/`. Tick a line when its diff has been read, its test runs, and it is agreed
that it belongs in `main`.

**Before anything**
- [ ] The branch starts at the `main` of this repository (`git merge-base main improvements-2026-12` is 6824860). If
      `main` has moved, merge it into the branch first and run everything again.
- [ ] `julia --project=. test/runtests.jl` passes, through the card and with `JANIM_HEADLESS=1`, with one thread and
      with four.
- [ ] Without asking for anything nothing moves: `julia --project=. test/frame_hashes.jl seal DIR` on `main` (the
      harness comes in this branch: copy the file) and on the branch, on the same route, and `compare`.

**Topic by topic**
- [ ] `j0`: `test/frame_hashes.jl`, `segment_scenes.jl` · `test_frame_hashes`, `test_draw_cache`, `test_segments`
- [ ] `j1` `time_span`: `animation/{animations,animate,composed,creation,emphasis,homotopy,passing,sugar}.jl` ·
      `test_time_span`. Whoever calls `AnimBase` by position now passes ten arguments
- [ ] `j2` unboxed variables: `compositor.jl`, `records.jl`, `pipelines.jl`, `core/{coordinates,dots,fields}.jl`,
      `text/text.jl` · `test_unboxed`
- [ ] `j3` drawing: `backend/expanded.jl`, `records.jl`, `render.jl`, `core/paths.jl` · `test_expansion`. It keeps up to
      some 5 MB of vertices waiting; `_concat_expanded` and `_upload_member!`, internal, are gone
- [ ] `j3b` the first frame: `Janim.jl`, `animation/`, `core/`, `scene/scene.jl` · `test_first_frame`. If the cache of
      fonts is not emptied after the workload, the next process dies: the test holds that
- [ ] `j4` arrows: `animation/creation.jl` · `test_grow_arrow`
- [ ] `j5`: `core/annotations.jl`, `core/coordinates.jl`, `backend/expanded.jl` · `test_dashed_by_length`,
      `test_line_negative_arc_buff`, `test_stroke_end_handle`. **The last two change the default**
- [ ] `j6` `span`: `text/text.jl`, `core/{mobject,alignment,trackers}.jl` · `test_text_span`
- [ ] `j7` names: `core/`, `scene/scene.jl` · `test_scene_names`. Read what is exported: every name is a possible clash
- [ ] `j8` sums: `core/reductions.jl`, `core/alignment.jl`, `animation/matching.jl` · `test_reductions`
- [ ] `m8` `Track`: `core/tracks.jl` · `test_tracks`
- [ ] `j10` colours: `backend/video_impl.jl`, `pipeline.jl`, `interactive/daemon.jl`, `bin/janim` · `test_video_colour`

**Together**
- [ ] The merge of the two series in `expanded.jl`, `fields.jl` and `runtests.jl` (`98a7208`) keeps both sides
- [ ] `docs/`, `llms.txt`, `TODO.md` and the Spanish twins say what the code does
- [ ] The new demos render, and read like the others
- [ ] `Circle(; color = BLUE)` draws a red circle, on `main` too, while `Square` obeys `color`: decide whether it is meant
- [ ] What is missing against Janim.py (above) is agreed on: port it first, or merge this and port it after
- [ ] The questions above are put to the owner before merging
