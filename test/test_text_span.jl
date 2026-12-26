# `span(m, text)`: the glyphs a formula or a text draws for a piece of its
# string, as drawn.
#
#   julia --project=. test/test_text_span.jl
#
# A formula has one child per GLYPH, not per character: spaces draw nothing and
# LaTeX's ligatures (ff, fi, fl, ffi, ffl, -- and ---) are one glyph each, so
# `line[14:24]` counted in characters paints the neighbours. Selecting by text
# existed only through `isolate`/`t2c`, which brace the piece before the
# compile and can change the spacing and break the ligatures. `span` reads
# which glyph came from which characters afterwards, off a twin of the source
# with the piece marked in colour, compiled only when it is asked; the formula
# is typeset as before, with the same documents in the LaTeX cache.
#
# Janim.py's tests/test_text_span.py holds the same cases, and
# data/text_span.tsv the glyphs it answers (data/text_span.py writes it). The
# testsets that go through LaTeX are skipped without `latex` and `dvisvgm`.
# No GPU.

using Janim
using Test

const LOGIC = raw"$P$ is \textit{necessary} and \textit{sufficient} for $Q$"

place(m, part) = [findfirst(c -> c === g, m.submobjects) for g in part.submobjects]
at(m, text, k...) = place(m, span(m, text, k...))

"The message of the ArgumentError `f()` raises."
function refusal(f)
    try
        f()
    catch err
        err isa ArgumentError && return err.msg
        rethrow()
    end
    return "(no error)"
end
refuses(f, words...) = (message = refusal(f); all(w -> occursin(w, message), words) || (@info(message, words); false))

"The same outlines wherever they stand."
same_outlines(a, b) = length(a) == length(b) && all(zip(a, b)) do (p, q)
    length(p.points) == length(q.points) &&
        all(i -> maximum(abs, (p.points[i] - p.points[1]) - (q.points[i] - q.points[1])) < 1f-4, eachindex(p.points))
end

@testset "span" begin

@testset "a TextMobject: spaces draw nothing" begin
    line = TextMobject("stable orbit, stable  heart")
    @test length(line) == 23
    @test at(line, "stable orbit") == 1:11
    @test at(line, "stable") == [1:6; 13:18] && at(line, "stable", 2) == 13:18 && at(line, "stable", 1) == 1:6
    @test [get_keys(g) for g in span(line, "heart")] == [[string(c)] for c in "heart"]
    @test refuses(() -> span(line, " "), "draws no glyph")
    @test refuses(() -> span(line, "absent"), "not in the text")
    @test refuses(() -> span(line, ""), "empty")
    @test refuses(() -> span(line, "stable", 3), "occurs 2 time(s)")
    @test refuses(() -> span(line, "stable", 0), "1-based")
    # characters that are not spaces and draw nothing either
    gaps = @test_logs (:warn,) match_mode = :any TextMobject("ab\tcd\u200bef\nxy")
    @test length(gaps) == 8
    @test [get_keys(g)[1] for word in ("cd", "ef", "xy") for g in span(gaps, word)] == ["c", "d", "e", "f", "x", "y"]
    @test refuses(() -> span(gaps, "\u200b"), "draws no glyph")
end

@testset "it is the text's own children, one group per question" begin
    line, untouched = TextMobject("stable orbit"), TextMobject("stable orbit")
    part = span(line, "orbit")
    @test all(((i, g),) -> g === line.submobjects[i], zip(7:11, part))
    @test span(line, "orbit") === part
    set_color!(part; color = RED)
    painted = [i for (i, (a, b)) in enumerate(zip(line, untouched)) if a.fill_rgba != b.fill_rgba]
    @test painted == 7:11
    @test [g.points for g in line] == [g.points for g in untouched]
    @test get_keys(line[1]) == get_keys(untouched[1]) && line.key_runs == untouched.key_runs
end

@testset "a number answers for what it reads" begin
    number = DecimalNumber(3.14159; num_decimal_places = 3)
    keys_of(part) = [get_keys(g)[1] for g in part]
    @test keys_of(span(number, "14")) == ["1", "4"]
    set_value!(number, 12.5)
    @test keys_of(span(number, "2.5")) == ["2", ".", "5"]
    @test refuses(() -> span(number, "14"), "not in the text «12.500»")
    angle = DecimalNumber(90; num_decimal_places = 0, unit = raw"^\circ")
    @test keys_of(span(angle, "90")) == ["9", "0"]
end

@testset "copies, animations and become!" begin
    line = TextMobject("stable orbit")
    play!(Timeline(; fps = 4), Write(line))
    play!(Timeline(; fps = 4), animate(line, (shift!, UP), (scale!, 1.3), (rotate!, 0.3)))
    @test at(line, "orbit") == 7:11
    @test at(copy(line), "orbit") == 7:11
    # it holds the source's children after become!, and is asked for the source's text
    become!(line, TextMobject("a heart"))
    @test at(line, "heart") == 2:6 && refuses(() -> span(line, "orbit"), "not in the text")
    # positions mean nothing once the text lost or gained children
    remove!(line, line[1])
    @test refuses(() -> span(line, "heart"), "5 children and was built with 6")
end

@testset "what was not typeset says so" begin
    @test refuses(() -> span(Square(), "a"), "Square was not typeset")
    @test refuses(() -> span(Axes((-1, 1, 1), (-1, 1, 1)), "a"), "was not typeset")
    # and the message of a missing key names it
    @test refuses(() -> TextMobject("stable orbit")["orbit"], "span(t")
end

@testset "through :math, a run of the piece's glyphs" begin
    formula = Tex(raw"\frac{a+b}{c} = a^2"; via = :math)
    chars = [get_keys(c)[1] for c in formula]
    @test chars[at(formula, "a+b")] == ["a", "+", "b"]
    @test length(at(formula, "a")) == 2 && at(formula, "a", 2) == at(formula, "a")[2:2]
    @test chars[at(formula, raw"\frac{a+b}{c}")] == [chars[1:findfirst(==("="), chars)-1];]
    @test refuses(() -> span(formula, "x"), "not in the source")
    @test refuses(() -> span(formula, "fr"), "only inside commands")
    # the same glyph written twice and told apart by its place, or refused: never one for the other
    root = Tex(raw"\sqrt{a^2+b^2} = b"; via = :math)
    @test at(root, "b") == [6, 9] && at(root, "b", 1) == [6] && at(root, "b", 2) == [9]
    # «ab» is written once here, and a^b draws the same run of glyphs
    @test refuses(() -> span(Tex("ab + a^b"; via = :math), "ab"), "written 1 time(s)", "drawn 2", "via = :latex")
    @test refuses(() -> span(Tex("x + y"; via = :typst), "x"), "Typst")
end

if Sys.which("latex") === nothing || Sys.which("dvisvgm") === nothing
    @info "latex and dvisvgm are not on the PATH: the LaTeX testsets of span are skipped"
else

@testset "through LaTeX: glyphs, not characters" begin
    line = LTex(LOGIC)
    @test length(line) == 27
    @test at(line, "necessary") == 4:12
    @test at(line, "sufficient") == 16:23                    # s u ffi c i e n t
    @test at(line, raw"\textit{necessary} and \textit{sufficient}") == 4:23
    # the outlines of the words typeset alone, at the same size
    for word in ("necessary", "sufficient")
        @test same_outlines(span(line, word).submobjects, LTex("\\textit{$word}").submobjects)
    end
    untouched = LTex(LOGIC)
    @test [g.points for g in line] == [g.points for g in untouched]
    @test at(TexText(LOGIC), "sufficient") == 16:23
end

@testset "a ligature is whole and cannot be cut" begin
    line = LTex("the first fine file -- and the final fix --- fin")
    @test at(line, "fi") == [4, 8, 11, 21, 25, 28]
    @test length(span(line, "first")) == 4 && length(span(line, "---")) == 1
    @test refuses(() -> span(line, "--"), "ligature")                  # the -- inside ---
    @test refuses(() -> span(LTex(LOGIC), "suf"), "ligature", "28 glyphs instead of 27")
    @test at(LTex(LOGIC), "suffic") == 16:19
end

@testset "math mode keeps its spacing" begin
    formula = Tex("a = b + c"; via = :latex)
    width = get_width(formula)
    @test at(formula, "=") == [2] && at(formula, "+") == [4]
    @test get_width(formula) == width
    @test get_width(Tex("a = b + c"; via = :latex, isolate = ["+"])) < 0.95 * width      # what isolate does to it
    sums = Tex(raw"\sum_{i=1}^n i^2 = \frac{n(n+1)(2n+1)}{6}"; via = :latex)
    @test at(sums, "(2n+1)") == 15:20 && at(sums, "=", 2) == [8]
    # marked, the + loses its spacing and the fraction's bar is shorter: a rule may change length
    @test at(sums, "+") == [12, 18]
    @test refuses(() -> span(sums, raw"\sum"), "another order")         # marked alone it loses its limits
    line = LTex(raw"if $x^2 + y^2 = r^2$ then $x \le r$")
    @test at(line, "x^2") == [3, 4] && at(line, raw"$x \le r$") == 15:17
end

@testset "beside isolate and t2c" begin
    formula = Tex("x^2 + y^2 = r^2"; via = :latex, isolate = ["x^2", "y^2"], t2c = Dict("r" => RED))
    @test span(formula, "x^2").submobjects == formula["x^2"].submobjects
    @test at(formula, "= r^2") == 6:8
    @test refuses(() -> span(formula, "^2 + y"), "cannot be marked")    # it crosses the key x^2
end

@testset "what LaTeX cannot mark" begin
    line = LTex(LOGIC)
    @test refuses(() -> span(line, "necessary and sufficient"), "not in the source", raw"commands and $ included")
    @test refuses(() -> span(line, "it"), "only inside commands")
    @test refuses(() -> span(Tex(raw"\left( a + b \right)^2"; via = :latex), "("), "LaTeX rejects")
end

@testset "the template as it was" begin
    # a template that grows after the formula was typeset does not change what span compiles
    tpl = add_to_preamble!(TexTemplate(), raw"\newcommand{\word}{fine}")
    line = LTex(raw"a \word{} line"; template = tpl)
    add_to_preamble!(tpl, raw"\this is not LaTeX")
    @test at(line, "line") == 5:8                            # a, fi, n, e, then l i n e
end

@testset "without span the cache holds what it held" begin
    folder = mktempdir()
    withenv("JANIM_TEX_CACHE" => folder) do
        source = raw"a cache probe with \textit{office} and fine -- words"
        line = LTex(source)
        built = readdir(folder)
        @test length(built) <= 2                                        # the document and the calibration
        @test length(span(line, "office")) == 4
        added = setdiff(readdir(folder), built)
        @test length(added) == 1 && issubset(built, readdir(folder))
        span(line, "office")
        @test length(readdir(folder)) == length(built) + 1
    end
end

@testset "the same glyphs as Janim.py" begin
    build = Dict("math" => s -> Tex(s; via = :latex), "text" => LTex, "plain" => TextMobject)
    typeset = Dict{NTuple{2,String},Any}()
    for row in readlines(joinpath(@__DIR__, "data", "text_span.tsv"))[2:end]
        route, source, piece, children, every, last_one = String.(split(row, '\t'))
        m = get!(() -> build[route](source), typeset, (route, source))
        @test length(m) == parse(Int, children)
        there(s) = parse.(Int, split(s))
        if isempty(every)
            @test refusal(() -> span(m, piece)) != "(no error)"
        else
            @test at(m, piece) == there(every)
            n = length(Janim._span_runs(m, m.typeset, piece))
            @test at(m, piece, n) == there(last_one)
        end
    end
end

end # LaTeX

end
