# The SHA-256 of every frame of the example scenes: whether a change moved a
# pixel, and which. The twin of Janim.py's
# skills/janim-tests/scripts/frame_hashes.py, with the same files, so a seal of
# one library also compares with a seal of the other.
#
#     julia --project=. test/frame_hashes.jl seal OUT_DIR [--only SUBSTR]... [--size WxH] [--fps N]
#     julia --project=. test/frame_hashes.jl compare BEFORE_DIR AFTER_DIR [--only SUBSTR]...
#
# `seal` draws every scene of examples/{tutorial,gallery,scenes,demo} of the
# checkout Janim is loaded from (the `*.es.jl` twins left out), at 640×360 and
# 10 fps, in ONE process (a process each would compile the engine's methods 126
# times), and writes to OUT_DIR:
#
#     <relative path with __ for />__<function>.tsv    one `index<TAB>sha256` line per frame
#     summary.tsv                                      file, function, frames, seconds — or ERR and the message
#     driver.txt                                       the route that drew, the Julia, the commit, the size
#
# The hashes are of the raw RGB bytes the encoder is about to get
# (`Janim._FRAME_TAP`), so the mp4 never enters the comparison. `--only` takes
# the scenes whose path contains the text (repeatable): a seal can be made in
# parts, one after another into the same folder.
#
# `compare` prints SAME, DIFFER n/N (first frame k) or MISSING per scene and the
# totals, and exits 1 when anything differs or is missing. Frames are
# reproducible within a route (RADV, lavapipe…), not across them: seals of two
# routes, or of two sizes, are refused with exit 2.
#
# test/runtests.jl does not seal anything: it takes minutes. The module below
# also hashes one scene for the tests that compare runs (`FrameHashes.of_scene`,
# test_segments.jl), and test_frame_hashes.jl tests the comparison.

module FrameHashes

using SHA: sha256

const FOLDERS = ("tutorial", "gallery", "scenes", "demo")

"Janim, loaded when something is drawn: `compare` only reads text."
_janim() = Base.require(Base.PkgId(Base.UUID("a9cbc689-9ae3-4b91-8a6c-a697d8ff0f9e"), "Janim"))

"The hashes of the frames the pipeline hands to the encoder while `f()` runs, in order."
function tapped(f)
    J = _janim()
    hashes = String[]
    J._FRAME_TAP[] = (_, bytes) -> push!(hashes, bytes2hex(sha256(bytes)))
    try
        f()
    finally
        J._FRAME_TAP[] = nothing
    end
    return hashes
end

"The hashes of the frames of a scene function; `kw` are `Scene`'s."
of_scene(construct; kw...) = mktempdir() do dir
    tapped() do
        Base.invokelatest(_janim().Scene, construct; output = joinpath(dir, "x.mp4"), progress = false, kw...)
    end
end

_option(args, name, default) = (i = findlast(==(name), args); i === nothing ? default : args[i+1])
_options(args, name) = [args[i+1] for i in eachindex(args) if args[i] == name]
_first_line(err) = first(split(sprint(showerror, err), '\n'))

"The example files of the checkout at `root`, sorted, as paths under `examples/`."
function example_files(root)
    examples = joinpath(root, "examples")
    return sort!([relpath(joinpath(dir, f), examples)
                  for folder in FOLDERS for (dir, _, files) in walkdir(joinpath(examples, folder)) for f in files
                  if endswith(f, ".jl") && !endswith(f, ".es.jl") && "output" ∉ splitpath(dir)])
end

"The scene functions of an example file, in a module of their own: `construct`, or several (`08_tux_wild.jl` has three)."
function _scenes(path)
    world = Module(:SceneFile)
    Core.eval(world, :(eval(x) = Core.eval($world, x); include(p) = Base.include($world, p)))
    Base.include(world, path)
    found = Base.invokelatest(names, world; all = true)
    return [name => Base.invokelatest(getfield, world, name) for name in found if startswith(string(name), "construct")]
end

"The lines of `driver.txt` two seals must share to be compared: the route and the size."
_route(lines) = [l for l in lines if startswith(l, "# driver:") || startswith(l, "# size:")]

function _write_driver(out, J, root, size, fps)
    commit = try
        readchomp(pipeline(`git -C $root rev-parse --short HEAD`; stderr = devnull))
    catch
        "unknown"
    end
    lines = [J.driver_header(J.gpu_info()), "# julia: $VERSION, $(Threads.nthreads()) thread(s)", "# git: $commit",
             "# size: $size @ $fps fps"]
    path = joinpath(out, "driver.txt")
    isfile(path) && _route(readlines(path)) != _route(lines) &&
        error("$out holds the seal of another route or size: $(join(_route(readlines(path)), ", "))")
    write(path, join(lines, '\n') * "\n")
    return nothing
end

function seal(args)
    J = _janim()
    root = pkgdir(J)
    out = mkpath(abspath(args[1]))
    only = _options(args, "--only")
    size, fps = _option(args, "--size", "640x360"), parse(Int, _option(args, "--fps", "10"))
    resolution = Tuple(parse.(Int, split(size, 'x')))
    _write_driver(out, J, root, size, fps)
    open(joinpath(out, "summary.tsv"), "a") do summary
        say(line) = (println(summary, line); flush(summary); println(line); flush(stdout))
        for rel in example_files(root)
            isempty(only) || any(s -> occursin(s, rel), only) || continue
            scenes = try
                _scenes(joinpath(root, "examples", rel))
            catch err
                say("$rel\t-\tERR $(_first_line(err))")
                continue
            end
            for (name, construct) in scenes
                tsv = joinpath(out, replace(chopsuffix(rel, ".jl"), '/' => "__") * "__$name.tsv")
                rm(tsv; force = true)                       # a scene that fails leaves no old hashes behind
                started = time()
                status = try
                    hashes = of_scene(construct; fps, resolution)
                    write(tsv, join("$(k - 1)\t$h\n" for (k, h) in enumerate(hashes)))
                    "$(length(hashes))\t$(round(time() - started; digits = 1))"
                catch err
                    "ERR $(_first_line(err))"
                end
                say("$rel\t$name\t$status")
                GC.gc()
            end
        end
    end
    return nothing
end

"""
The scenes of a seal, as name => hashes. `by_file` names them by the path of
their file and their place in it, for the seal of the other library, where a
scene is a class and not a function.
"""
function _read_seal(dir, only; by_file::Bool)
    wanted(f) = endswith(f, ".tsv") && f != "summary.tsv" &&
                (isempty(only) || any(s -> occursin(replace(s, '/' => "__"), f), only))
    scenes, seen = Dict{String,Vector{String}}(), Dict{String,Int}()
    for f in sort!(filter(wanted, readdir(dir)))
        name = chopsuffix(f, ".tsv")
        if by_file
            file = first(rsplit(name, "__"; limit = 2))
            seen[file] = get(seen, file, 0) + 1
            name = seen[file] == 1 ? file : "$file#$(seen[file])"
        end
        scenes[name] = [last(split(line, '\t')) for line in eachline(joinpath(dir, f))]
    end
    return scenes
end

"""
Compare two seals, scene by scene, and return the exit code: 0 when every
frame of every scene is the same, 1 when something differs or is on one side
only, 2 when the two are not comparable (another route, another size).
"""
function compare(args; io::IO = stdout)
    before, after = args[1], args[2]
    only = _options(args, "--only")
    routes = map((before, after)) do dir
        path = joinpath(dir, "driver.txt")
        isfile(path) ? _route(readlines(path)) : String[]
    end
    if !isempty(routes[1]) && !isempty(routes[2]) && routes[1] != routes[2]
        println(io, "REFUSED  ", join(routes[1], ", "), "  against  ", join(routes[2], ", "))
        return 2
    end
    a, b = _read_seal(before, only; by_file = false), _read_seal(after, only; by_file = false)
    if isdisjoint(keys(a), keys(b))
        a, b = _read_seal(before, only; by_file = true), _read_seal(after, only; by_file = true)
    end
    same = differ = lone = frames = 0
    for name in sort!(collect(union(keys(a), keys(b))))
        if !(haskey(a, name) && haskey(b, name))
            println(io, "MISSING  ", name, "  (only in ", haskey(a, name) ? "before" : "after", ")")
            lone += 1
            continue
        end
        x, y = a[name], b[name]
        n = max(length(x), length(y))
        frames += n
        wrong = [k - 1 for k in 1:n if get(x, k, "") != get(y, k, "")]
        if isempty(wrong) && n > 0
            println(io, "SAME     ", name, "  ", n)
            same += 1
        else
            println(io, "DIFFER   ", name, "  ", length(wrong), "/", n, isempty(wrong) ? "" : " (first frame $(wrong[1]))")
            differ += 1
        end
    end
    println(io, "same ", same, "  differ ", differ, "  missing ", lone, "  total ", same + differ + lone,
            "  frames ", frames)
    return differ == 0 && lone == 0 && same > 0 ? 0 : 1
end

function main(args)
    command = isempty(args) ? "" : args[1]
    if command == "seal" && length(args) >= 2
        _janim()
        Base.invokelatest(seal, args[2:end])
        return 0
    elseif command == "compare" && length(args) >= 3
        return compare(args[2:end])
    end
    println("usage: frame_hashes.jl seal OUT_DIR [--only SUBSTR]... [--size WxH] [--fps N]\n",
            "       frame_hashes.jl compare BEFORE_DIR AFTER_DIR [--only SUBSTR]...")
    return 1
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    exit(FrameHashes.main(ARGS))
end
