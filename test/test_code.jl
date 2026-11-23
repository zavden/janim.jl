# Code: ManimCE 0.22's tests for its Code, ported, plus Janim's own.
#
# The first block mirrors `tests/module/mobject/text/test_code_mobject.py` of
# CE 0.22 test by test, through Janim.py's port of them
# (its tests/test_code.py), keeping their pinned numbers: the
# parametrisations become loops, CE's attributes become the getters
# `get_code_lines`/`get_line_numbers`/`get_background`, and a custom
# pygments style class becomes a `merge` of `get_pygments_style`. The second
# block pins what Janim does on its own — CE's geometry measured on CE, the
# pitch, the tight box, the structure, the configuration errors — and the
# pygmentize route: entities, tabs, the colour of a type with no style of its
# own, and the error when the program is missing.
#
# `pygmentize` is optional for Janim, so without it everything that builds a
# Code is skipped and only the missing-program error is checked.
#
# Builds mobjects only: no GPU.

using Janim
using Test

const _CODE_REPO = dirname(@__DIR__)
const _HAVE_PYGMENTIZE = Sys.which("pygmentize") !== nothing

_hex(m) = color_to_hex(get_color(m))
_glyphs(line) = line.submobjects
_have_font(family) = (f = Janim._findfont(family);
                      f !== nothing && lowercase(f.family_name) == lowercase(family))

@testset "Code" begin
if !_HAVE_PYGMENTIZE
    @info "pygmentize is not on the PATH: the Code tests that build a listing are skipped"
    @test_skip "Code needs pygmentize"
else

# ── CE's tests ──────────────────────────────────────────────────────────────

@testset "initialization from a string" begin
    code_string = """from manim import Scene, Square

class FadeInSquare(Scene):
    def construct(self):
        s = Square()
        self.play(FadeIn(s))
        self.play(s.animate.scale(2))
        self.wait()"""
    rendered = Code(code_string = code_string, language = "python")
    num_lines = length(split(code_string, '\n'))
    @test length(get_code_lines(rendered)) == num_lines
    @test length(get_line_numbers(rendered)) == num_lines
end

@testset "initialization without line numbers" begin
    for (code_string, num_lines) in (("pass", 1), ("   ", 1), (" \n ", 2))
        rendered = Code(code_string = code_string, language = "python",
                        add_line_numbers = false)
        @test length(get_code_lines(rendered)) == num_lines
        @test_throws ArgumentError get_line_numbers(rendered)
    end
end

@testset "initialization from a file" begin
    rendered = Code(
        code_file = joinpath(_CODE_REPO, "examples", "gallery", "01_square_to_circle.jl"),
        language = "julia",
        background = "window",
        background_config = (fill_color = "#101010",),
        paragraph_config = (font_size = 14,),
    )
    @test length(get_code_lines(rendered)) == length(get_line_numbers(rendered))
    @test _hex(get_background(rendered)) == "#101010"
end

@testset "the formatter style's colours" begin
    for (style, background_color, text_color) in (("xcode", "#FFFFFF", "#000000"),
                                                  ("vim", "#000000", "#CCCCCC"))
        rendered = Code(code_string = "plain text", language = "text",
                        formatter_style = style, add_line_numbers = false)
        @test _hex(get_background(rendered)) == background_color
        @test _hex(get_code_lines(rendered)[1][1]) == text_color
    end
end

@testset "a paragraph colour is ignored" begin
    rendered = Code(code_string = "plain text", language = "text", formatter_style = "vim",
                    paragraph_config = (color = "#ff0000",))
    @test _hex(get_code_lines(rendered)[1][1]) == "#CCCCCC"
    @test _hex(get_line_numbers(rendered)[1][1]) == "#CCCCCC"
end

@testset "a default paragraph colour is ignored" begin
    Janim.CODE_PARAGRAPH_DEFAULTS[:color] = "#ff0000"
    rendered = try
        Code(code_string = "plain text", language = "text", formatter_style = "vim")
    finally
        delete!(Janim.CODE_PARAGRAPH_DEFAULTS, :color)
    end
    @test _hex(get_code_lines(rendered)[1][1]) == "#CCCCCC"
    @test _hex(get_line_numbers(rendered)[1][1]) == "#CCCCCC"
end

@testset "a custom pygments style" begin
    # CE subclasses a pygments style; here the style is a NamedTuple to merge
    custom = merge(
        get_pygments_style(Code, "xcode"),
        (background_color = "#123456", line_number_color = "#abcdef"),
    )
    rendered = Code(code_string = "plain text", language = "text", formatter_style = custom)
    @test _hex(get_background(rendered)) == "#123456"
    @test _hex(get_code_lines(rendered)[1][1]) == "#000000"
    @test _hex(get_line_numbers(rendered)[1][1]) == "#ABCDEF"
end

@testset "line numbers take the style's colour" begin
    for (style, line_number_color) in (("solarized-light", "#93A1A1"),
                                       ("vim", "#CCCCCC"),
                                       ("xcode", "#000000"))
        rendered = Code(code_string = "plain text", language = "text",
                        formatter_style = style)
        @test _hex(get_line_numbers(rendered)[1][1]) == line_number_color
    end
end

@testset "line heights with initial whitespace" begin
    rendered = Code(
        code_string = """print('Hello, World!')
for _ in range(42):
    print('Hello, World!')
""",
        language = "python",
    )
    lines = get_code_lines(rendered)
    @test get_height(lines[1]) ≈ get_height(lines[3]) atol = 1e-7
end

@testset "baseline alignment of the line numbers" begin
    for line_numbers_from in (1, 10, -2)
        offsets = Float64[]
        for code_string in ("pass", "pass b")
            rendered = Code(; code_string, language = "python", line_numbers_from)
            push!(offsets, get_bottom(get_code_lines(rendered)[1])[2] -
                           get_bottom(get_line_numbers(rendered)[1])[2])
        end
        @test offsets[1] ≈ offsets[2] atol = 1e-6
    end
end

@testset "the height does not depend on the boundary glyphs" begin
    code_strings = ("AAA\nppp", "ppp\nAAA", "AAA\nAAA", "ppp\nppp", "---\n---")
    for kind in ("rectangle", "window"), add_line_numbers in (true, false)
        heights = [
            get_height(get_background(Code(; code_string, language = "python",
                                         background = kind, add_line_numbers)))
            for code_string in code_strings
        ]
        @test all(h -> isapprox(h, heights[1]; atol = 1e-6), heights)
    end
end

@testset "a line does not depend on its ordinality" begin
    for disable_ligatures in (true, false), add_line_numbers in (true, false)
        listing = Code(
            code_string = join(fill("Hello World!", 5), "\n"),
            add_line_numbers = add_line_numbers,
            paragraph_config = (; disable_ligatures),
        )
        lines = get_code_lines(listing).submobjects
        reference = lines[length(lines) ÷ 2 + 1]
        for boundary in (lines[1], lines[end])
            @test length(boundary.submobjects) == length(reference.submobjects)
            @test get_width(boundary) ≈ get_width(reference) atol = 1e-6
        end
    end
end

@testset "syntax highlighting colours" begin
    code_string = "pass\n# comment"
    rendered = Code(code_string = code_string, language = "python", formatter_style = "vim")
    @test Set(_hex.(_glyphs(get_code_lines(rendered)[1]))) == Set(["#CDCD00"])
    @test Set(_hex.(_glyphs(get_code_lines(rendered)[2]))) == Set(["#000080"])
    @test [length(l.submobjects) for l in get_code_lines(rendered).submobjects] ==
          [count(!isspace, line) for line in split(code_string, '\n')]
end

@testset "every style builds" begin
    styles = get_styles_list(Code)
    @test length(styles) >= 40 && "vim" in styles && "xcode" in styles
    for style in styles
        @test Code(code_string = "# This is a comment.\nvar = 3\nprint(var)\n",
                   formatter_style = style) isa Code
    end
end

# ── Janim's own ─────────────────────────────────────────────────────────────

@testset "geometry measured on CE (Liberation Mono)" begin
    # CE 0.22 measured on itself with Liberation Mono (2026-10-26, Janim.py's
    # test): the Bézier boxes agree to 2e-3
    if !_have_font("Liberation Mono")
        @test_skip "Liberation Mono is not installed"
    else
        code = "def f(x):\n    return x + 1\n\nprint(f(2))"
        rectangle = Code(code_string = code, language = "python",
                         paragraph_config = (font = "Liberation Mono",))
        window = Code(code_string = code, language = "python", background = "window",
                      paragraph_config = (font = "Liberation Mono",))
        @test get_width(rectangle) ≈ 4.179638650000001 atol = 2e-3
        @test get_height(rectangle) ≈ 2.0359375 atol = 2e-3
        @test get_width(window) ≈ 4.279638650000001 atol = 2e-3
        @test get_height(window) ≈ 2.3359375 atol = 2e-3
        @test all(abs.(get_center(get_code_lines(rectangle))) .< 2e-3)
        bottoms = [get_bottom(n)[2] for n in get_line_numbers(rectangle).submobjects][1:3]
        @test all(abs.(bottoms .- (0.4765625, 0.1015625, -0.2765625)) .< 2e-3)
        @test get_right(get_line_numbers(rectangle))[1] ≈ -1.831225575 atol = 2e-3
    end
end

@testset "the pitch follows CE's scale" begin
    # CE's Paragraph pitch is (1 + line_spacing) · 0.75 em, and its em is font_size / 72
    for (font_size, line_spacing, pitch) in ((24, 0.5, 0.375), (24, 1.0, 0.5),
                                             (24, 0.0, 0.25), (14, 0.5, 0.21875))
        listing = Code(code_string = "H\nH\nH", language = "text",
                       paragraph_config = (; font_size, line_spacing))
        lines = get_code_lines(listing)
        @test get_bottom(lines[1])[2] - get_bottom(lines[2])[2] ≈ pitch atol = 1e-6
        @test get_bottom(lines[2])[2] - get_bottom(lines[3])[2] ≈ pitch atol = 1e-6
    end
    explicit = Code(code_string = "H\nH", language = "text",
                    paragraph_config = (size = 0.5,))
    lines = get_code_lines(explicit)
    @test get_bottom(lines[1])[2] - get_bottom(lines[2])[2] ≈ 1.5 * 0.75 * 0.5 atol = 1e-6
    minus_one = Code(code_string = "H\nH", language = "text",
                     paragraph_config = (line_spacing = -1,))
    lines = get_code_lines(minus_one)
    @test get_bottom(lines[1])[2] - get_bottom(lines[2])[2] ≈ 1.3 * 0.75 / 3 atol = 1e-6
end

@testset "the box is tight on the visible code" begin
    # CE glues " pA1" to the line and centres with it; Janim centres the code that is drawn
    listing = Code(code_string = "pass", language = "python", add_line_numbers = false)
    buff = Janim.CODE_BACKGROUND_DEFAULTS[:buff]
    @test get_width(get_background(listing)) ≈
          get_width(get_code_lines(listing)) + 2 * buff atol = 1e-5
    @test abs(get_center(get_code_lines(listing))[1]) < 1e-6
end

@testset "structure and order" begin
    listing = Code(code_string = "a = 1\n\nb = 2", language = "python")
    @test listing.submobjects ==
          [get_background(listing), get_line_numbers(listing), get_code_lines(listing)]
    blank = get_code_lines(listing)[2]
    @test blank isa VGroup && isempty(blank.submobjects)
    @test isempty(get_background(listing).submobjects)
    @test get_background(listing) isa RoundedRectangle
    window = Code(code_string = "a = 1", language = "python", background = "window",
                  add_line_numbers = false)
    @test window.submobjects == [get_background(window), get_code_lines(window)]
    buttons = get_background(window).submobjects[1]
    @test [_hex(b) for b in buttons.submobjects] == ["#FF5F56", "#FFBD2E", "#27C93F"]
    @test get_top(buttons)[2] < get_top(get_background(window))[2]
    # the parts are found by name, so a child added later does not move them
    add!(window, Circle())
    @test get_code_lines(window) === window.submobjects[2]
    # a Symbol names the background as well as a String
    symbol = Code(code_string = "x", language = "text", background = :window)
    @test length(get_background(symbol).submobjects[1]) == 3
end

@testset "all-whitespace code" begin
    listing = Code(code_string = "  \n\t\n", language = "python")
    @test length(get_code_lines(listing).submobjects) == 2
    @test all(l -> isempty(l.submobjects), get_code_lines(listing).submobjects)
    @test get_height(get_background(listing)) > 0 && get_width(get_background(listing)) > 0
end

@testset "the language is guessed" begin
    # Janim.py reads the lexer's name back; here the guess shows in the colours:
    # a guessed listing is coloured exactly like the same listing named
    colours(c) = [_hex(g) for l in get_code_lines(c).submobjects for g in l.submobjects]
    file = joinpath(_CODE_REPO, "examples", "gallery", "01_square_to_circle.jl")
    @test colours(Code(code_file = file)) ==
          colours(Code(code_file = file, language = "julia"))
    mktempdir() do dir
        path = joinpath(dir, "orbit.py")
        write(path, "def f(x):\n    return x  # done\n")
        @test colours(Code(code_file = path)) ==
              colours(Code(code_file = path, language = "python"))
        # no lexer claims the file name: an error, as Janim.py's ClassNotFound
        unknown = joinpath(dir, "notes.nosuchext")
        write(unknown, "x")
        @test_throws ArgumentError Code(code_file = unknown)
    end
    c_code = "#include <stdio.h>\nint main(void) { return 0; }"
    @test colours(Code(code_string = c_code, language = "c")) ==
          colours(Code(code_string = c_code, language = "C"))
end

@testset "configuration errors" begin
    @test_throws ArgumentError Code()
    @test_throws ArgumentError Code(code_string = "x", background = "frame")
    @test_throws ArgumentError Code(code_string = "x", paragraph_config = (fonts = "X",))
    @test_throws ArgumentError Code(code_string = "x", background_config = (radius = 1,))
    @test_throws ArgumentError Code(code_string = "x", formatter_style = 42)
    @test_throws ArgumentError Code(code_string = "x",
                                    paragraph_config = (font = "No Such Mono Font",))
    @test_throws ArgumentError Code(code_string = "x", language = "no-such-language")
    @test_throws ArgumentError Code(code_string = "x", formatter_style = "no-such-style")
    @test_throws ArgumentError Code(code_string = "x", paragraph_config = (size = 0,))
end

# ── the pygmentize route ────────────────────────────────────────────────────

@testset "entities and the text come back exactly" begin
    source = "if a < b && c > d:\n    s = \"<&'\\\">\"  # &amp; &lt;\n"
    lines, colors = Janim._highlight(source, source, "python", nothing, "vim")
    @test [first(l) for l in lines] == split(chomp(source), '\n')
    @test all(length(first(l)) == length(last(l)) for l in lines)
    listing = Code(code_string = source, language = "python")
    @test [length(l.submobjects) for l in get_code_lines(listing).submobjects] ==
          [count(!isspace, line) for line in split(chomp(source), '\n')]
    # «"<&'\">"» inside the string is red (vim's string colour), every glyph of it
    string_glyphs = get_code_lines(listing)[2].submobjects[3:10]
    @test Set(_hex.(string_glyphs)) == Set(["#CD0000"])
end

@testset "tabs expand as Python's str.expandtabs" begin
    @test Janim._expandtabs("a\tb", 4) == "a   b"
    @test Janim._expandtabs("\t\tx\n\ty", 2) == "    x\n  y"
    @test Janim._expandtabs("ab\tc", 0) == "abc"
    @test Janim._expandtabs("x\r\ty", 4) == "x\r    y"
    narrow = Code(code_string = "\tx", language = "python", tab_width = 2,
                  add_line_numbers = false)
    wide = Code(code_string = "\tx", language = "python", tab_width = 8,
                add_line_numbers = false)
    @test get_width(narrow) ≈ get_width(wide) atol = 1e-6   # the box is tight on the ink
end

@testset "a token type with no style of its own is the foreground" begin
    # lilypond's String.Symbol is "noinherit": pygments' style_for_token (and
    # Janim.py) give it no colour, where the HTML's inline style would borrow
    # its parent's #AB0909
    listing = Code(code_string = "def hello(name)\n  :symbol\nend", language = "ruby",
                   formatter_style = "lilypond", add_line_numbers = false)
    @test Set(_hex.(_glyphs(get_code_lines(listing)[2]))) == Set(["#000000"])
end

@testset "two files of one name are two listings" begin
    # the memo keys a file on its name AND its content
    texts = ["x = 1\n", "def f():\n    return 2\n"]
    counts = map(texts) do text
        mktempdir() do dir
            path = joinpath(dir, "same.py")
            write(path, text)
            length(get_code_lines(Code(code_file = path)))
        end
    end
    @test counts == [1, 2]
end

@testset "configs as a Dict, and `color` as the stroke" begin
    listing = Code(
        code_string = "x = 1",
        language = "python",
        background_config = Dict("color" => "#FF0000", "stroke_width" => 3),
        paragraph_config = Dict(:font_size => 12),
    )
    frame = get_background(listing)
    @test color_to_hex(frame.stroke_rgba[1]) == "#FF0000"
    @test frame.stroke_width[1] ≈ 3
    lines = Code(code_string = "H\nH", language = "text",
                 paragraph_config = Dict(:font_size => 12))
    rows = get_code_lines(lines)
    pitch = get_bottom(rows[1])[2] - get_bottom(rows[2])[2]
    @test pitch ≈ 1.5 * 0.75 * 12 / 72 atol = 1e-6
end

@testset "the same code gives the same points" begin
    a = Code(code_string = "for k in 1:3\n    println(k)\nend", language = "julia",
             background = "window")
    b = Code(code_string = "for k in 1:3\n    println(k)\nend", language = "julia",
             background = "window")
    fa, fb = get_family(a), get_family(b)
    @test length(fa) == length(fb)
    @test all(x.points == y.points && x.fill_rgba == y.fill_rgba for (x, y) in zip(fa, fb))
end

end  # _HAVE_PYGMENTIZE

@testset "a missing pygmentize is a clear error" begin
    mktempdir() do empty
        withenv("PATH" => empty) do
            err = try
                Code(code_string = "x = 1", language = "python")
                nothing
            catch e
                e
            end
            @test err isa ArgumentError
            @test occursin("pygmentize", err.msg) && occursin("pip install", err.msg)
            @test_throws ArgumentError get_pygments_style(Code, "vim")
        end
    end
end
end  # Code
