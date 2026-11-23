# text/code.jl — ManimCE's `Code`: a highlighted source listing.
#
# The colours come from Pygments, which Janim.jl does not take as a Julia
# dependency: `Code` calls the external program `pygmentize`, and only when a
# `Code` is built — the same arrangement as `via = :latex` and the system's
# `latex`, so a scene without a `Code` never looks for it. ONE call per
# listing, `-f html -O full,noclasses,debug_token_types`, hands back
# everything the listing needs:
#
#   · the code itself, one `<span title="Keyword">` per token type, escaped
#     with pygments' five entities (& < > " ');
#   · the style's stylesheet, one rule per styled token type, each closed by
#     the type's name (`body .k { color: #CDCD00 } /* Keyword */`);
#   · the background, the foreground (`body { background: …; color: … }`) and
#     the line-number colour (`span.linenos { color: … }`).
#
# A token's colour is the stylesheet's colour of ITS OWN type, read through
# the title — what pygments' `style_for_token` gives and Janim.py reads, and
# not the span's inline colour. The two differ where a type has no style of
# its own and the HTML borrows its parent's: lilypond's `String.Symbol`
# ("noinherit") is foreground in Janim.py and in this port, and its parent's
# colour in CE's HTML.
#
# The layout follows Janim.py, which measured it against CE: every line sits
# on its own baseline at CE's pitch, (1 + line_spacing) · 0.75 em with an em of
# font_size / 72, and the block's vertical extent takes the glyphs " pA<n>"
# that CE appends to its first and last lines (Pango exposes no baseline)
# directly, without gluing them to the text. So the listing's height depends
# on its line count only, the line numbers share the code's baselines, and the
# visible code is centred instead of being shifted by the suffix.

"""
    Code(; code_file = nothing, code_string = nothing, language = nothing,
         formatter_style = "vim", tab_width = 4, add_line_numbers = true,
         line_numbers_from = 1, background = "rectangle",
         background_config = nothing, paragraph_config = nothing)

ManimCE's highlighted source listing, with CE's names:

```julia
listing = Code(
    code_string = "for k in 1:3\\n    println(k)\\nend",
    language = "julia",
    background = "window",
)
```

The source is `code_file` (a path) or `code_string`. `language` is a Pygments
lexer name; left out, it is guessed from the file name, or from the code when
there is no file, and guessing is flaky: name it. From a file name the guess is
the one the `pygmentize` program makes (`get_lexer_for_filename`, the content
breaking ties), while CE and Janim.py call `guess_lexer_for_filename`, which
the program does not offer: the two agree except on a few extensions several
languages share (`.h`, `.m`, `.asm`, `.i`, `.hh`), where `language` decides. `formatter_style` is a
Pygments style name ([`get_styles_list`](@ref)`(Code)` lists them) or a style
from [`get_pygments_style`](@ref) with fields changed by `merge`. Tabs expand
to `tab_width` columns before highlighting.

The result is a parent with three parts. CE's attributes are getters here —
CE's `code.code_lines` is `get_code_lines(code)`:

  · [`get_background`](@ref)`(code)` — a `RoundedRectangle`; `background =
    "window"` adds three buttons inside it, as its child.
  · [`get_line_numbers`](@ref)`(code)` — one group per line, right-aligned on
    the code's baselines (absent with `add_line_numbers = false`), counting
    from `line_numbers_from`.
  · [`get_code_lines`](@ref)`(code)` — one group per line, ONE CHILD PER
    GLYPH. Spaces make no glyph, so `get_code_lines(code)[i][j]` is the j-th
    VISIBLE character of line i, and a blank line is an empty group.

Every colour comes from the style: the code, the line numbers and the
background (unless `background_config` sets `fill_color`). A `color` in
`paragraph_config` is ignored, as in CE.

`background_config` takes `buff` (0.3), `corner_radius` (0.2), `fill_color`
(the style's background), `fill_opacity` (1), `stroke_color` (white; `color`
is the same key), `stroke_width` (1) and `stroke_opacity` (1).
`paragraph_config` takes `font`, `font_size` (24, CE's scale: an em of
font_size / 72 units), `size` (the em in scene units instead), `line_spacing`
(0.5; −1 is CE's 0.3), `weight`, `slant`, `color` (ignored) and
`disable_ligatures` (Janim draws none). Both take a NamedTuple or a Dict; the
defaults live in `Janim.CODE_BACKGROUND_DEFAULTS` and
`Janim.CODE_PARAGRAPH_DEFAULTS`.

The font must be a real installed family (Janim resolves no fontconfig
alias such as "Monospace"); left out, it is the first installed of
`Janim.MONOSPACE_FONTS`: DejaVu Sans Mono, Menlo, Consolas, Liberation Mono,
Noto Sans Mono, Courier New.

Needs the program `pygmentize` (Pygments) on the `PATH`: `pipx install
pygments`, `pip install --user pygments`, `brew install pygments`, or the
distribution's package (`python3-pygments` on Debian, Ubuntu and Fedora).
"""
const Code = VMobject{:Code}

# CE's Pango scale: a font_size of 24 draws an em of 24/72 of a scene unit.
const _CODE_POINTS_PER_UNIT = 72.0
# CE's Paragraph pitch is (1 + line_spacing) · 0.75 em, whatever the font.
const _CODE_PITCH_FACTOR = 0.75
# CE's DEFAULT_LINE_SPACING_SCALE, used when line_spacing is −1.
const _CODE_DEFAULT_LINE_SPACING = 0.3
# CE's next_to(…, LEFT) gap between the line numbers and the code.
const _CODE_LINE_NUMBER_BUFF = 0.25
const _CODE_WINDOW_BUTTONS = ("#FF5F56", "#FFBD2E", "#27C93F")

"""
    MONOSPACE_FONTS

The families [`Code`](@ref) tries, in order, when `paragraph_config` names no
font. Janim resolves real families only (no fontconfig "Monospace" alias), so
the default is the first of these the system has.
"""
const MONOSPACE_FONTS = (
    "DejaVu Sans Mono",
    "Menlo",
    "Consolas",
    "Liberation Mono",
    "Noto Sans Mono",
    "Courier New",
)

"""
    CODE_BACKGROUND_DEFAULTS
    CODE_PARAGRAPH_DEFAULTS

CE's `Code.default_background_config` and `Code.default_paragraph_config`:
what a [`Code`](@ref) uses for every key its `background_config` or
`paragraph_config` leaves out. They are mutable on purpose, as CE's class
attributes are; a `fill_color` of `nothing` means the style's background, a
`font` of `nothing` the first installed of [`MONOSPACE_FONTS`](@ref).
"""
const CODE_BACKGROUND_DEFAULTS = Dict{Symbol,Any}(
    :buff => 0.3,
    :fill_color => nothing,
    :stroke_color => WHITE,
    :corner_radius => 0.2,
    :stroke_width => 1.0,
    :fill_opacity => 1.0,
)
"The `paragraph_config` half of [`CODE_BACKGROUND_DEFAULTS`](@ref)."
const CODE_PARAGRAPH_DEFAULTS = Dict{Symbol,Any}(
    :font => nothing,
    :font_size => 24,
    :line_spacing => 0.5,
    :disable_ligatures => true,
)

const _CODE_PARAGRAPH_KEYS = (
    :font,
    :font_size,
    :size,
    :line_spacing,
    :disable_ligatures,
    :color,
    :weight,
    :slant,
)
const _CODE_BACKGROUND_KEYS = (
    :buff,
    :corner_radius,
    :fill_color,
    :fill_opacity,
    :stroke_color,
    :stroke_width,
    :stroke_opacity,
    :color,
)

# ── pygmentize ──────────────────────────────────────────────────────────────

# One memo for every call: the same arguments and the same input give the
# same bytes, and a scene rebuilt by the daemon or by `render_frame` builds
# its listings again. Keyed on the program's path too, so a second Pygments
# on another PATH is asked afresh.
const _PYGMENTIZE_MEMO = Dict{String,String}()

"`pygmentize` on the PATH, or an error that names it and says how to install it."
function _pygmentize_path()
    exe = Sys.which("pygmentize")
    exe === nothing && throw(ArgumentError(
        "Code needs the program `pygmentize` (Pygments) on the PATH, and none " *
        "was found. Install it with `pipx install pygments`, " *
        "`pip install --user pygments`, `brew install pygments` or the " *
        "distribution's package (`python3-pygments` on Debian, Ubuntu and " *
        "Fedora), and make sure the directory it lands in (often ~/.local/bin) " *
        "is on the PATH."))
    return exe
end

"""
    _pygmentize(args; input = nothing, file = nothing) → String

Run `pygmentize args…` with `input` on its stdin, or with `file` as its input
file (a pair `(path, key)`: pygmentize reads `path`, and `key` — the file's
name and content — stands for it in the memo, so a temporary copy of the same
file hits the memo), and return its stdout. A failure is an ArgumentError
carrying pygmentize's own message.
"""
function _pygmentize(args::Vector{String}; input = nothing, file = nothing)
    exe = _pygmentize_path()
    key = join([exe; args; file === nothing ? "" : file[2]; something(input, "")], '\0')
    out = get(_PYGMENTIZE_MEMO, key, nothing)
    out === nothing || return out
    argv = file === nothing ? args : [args; file[1]]
    outbuf = IOBuffer()
    errbuf = IOBuffer()
    process = run(
        pipeline(
            `$exe $argv`;
            stdin = input === nothing ? devnull : IOBuffer(input),
            stdout = outbuf,
            stderr = errbuf,
        );
        wait = false,
    )
    wait(process)
    if !success(process)
        reason = strip(String(take!(errbuf)))
        reason = replace(reason, r"^Error: "m => "")
        throw(ArgumentError(
            "Code: pygmentize failed: " *
            (isempty(reason) ? "it exited with code $(process.exitcode)" : reason)))
    end
    out = String(take!(outbuf))
    _PYGMENTIZE_MEMO[key] = out
    return out
end

"`str.expandtabs` as Python has it: columns reset at \\n and \\r; a size ≤ 0 drops tabs."
function _expandtabs(s::AbstractString, tabsize::Integer)
    occursin('\t', s) || return String(s)
    io = IOBuffer()
    column = 0
    for c in s
        if c == '\t'
            if tabsize > 0
                n = tabsize - column % tabsize
                for _ in 1:n
                    write(io, ' ')
                end
                column += n
            end
        else
            write(io, c)
            column = (c == '\n' || c == '\r') ? 0 : column + 1
        end
    end
    return String(take!(io))
end

"`#RGB` or `#RRGGBB` at the start of a CSS declaration list, as `#RRGGBB`; else `nothing`."
function _css_color(declarations::AbstractString)
    m = match(r"^\s*color: #([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b", declarations)
    m === nothing && return nothing
    hex = uppercase(m.captures[1])
    length(hex) == 3 && (hex = string(hex[1], hex[1], hex[2], hex[2], hex[3], hex[3]))
    return "#" * hex
end

"pygments' five HTML entities back to their characters."
_unescape_pygments(s::AbstractString) = replace(
    s,
    "&lt;" => "<",
    "&gt;" => ">",
    "&quot;" => "\"",
    "&#39;" => "'",
    "&amp;" => "&",
)

"""
    _style_colors(css) → (background, text, line_number, tokens)

The colours a pygments stylesheet (prefixed with `body`) carries: the raw
background colour (`nothing` when the style has none), the foreground (the
style of `Text`, `nothing` when unstyled), the raw line-number colour, and one
`type name => colour` pair per styled token type, `nothing` for a type styled
without a colour.
"""
function _style_colors(css::AbstractString)
    bg = match(r"^body \{ background: ([^;]*);(.*)\}\s*$"m, css)
    background = bg === nothing ? nothing : String(strip(bg.captures[1]))
    text = bg === nothing ? nothing : _css_color(bg.captures[2])
    ln = match(r"^span\.linenos \{ color: ([^;]*);"m, css)
    line_number = ln === nothing ? "inherit" : String(strip(ln.captures[1]))
    tokens = Dict{String,Union{Nothing,String}}()
    for m in eachmatch(r"^body \.\S+ \{ (.*) \} /\* (\S+) \*/\s*$"m, css)
        tokens[m.captures[2]] = _css_color(m.captures[1])
    end
    return (; background, text, line_number, tokens)
end

"""
    _pygments_lines(html, tokens) → Vector{Tuple{String,Vector{Union{Nothing,String}}}}

The `<pre>` of a full pygments page, one `(text, colours)` per line: the
line's characters and, per character, the colour of its token type in
`tokens` — `nothing` for the foreground. The lexer ends the code with a
newline, which opens one empty last line; it is dropped.
"""
function _pygments_lines(html::AbstractString, tokens)
    first_pre = findfirst("<pre", html)
    first_pre === nothing && throw(ArgumentError(
        "Code: pygmentize returned no <pre> block"))
    open_end = findnext('>', html, last(first_pre))
    close_pre = findlast("</pre>", html)
    body = SubString(html, open_end + 1, prevind(html, first(close_pre)))
    lines = Tuple{String,Vector{Union{Nothing,String}}}[]
    text = IOBuffer()
    colours = Union{Nothing,String}[]
    current = nothing                       # the colour of the open span
    i = firstindex(body)
    while i <= lastindex(body)
        if body[i] == '<'
            j = findnext('>', body, i)
            tag = SubString(body, i, j)
            if startswith(tag, "</span")
                current = nothing
            else
                title = match(r" title=\"([^\"]*)\"", tag)
                style = match(r" style=\"([^\"]*)\"", tag)
                # the colour of the token's OWN type (Janim.py's `style_for_token`);
                # a type the stylesheet does not list has no style of its own
                current = title !== nothing ? get(tokens, title.captures[1], nothing) :
                          style !== nothing ? _css_color(style.captures[1]) : nothing
            end
            i = nextind(body, j)
        else
            j = something(findnext('<', body, i), lastindex(body) + 1)
            for c in _unescape_pygments(SubString(body, i, prevind(body, j)))
                if c == '\n'
                    push!(lines, (String(take!(text)), colours))
                    colours = Union{Nothing,String}[]
                else
                    write(text, c)
                    push!(colours, current)
                end
            end
            i = j
        end
    end
    push!(lines, (String(take!(text)), colours))
    length(lines) > 1 && isempty(last(lines)[1]) && pop!(lines)
    return lines
end

"""
    _highlight(code, raw, language, code_file, style_name) → (lines, colors)

Highlight `code` (tabs already expanded) through ONE pygmentize call and read
the page back. The lexer is `language` when named, else guessed: from the
file's name (pygmentize's `get_lexer_for_filename`, given a copy of the
expanded code under the same name), or from `raw`, the code as written (a
separate `-C` call only when expanding the tabs changed it, so the guess sees
what Janim.py's `guess_lexer` sees).
"""
function _highlight(code::String, raw::String, language, code_file, style_name::String)
    args = ["-f", "html", "-O", "full,noclasses,debug_token_types,encoding=utf-8",
            "-P", "style=" * style_name]
    if language !== nothing
        html = _pygmentize([args; "-l"; String(language)]; input = code)
    elseif code_file !== nothing
        name = basename(String(code_file))
        html = mktempdir() do dir
            path = joinpath(dir, name)
            write(path, code)
            _pygmentize(args; file = (path, string(name, '\0', code)))
        end
    else
        if code != raw
            alias = strip(_pygmentize(["-C", "-O", "inencoding=utf-8"]; input = raw))
            args = [args; "-l"; String(alias)]
        end
        html = _pygmentize(args; input = code)
    end
    colors = _style_colors(html)
    return _pygments_lines(html, colors.tokens), colors
end

# ── the style helpers ───────────────────────────────────────────────────────

const _PYGMENTS_STYLES = Ref{Union{Nothing,Vector{String}}}(nothing)

"""
    get_styles_list(Code) → Vector{String}

The names of every Pygments style `pygmentize` knows, built-in and plugins, in
Pygments' order (CE's `Code.get_styles_list()`). Asked once per session.
"""
function get_styles_list(::Type{Code})
    _PYGMENTS_STYLES[] === nothing || return _PYGMENTS_STYLES[]
    listing = _pygmentize(["-L", "styles"])
    names = [String(m.captures[1]) for m in eachmatch(r"^\* (.+):\s*$"m, listing)]
    _PYGMENTS_STYLES[] = names
    return names
end

"""
    get_pygments_style(Code, name) → NamedTuple

The Pygments style registered under `name` (CE's
`Code.get_pygments_style(name)`), as the colours a [`Code`](@ref) reads from it:
`(; name, background_color, line_number_color, text_color)` —
`line_number_color` may be `"inherit"` (the foreground) and `text_color`
`nothing` (black). Pass it, or a `merge` of it, as `formatter_style`:

```julia
style = merge(
    get_pygments_style(Code, "xcode"),
    (background_color = "#123456", line_number_color = "#ABCDEF"),
)
Code(code_string = "x = 1", language = "python", formatter_style = style)
```

The token colours always come from the style called `name`; the other three
fields are what a CE subclass overriding `background_color` and
`line_number_color` changes.
"""
function get_pygments_style(::Type{Code}, name::Union{AbstractString,Symbol})
    css = _pygmentize(["-S", String(name), "-f", "html", "-a", "body"])
    colors = _style_colors(css)
    return (
        name = String(name),
        background_color = colors.background,
        line_number_color = colors.line_number,
        text_color = colors.text,
    )
end

# ── configuration ───────────────────────────────────────────────────────────

_code_kw(::Nothing) = (;)
_code_kw(x::NamedTuple) = x
_code_kw(x::AbstractDict) = NamedTuple(Symbol(k) => v for (k, v) in pairs(x))
_code_kw(x) = throw(ArgumentError(
    "Code's configs are a NamedTuple or a Dict, like (font_size = 18,), " *
    "not a $(typeof(x))"))

function _check_code_keys(config::NamedTuple, allowed, what::String)
    unknown = sort!([String(k) for k in keys(config) if !(k in allowed)])
    isempty(unknown) || throw(ArgumentError(
        "Code's $what does not take $(join(unknown, ", ")); it takes " *
        join(String.(allowed), ", ")))
    return config
end

"The first family of `MONOSPACE_FONTS` that this system has."
function _default_monospace_font()
    for family in MONOSPACE_FONTS
        f = _findfont(family)
        f === nothing && continue
        lowercase(strip(f.family_name)) == lowercase(family) && return family
    end
    throw(ArgumentError(
        "Code found none of the monospace families " * join(MONOSPACE_FONTS, ", ") *
        "; pass paragraph_config = (font = <an installed family>,)"))
end

"CE's face name: the family, then the weight and the slant unless they are regular."
function _code_face_name(family::AbstractString, weight, slant)
    words = String[]
    for value in (weight, slant)
        value === nothing && continue
        s = lowercase(String(string(value)))
        s in ("normal", "regular") && continue
        push!(words, uppercasefirst(s))
    end
    return join([String(family); words], " ")
end

function _code_paragraph(config)
    user = _check_code_keys(_code_kw(config), _CODE_PARAGRAPH_KEYS, "paragraph_config")
    value(k) = haskey(user, k) ? user[k] : get(CODE_PARAGRAPH_DEFAULTS, k, nothing)
    for k in keys(CODE_PARAGRAPH_DEFAULTS)
        k in _CODE_PARAGRAPH_KEYS || throw(ArgumentError(
            "Janim.CODE_PARAGRAPH_DEFAULTS holds `$k`, which Code does not take"))
    end
    family = value(:font)
    if family === nothing || isempty(string(family))
        family = _default_monospace_font()
    end
    font = _code_face_name(string(family), value(:weight), value(:slant))
    f = _findfont(font)
    f === nothing && throw(ArgumentError("Code: cannot find the font «$font»"))
    _assert_family(font, f, "Code's paragraph_config font")
    size = value(:size) !== nothing ? Float64(value(:size)) :
           Float64(something(value(:font_size), 24)) / _CODE_POINTS_PER_UNIT
    (isfinite(size) && size > 0) || throw(ArgumentError(
        "Code needs a positive, finite text size, got $size"))
    line_spacing = Float64(something(value(:line_spacing), 0.5))
    line_spacing == -1 && (line_spacing = _CODE_DEFAULT_LINE_SPACING)
    return (; font, size, line_spacing)
end

function _code_background(config, style_background)
    user = _check_code_keys(_code_kw(config), _CODE_BACKGROUND_KEYS, "background_config")
    for k in keys(CODE_BACKGROUND_DEFAULTS)
        k in _CODE_BACKGROUND_KEYS || throw(ArgumentError(
            "Janim.CODE_BACKGROUND_DEFAULTS holds `$k`, which Code does not take"))
    end
    value(k, default = nothing) =
        haskey(user, k) ? user[k] : get(CODE_BACKGROUND_DEFAULTS, k, default)
    # `color` names the stroke, and wins wherever it comes from (Janim.py's rule)
    has_color = haskey(user, :color) || haskey(CODE_BACKGROUND_DEFAULTS, :color)
    stroke_color = has_color ? value(:color) : value(:stroke_color, WHITE)
    fill_color = value(:fill_color)
    if fill_color === nothing
        fill_color = style_background === nothing || isempty(style_background) ?
                     BLACK : style_background
    end
    return (
        buff = Float64(value(:buff, 0.3)),
        corner_radius = Float64(value(:corner_radius, 0.2)),
        fill_color,
        fill_opacity = Float64(value(:fill_opacity, 1.0)),
        stroke_color,
        stroke_width = Float64(value(:stroke_width, 1.0)),
        stroke_opacity = Float64(value(:stroke_opacity, 1.0)),
    )
end

# ── the parts ───────────────────────────────────────────────────────────────

"One line of text on its baseline, pen at x = 0; an empty group when nothing in it draws."
function _code_line(text::String, paragraph, color, runs)
    isempty(strip(text)) && return VGroup()
    try
        return TextMobject(
            text;
            font = paragraph.font,
            size = paragraph.size,
            color,
            center = false,
            t2c = isempty(runs) ? nothing : runs,
        )
    catch err
        # characters that are all spaces or have no outline (U+200B…): nothing to draw
        err isa ArgumentError && endswith(err.msg, "produced no geometry") &&
            return VGroup()
        rethrow()
    end
end

"The colour runs of one line, as TextMobject's `t2c`: 1-based character ranges."
function _code_runs(colours::Vector{Union{Nothing,String}})
    runs = Pair{UnitRange{Int},String}[]
    i = 1
    while i <= length(colours)
        c = colours[i]
        j = i
        while j < length(colours) && colours[j+1] == c
            j += 1
        end
        c === nothing || push!(runs, i:j => c)
        i = j + 1
    end
    return runs
end

"(left, bottom, right, top) over the members that draw something; `nothing` if none does."
function _code_ink_box(mobs)
    box = nothing
    for m in mobs
        any(has_points, get_family(m)) || continue
        lo, _, hi = get_bounding_box(m)
        b = (Float64(lo[1]), Float64(lo[2]), Float64(hi[1]), Float64(hi[2]))
        box = box === nothing ? b :
              (min(box[1], b[1]), min(box[2], b[2]), max(box[3], b[3]), max(box[4], b[4]))
    end
    return box
end

function _code_background_mobject(kind::String, config, left, right, bottom, top)
    buttons = nothing
    if kind == "window"
        buttons = VGroup(
            (Dot(; radius = 0.1, fill_color = c, stroke_width = 0.0)
             for c in _CODE_WINDOW_BUTTONS)...,
        )
        arrange!(buttons, RIGHT; buff = 0.1)
        # CE: next_to(content, UP, buff=0.1), align_to(content, LEFT), shift
        # 0.1 left, surround everything, then shift the buttons 0.1 up-left.
        shift!(
            buttons,
            Point3f(
                left - 0.1 - Float64(get_left(buttons)[1]),
                top + 0.1 - Float64(get_bottom(buttons)[2]),
                0,
            ),
        )
        left = min(left, Float64(get_left(buttons)[1]))
        right = max(right, Float64(get_right(buttons)[1]))
        top = max(top, Float64(get_top(buttons)[2]))
        shift!(buttons, 0.1 * UP + 0.1 * LEFT)
    end
    rectangle = RoundedRectangle(
        width = right - left + 2 * config.buff,
        height = top - bottom + 2 * config.buff,
        corner_radius = config.corner_radius,
    )
    move_to!(rectangle, Point3f((left + right) / 2, (bottom + top) / 2, 0))
    set_fill!(rectangle; color = config.fill_color, opacity = config.fill_opacity)
    set_stroke!(
        rectangle;
        color = config.stroke_color,
        width = config.stroke_width,
        opacity = config.stroke_opacity,
    )
    buttons === nothing || add!(rectangle, buttons)
    set_key!(rectangle, "background")
    return rectangle
end

# ── Code ────────────────────────────────────────────────────────────────────

function (::Type{Code})(; code_file = nothing, code_string = nothing,
                        language = nothing, formatter_style = "vim",
                        tab_width::Integer = 4, add_line_numbers::Bool = true,
                        line_numbers_from::Integer = 1,
                        background::Union{AbstractString,Symbol} = "rectangle",
                        background_config = nothing, paragraph_config = nothing)
    kind = String(background)
    kind in ("rectangle", "window") || throw(ArgumentError(
        "Unknown background type: $kind — use \"rectangle\" or \"window\""))
    raw = if code_file !== nothing
        read(String(code_file), String)
    elseif code_string !== nothing
        String(code_string)
    else
        throw(ArgumentError("Either a code file or a code string must be specified."))
    end
    style = if formatter_style isa Union{AbstractString,Symbol}
        (; name = String(formatter_style))
    elseif formatter_style isa NamedTuple && haskey(formatter_style, :name)
        formatter_style
    else
        throw(ArgumentError(
            "formatter_style is a Pygments style name or a style from " *
            "get_pygments_style(Code, name), not a $(typeof(formatter_style))"))
    end
    paragraph = _code_paragraph(paragraph_config)
    code = _expandtabs(raw, tab_width)
    lines, colors = _highlight(code, raw, language, code_file, String(style.name))

    # a style from get_pygments_style may carry its own three colours (a merge)
    style_background = get(style, :background_color, colors.background)
    text_color = get(style, :text_color, colors.text)
    line_number_color = get(style, :line_number_color, colors.line_number)
    config = _code_background(background_config, style_background)
    foreground = something(text_color, BLACK)
    if line_number_color === nothing || isempty(line_number_color) ||
       line_number_color == "inherit"
        line_number_color = foreground
    end

    m = vmob(:Code)
    pitch = (1 + paragraph.line_spacing) * _CODE_PITCH_FACTOR * paragraph.size
    rows = VGroup()
    for (index, (text, colours)) in enumerate(lines)
        line = _code_line(text, paragraph, foreground, _code_runs(colours))
        shift!(line, -(index - 1) * pitch * UP)
        add!(rows, line)
    end
    set_key!(rows, "code_lines")

    # The vertical extents of " pA<n>" that CE appends to the first and last
    # lines, measured on their own baselines instead of glued to the text.
    reference = _code_line("pA" * string(line_numbers_from), paragraph, foreground, ())
    reference_top = Float64(get_top(reference)[2])
    reference_bottom = Float64(get_bottom(reference)[2])
    last_baseline = -(length(lines) - 1) * pitch
    ink = _code_ink_box(rows.submobjects)
    top = ink === nothing ? reference_top : max(reference_top, ink[4])
    bottom = ink === nothing ? last_baseline + reference_bottom :
             min(last_baseline + reference_bottom, ink[2])
    center_x = ink === nothing ? 0.0 : (ink[1] + ink[3]) / 2
    shift_y = -(top + bottom) / 2
    shift!(rows, Point3f(-center_x, shift_y, 0))
    baselines = [-(index - 1) * pitch + shift_y for index in eachindex(lines)]
    top += shift_y
    bottom += shift_y
    code_left = ink === nothing ? 0.0 : ink[1] - center_x
    code_right = ink === nothing ? 0.0 : ink[3] - center_x

    content = Mobject[rows]
    if add_line_numbers
        numbers = VGroup()
        for (offset, baseline) in enumerate(baselines)
            number = _code_line(string(line_numbers_from + offset - 1), paragraph,
                                line_number_color, ())
            shift!(
                number,
                Point3f(
                    code_left - _CODE_LINE_NUMBER_BUFF - Float64(get_right(number)[1]),
                    baseline,
                    0,
                ),
            )
            add!(numbers, number)
        end
        set_key!(numbers, "line_numbers")
        pushfirst!(content, numbers)
        add!(m, numbers)
    end
    add!(m, rows)

    box = _code_ink_box(content)
    left = box === nothing ? code_left : min(box[1], code_left)
    right = box === nothing ? code_right : max(box[3], code_right)
    top = box === nothing ? top : max(top, box[4])
    bottom = box === nothing ? bottom : min(bottom, box[2])
    add_to_back!(m, _code_background_mobject(kind, config, left, right, bottom, top))
    return m
end

"The part of a `Code` that carries `key`, or an ArgumentError naming what is missing."
function _code_part(c::Code, key::String, missing::String)
    for sub in c.submobjects
        sub isa VMobject && key in sub.keys && return sub
    end
    throw(ArgumentError(missing))
end

"""
    get_code_lines(code) → VGroup

The listing's lines — CE's `code.code_lines`: one group per line, one child per
visible glyph. `get_code_lines(code)[i][j]` is the j-th character of line i
that is not a space; a blank line is an empty group.
"""
get_code_lines(c::Code) = _code_part(c, "code_lines", "this Code has no code_lines part")

"""
    get_line_numbers(code) → VGroup

The line numbers — CE's `code.line_numbers`: one group per line, on the code's
baselines. An ArgumentError when the listing was built with
`add_line_numbers = false`.
"""
get_line_numbers(c::Code) = _code_part(
    c,
    "line_numbers",
    "this Code was built with add_line_numbers = false, so it has no line numbers",
)

"""
    get_background(code) → RoundedRectangle

The listing's background — CE's `code.background`; with `background =
"window"` its one child is the group of three buttons.
"""
get_background(c::Code) = _code_part(c, "background", "this Code has no background part")
