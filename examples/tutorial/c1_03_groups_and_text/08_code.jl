# Course 1 · 3.8 — Code
#
#     Code(; code_file = nothing, code_string = nothing, language = nothing,
#          formatter_style = "vim", tab_width = 4, add_line_numbers = true,
#          line_numbers_from = 1, background = "rectangle",
#          background_config = nothing, paragraph_config = nothing)
#
# ManimCE's `Code`, with CE's names. Pygments colours the listing token by
# token, through the program `pygmentize`, which Janim calls only when a
# `Code` is built (as `via = :latex` calls latex) — so it is optional:
# `pipx install pygments`, or your distribution's package. `language` is
# guessed from the file name or the code when you leave it out, and guessing
# is flaky: name it.
#
# The result is a parent with three parts, CE's attributes as getters (CE's
# `code.code_lines` is `get_code_lines(code)` here):
#
#     get_background(code)     a rounded rectangle; "window" adds three
#                              buttons
#     get_line_numbers(code)   one group per line, right-aligned (an error
#                              without add_line_numbers)
#     get_code_lines(code)     one group per line, one child per glyph;
#                              spaces make no glyph, so
#                              get_code_lines(code)[i][j] is the j-th VISIBLE
#                              character of line i
#
# Every colour comes from the Pygments style: the code, the line numbers and
# the background (unless `background_config` sets `fill_color`). A `color` in
# `paragraph_config` is ignored, as in CE. `get_styles_list(Code)` names the
# styles; `get_pygments_style(Code, name)` returns one, and `merge` changes its
# background or its line-number colour.
#
# Two things differ from CE on purpose. The font: Janim resolves real
# families, not fontconfig's "Monospace", so the default is the first of
# DejaVu Sans Mono, Menlo, Consolas, Liberation Mono, Noto Sans Mono and
# Courier New that your system has (`paragraph_config = (font = …,)` picks
# one). The layout: every line sits on its own baseline at CE's pitch, and the
# block's height is taken from the font's "A" and "p", so two listings of the
# same number of lines have the same height whatever they contain.
# `font_size` follows CE's scale — 24, the default, is CE's size.
#
#   julia --project=. examples/tutorial/c1_03_groups_and_text/08_code.jl

using Janim

const PREVIEW_T = 3.2

const SNIPPET = """
using Janim

function construct(scene)
    sun = Dot(; fill_color = YELLOW)
    planet = shift!(Dot(), 2 * RIGHT)
    add!(scene, sun, planet)
    play!(scene, Rotate(planet, TAU; about_point = ORIGIN))
end"""

function construct(scene)
    title = TextMobject("a listing is a parent of glyphs"; size = 0.42, color = GREY_A)
    to_edge!(title, UP; buff = 0.3)

    listing = Code(
        code_string = SNIPPET,
        language = "julia",
        background = "window",
    )
    next_to!(listing, title, DOWN; buff = 0.35)

    # Any language Pygments knows, any of its styles; the tab expands to
    # `tab_width` columns before the code is coloured.
    light = Code(
        code_string = "for k in range(3):\n\tprint(k ** 2)",
        language = "python",
        formatter_style = "xcode",
        line_numbers_from = 41,
    )
    bare = Code(
        code_string = "orbit = Rotate(planet, TAU)",
        language = "julia",
        formatter_style = "monokai",
        add_line_numbers = false,
    )
    others = VGroup(light, bare)
    arrange!(others, RIGHT; buff = 0.6)
    to_edge!(others, DOWN; buff = 0.35)

    println(length(get_styles_list(Code)), " pygments styles available")

    add!(scene, title)
    play!(scene, FadeIn(listing; shift = 0.3 * DOWN); run_time = 1.0)

    # The line with «TAU», and the glyphs of «TAU» inside it, are ordinary
    # children: frame them, recolour them. Spaces make no glyph, so the index
    # of a character counts the VISIBLE characters only.
    rows = split(SNIPPET, '\n')
    row = findfirst(r -> occursin("TAU", r), rows)
    line = get_code_lines(listing)[row]
    frame = SurroundingRectangle(line; buff = 0.08, color = YELLOW)
    play!(scene, ShowCreation(frame); run_time = 0.8)
    visible = filter(!isspace, rows[row])
    tau = line[findfirst("TAU", visible)]
    play!(scene, FadeToColor(tau, RED); run_time = 0.6)

    play!(
        scene,
        LaggedStart(
            FadeIn(light; shift = 0.3 * UP),
            FadeIn(bare; shift = 0.3 * UP);
            lag_ratio = 0.3,
        );
        run_time = 1.2,
    )
    wait!(scene, 0.6)
end

if abspath(PROGRAM_FILE) == @__FILE__
    out = joinpath(@__DIR__, "..", "output", basename(@__DIR__), "08_code.mp4")
    mkpath(dirname(out))
    Scene(construct; output = out, fps = 30, resolution = (854, 480))
    println("→ ", out)
end
