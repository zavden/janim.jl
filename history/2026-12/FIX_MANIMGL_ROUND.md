# Janim.jl follows Janim.py's fix-manimgl round (2026-12-05)

Written by the coordinator of the round, on the Linux machine (Ryzen 7 9700X, discrete AMD GPU, RADV, Mesa 26.2.8,
Julia 1.12.6). The owner asked for every decision to be written down with its reason.

## 1 · Where it comes from

Janim.py's branch `fix-manimgl` carried 49 commits written on another machine while some skills distilled from 3b1b's
video code were adapted to Janim, each one fixing a problem those skills had met. It was reviewed, corrected and merged
into Janim.py's `main`; the review, the verdicts and the reasons for each decision are in Janim.py's
`history/2026-12/FIX_MANIMGL_REVIEW.md`. The owner then asked for the same round here, so that the twins stay twins.
Three porters, one per area (the scene and composed animations; the renderer, compositor and effects; mobjects,
geometry, numbers and the docs), each checked first, with a probe, whether Janim.jl had the bug or lacked the feature,
then ported it with its tests; the coordinator integrated the three series and verified the whole.

## 2 · The decisions, the same as in Janim.py

- **A group is drawn member by member**: each member's fill, then its stroke. ManimCE and ManimGL's WebGPU renderer do
  it; ManimGL 1.7's order (a batch's fills, then its strokes) was a side effect of its batched canvas, and it darkened a
  grouped halo's text. `set_backstroke!` (`set_stroke!(m; behind = true)`) now exists and draws behind the fill.
- **`animate(number, (set_value!, n))` morphs the glyphs**, as ManimGL, ManimCE and Janim.jl always did, and now ends as
  the number n (value, string, glyph count). Counting is what the counters are for.
- **A group's timings are built once.** `play!` takes no `lag_ratio`, so the re-timing Janim.py reverted never existed
  here.
- **A Succession brings each animation's mobject at its turn**, and every turn begins and finishes, even one shorter than
  a frame.
- **A gradient with `direction` ramps linearly** (255·t), as ManimGL master's shader and ManimCE; without it the colours
  still mix by squares along the points, as ManimGL 1.7.

## 3 · What was ported

| Area | Commits | What now happens |
|---|---|---|
| Scene and composed animations | 6 | the Succession's turns; animating a part of something on stage leaves the stage as it is; matching transforms copy their parts in `begin!`; with a composition mounted, what an animation builds for itself (outlines, flashes, copies) is drawn in its target's layer; a skipped play interpolates to 1, ticks the updaters, then finishes; `render_frame_motion` takes its n exposures from one run |
| Renderer, compositor and effects | 11 | a dash's collapsed head keeps a finite normal; draw order member by member; `set_backstroke!`; a track matte is the next layer's whole picture; `direction` on the gradients; an image written in place is uploaded again (CRC-32C of the bytes); effects follow the scene's axes in every route; VHS's intensity scales its colour smear and its default `chroma_bleed` is 0.30; a Gaussian keeps its sigma in scene units past the 63-px kernel; an unknown blend mode fails when the Layer is built; dials at identity skip their pass |
| Mobjects, geometry, numbers and docs | 9 | `plot!` re-samples over the graph's own range; paths refuse an even point count and rows that are not (x, y, z); a NumberPlane answers as an Axes and fields take one; `add_coordinate_labels!`, and ComplexPlane as its subtype with its "i" where ManimGL draws it; a DotCloud is revealed, painted and matched like a shape; DecimalNumber takes the glyph keywords and `set_value!` rebuilds with them; the counters `ChangeDecimalToValue`, `CountInFrom`, `ChangingDecimal` (new here), linear unless given a `rate_func`; the docs: the updater rule as measured here, the traps that stay by design, `set_z_index!` against CE and GL 1.7 |
| Coordinator | 2 | a DotCloud's `set_stroke!` takes `behind`, so `set_stroke!(group; opacity = 0, behind = true)` reaches a group that holds a cloud (two porters' work met there: a `MethodError` found on the integrated branch); the trackers and the rate functions get their own reference page, because the round took `api_animation` to 198.4 KiB, 1.6 KiB under Documenter's hard limit |

## 4 · What did not apply, and why

- **Riemann rectangles standing on the axis**: Janim.jl has no Riemann rectangles.
- **A group's `time_span`**: Janim.jl's animations have no `time_span` at all (a `MethodError`); adding it is a feature
  of its own (TODO.md).
- **Reverting `play!`'s `lag_ratio`**: `play!` never took one.
- **`camera.background_color`**: assigning it is a `FieldError` here, not a silent no-op; the colour is
  `scene.camera.background`.
- **The `width =` warning**: Julia structs refuse the assignment.
- **`step` with a `dt` that does not move t**: Janim.jl calls SciML's `step!` directly; the `dt > 0` guard stays the advice.
- **Hull norms without BLAS**: Janim.jl already used `_hull_norm`.
- **The coordinate maps on arrays** already worked through broadcasting; methods were added only for the call a Manim
  user writes, `c2p(ax, xs, ys)`.

## 5 · Verification

- The whole suite (`test/runtests.jl`, on the GPU) is green, with three new files: `test_scene_round.jl`,
  `test_render_round.jl`, `test_mobject_round.jl`. Each new testset was seen red without its change.
- Frames (640×360 at 10 fps, 126 example scenes, against `main`): 26 differ, all predicted (AnimationGroupLesson and the
  25 of the renderer and effects), 100 identical, no error. The counts match Janim.py's scene by scene.
- Parity with Janim.py: of the 109 example files that hold one scene in both libraries, 85 gave byte-identical frames in
  both before the round and the same 85 after it; 14 of them are scenes the round changed, which both libraries moved to
  the same new pixels.
- The documentation builds (Documenter 1.20.0, `checkdocs = :exports`, `warnonly = false`): `api_animation` 140.3 KiB,
  `api_trackers` 66.6 KiB.

## 6 · Left open (TODO.md)

`get_graph_label` centres its label on the curve (ManimGL and ManimCE put it beside the point; Janim.py the same as
here); no `time_span`; two small differences between the twins (`plot!` on a path drawn by hand keeps its range here,
and `set_fill!` on a Group reaches its clouds here and not in Janim.py).
