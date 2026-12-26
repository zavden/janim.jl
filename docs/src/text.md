# Text and formulas

`Tex` does NOT run LaTeX. It runs MathTeXEngine, in 0.2–0.4 ms per formula, so
there is no subprocess, no temporary directory and no LaTeX installation to
find.

```julia
f = Tex(raw"x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}"; size = 1.2, color = WHITE)
```

Always `raw"…"`, or Julia eats the backslashes.

## Three routes

| `via =` | engine | cost | for |
|---|---|---|---|
| `:math` (default) | MathTeXEngine | 0.2–0.4 ms | everything, unless it refuses |
| `:latex` | system LaTeX + dvisvgm | ~1 s | environments, `\newcommand` |
| `:typst` | `Typst_jll`, vendored | fast | Typst syntax, not LaTeX |
| `:auto` | `:math`, then falls back | — | warns once per session, on purpose |

When `:math` rejects a formula the error already names the route to fall to.
The three share x-height and baseline — the other two are calibrated against
`:math` — so a formula does not jump when you switch. `center = false` leaves
the baseline at y = 0 instead of centring.

[`config_tex!`](@ref) sets the default for a session. It is a module `Ref`, not
a config file: explicit, visible, and gone when the session ends.

## Real LaTeX, with your own packages

[`LTex`](@ref) and [`LMathTex`](@ref) are Manim CE's `Tex` and `MathTex`: text
mode and math mode, both through the system's LaTeX, both taking a
[`TexTemplate`](@ref) whose preamble you grow.

```julia
tpl = TexTemplate()
add_to_preamble!(tpl, raw"\usepackage{physics}")
LMathTex(raw"\dv{f}{x}"; template = tpl)

LTex(raw"let $z_3 = i \cdot z_1$, with \textbf{negative} real part")
```

There are two because each does what the other cannot, exactly as in Manim:
`x^2` bare is math and fails in `LTex`; a bare `$` inside `LMathTex` closes the
math the body already sits in. `via = :latex` was only ever the second half —
`LMathTex(f)` with the default template compiles the very same document, to
1e-9.

**The base is a constant, not a field.** `\documentclass[preview]{standalone}`
and [`TEX_BASE_PREAMBLE`](@ref) (`amsmath`, `amssymb`) are what every template
inherits, and a `TexTemplate` stores only your additions — so there is nothing
to edit, and no `12pt` to reach. Size lives on this side, as `size =` and
`scale!`. A template is for PACKAGES, which is what unlocks glyphs.

`print(tpl)` shows the document it will compile, frozen part marked;
[`tex_source`](@ref) returns it as a String. Read one from a file with
`TexTemplate(read("mine.tex", String))` — still a value you pass, not a setting
that applies behind your back.

Two measured consequences worth knowing. The x-height calibration is per
template AND per mode: a glyph package (`physics`, `siunitx`) moves it 0.00 %,
but a FONT package moves it (`mathpazo` 8.27 %) and text mode sits 5.20 % under
math, so one shared number would silently mis-size two cases out of three. And
the cost is one compile per distinct document — 0.226 s, then 0.02 ms from the
disk cache.

## A Tex is a parent with one child per glyph

This is load-bearing, not an implementation detail. With every glyph in a
single VMobject, the intermediate blob of a morph flies over its neighbours and
CANCELS their winding — visible as flicker, and the reason the structure is
what it is.

What you get from it:

```julia
tex["x"]                  # a memoised VGroup of every x — tex["x"] === tex["x"]
tex[3]                    # by index
tex[2:4]                  # a range
find_by_key(tex, "e")
Tex(raw"x^2 + y^2"; isolate = ["x^2"])     # label a whole sub-expression
```

`isolate` is a `:math` feature: the other two routes only know font ids.
[`set_key!`](@ref) labels your own mobjects the same way.

## Morphing a formula

```julia
f1 = Tex(raw"a^2 + b^2 = c^2"; size = 1.4)
play!(scene, FadeIn(f1; shift = 0.3 * UP); run_time = 0.8)

f2 = Tex(raw"c = \sqrt{a^2 + b^2}"; size = 1.4)
play!(scene, Transform(f1, f2); run_time = 1.4)
```

[`Transform`](@ref) between two `Tex` pairs glyph with glyph in reading order
and cleans up collapsed subpaths. [`TransformMatchingTex`](@ref) pairs by KEY
instead, which is what you want when the terms move:

```julia
play!(scene, TransformMatchingTex(f1, f2; key_map = Dict("a" => "α")))
```

**When `TransformMatchingTex` ends the scene holds the TARGET.** Carry on with
`f2`.

Which glyph goes where is decided when the animation is BUILT, and the glyphs
are copied when it BEGINS, as ManimGL's `TransformMatchingParts` does: one
built a line before the formula moved, or waiting in a later turn of a
[`Succession`](@ref), morphs the glyphs from where they are when it starts.

For a long derivation, morph ONE `Tex` through the steps rather than building a
new mobject per line.

[`Write`](@ref) and [`Unwrite`](@ref) draw and undraw text and formulas glyph
by glyph.

## Plain text

```julia
TextMobject("stable orbit"; font = "DejaVu Sans", size = 0.6,
            t2c = Dict("orbit" => YELLOW, 1:6 => BLUE),
            t2w = Dict("stable" => :bold))
```

FreeType straight through: outlines, advances and kerning become quadratic
Béziers. No LaTeX, no SVG round trip.

`t2c` and `t2w` are applied INSIDE the constructor because that is the only
place that knows which glyph came from which character — **a space produces no
child**, so glyph number ≠ character number, and colouring by index afterwards
is a bug waiting to happen.

[`span`](@ref) is the way to take a piece afterwards, by its text and not by
counting: see below.

**A missing weight is an ERROR, not a silent fallback.** Font lookup is fuzzy
and always answers with something, so an absent `:bold` would quietly hand you
the regular face; Janim checks and complains instead.

**Complex shaping is out, on purpose.** There is no HarfBuzz here: Latin, Greek
and Cyrillic are the honest frontier. Arabic and ligature-heavy scripts are a
project of their own, declared as a concession rather than left as a bug.

The names are `TextMobject` and `MatrixMobject` because `Text` and `Matrix` are
taken in Julia, and exporting ours would force every user to qualify theirs.

## A piece of a text, as drawn

```julia
line = LTex(raw"\textit{necessary} and \textit{sufficient}")
set_color!(span(line, "sufficient"); color = YELLOW)
span(line, "s", 2)                    # the second «s» alone
```

[`span`](@ref)`(m, text)` is a group of the glyphs drawn for a piece of the
string, for a [`Tex`](@ref), an [`LTex`](@ref), an [`LMathTex`](@ref) or a
[`TextMobject`](@ref). They are `m`'s own children and nothing is typeset
again, so the spacing, the kerning and the ligatures stay; `isolate` and `t2c`
mark the piece before the compile and can change them. The piece is matched as
it is written in the source, commands and `$` included.

A glyph is not a character: spaces draw nothing, and LaTeX sets ff, fi, fl,
ffi, ffl, -- and --- as one glyph each. So `line[14:24]` counted in characters
paints the neighbours, and a piece that cuts a ligature («suf» of
«sufficient») is an error that says so. Through LaTeX the first call compiles a
twin of the source with the piece marked in colour, cached as any formula is.
Through `:math` the piece is found by its own run of glyphs, and where that
cannot tell two of them apart the error says to use `via = :latex`.

## Source code

```julia
listing = Code(
    code_string = "for k in 1:3\n    println(k)\nend",
    language = "julia",
    formatter_style = "monokai",
    background = "window",
)
play!(scene, Indicate(get_code_lines(listing)[2]))
```

ManimCE's `Code`, with CE's names (`code_file`, `code_string`, `language`,
`formatter_style`, `tab_width`, `add_line_numbers`, `line_numbers_from`,
`background`, `background_config`, `paragraph_config`). CE's three attributes
are getters here: CE's `code.code_lines` is [`get_code_lines`](@ref)`(code)`
(one group per line, one child per visible glyph — spaces make none, as in
`TextMobject`), `code.line_numbers` is [`get_line_numbers`](@ref)`(code)` and
`code.background` is [`get_background`](@ref)`(code)`.

**Pygments colours it, as a program.** Janim takes no Julia package for it:
`Code` runs `pygmentize` when, and only when, a listing is built — the same
arrangement as `via = :latex` and the system's `latex`. A scene without a
`Code` never looks for it, and a missing one is an error that says how to
install it (`pipx install pygments`, or the distribution's `python3-pygments`).
Each colour is the style's colour of the token's own type, exactly what
Janim.py reads from `style_for_token`, so the two Janims colour a listing alike
under the same Pygments version. [`get_styles_list`](@ref)`(Code)` names the
styles and [`get_pygments_style`](@ref)`(Code, name)` returns one as a
`NamedTuple`; `merge` it to change the background or the line-number colour.

The layout is CE's measured, not CE's patched: every line sits on its own
baseline at CE's pitch, `(1 + line_spacing) · 0.75` em with an em of
`font_size / 72`, so a listing's height depends on its line count and never on
its glyphs, and the line numbers share the code's baselines. The font must be
a real family; the default is the first installed of DejaVu Sans Mono, Menlo,
Consolas, Liberation Mono, Noto Sans Mono and Courier New.

## Grids

```julia
MatrixMobject([1 2; 3 4])                 # native stretchable brackets
MatrixMobject(entries; cell = Tex)
Table(entries; row_labels, col_labels, include_outer_lines = true)
```

Read them with [`get_entries`](@ref), [`get_rows`](@ref),
[`get_columns`](@ref), [`get_cell`](@ref), [`get_brackets`](@ref) and
[`get_lines`](@ref), or by the key `"(i,j)"`:

```julia
play!(scene, Indicate(m["(2,1)"]))
```

## Composition that works on a blackboard

- Title: `TextMobject(…; size = 0.6)` and `to_edge!(t, UP; buff = 0.5)`.
- Emphasis: [`SurroundingRectangle`](@ref) with `buff = 0.1` plus
  `ShowCreation`.
- Footnote: a small `TextMobject`, `next_to!(n, formula, DOWN; buff = 0.6)`,
  one `FadeIn`/`FadeOut` per step.
- Too wide: `get_width(f) > FRAME_WIDTH - 1 && set_width!(f, FRAME_WIDTH - 1)`.

## Verify the MIDDLE of a morph

Bad morphs — exploding glyphs, blobs, cancelled winding — are invisible at both
ends and obvious halfway. Render `t` in the middle of every `Transform` and
look at the png.

## Reference

[`Tex`](@ref) · [`TextMobject`](@ref) · [`config_tex!`](@ref) ·
[`TransformMatchingTex`](@ref) · [`Code`](@ref) · [`MatrixMobject`](@ref) ·
[`Table`](@ref) —
in [the text reference](api_text.md) and
[the mobject reference](api_mobjects.md).
