# No boxed variable in what runs every frame, or once per point. A variable
# that is reassigned AND captured by a closure (an `ntuple`, a comprehension, a
# do-block) is kept by Julia in a `Core.Box`, which has no type: what touches it
# is dispatched at run time and allocates. Nothing fails and the numbers are the
# same, so it takes a look at the lowered code to see one. Seventeen methods of
# the engine had some; `ode_solution_points` ran 80 times slower for it.
#
# The rule is kept over the files a frame runs through (src/backend, src/core);
# the numbers of the flow integrator are Janim.py's, bit by bit (test/data/flow.tsv,
# written by test/data/flow.py). No GPU. Run it alone with
# `julia --project test/test_unboxed.jl`.

using Janim
using Test

_ub_is_box(x) = x isa Expr && ((x.head === :call && x.args[1] == GlobalRef(Core, :Box)) || any(_ub_is_box, x.args))

"The methods defined in `mod`, closures' own included (a closure is a type with a compiler's name)."
function _ub_methods(mod::Module)
    found = Set{Method}()
    for name in names(mod; all = true)
        isdefined(mod, name) || continue
        f = getfield(mod, name)
        f isa Function || f isa Type || continue
        union!(found, methods(f))
        f isa Type && f <: Function && for match in Base._methods_by_ftype(Tuple{f,Vararg}, -1, Base.get_world_counter())
            push!(found, match.method)
        end
    end
    return [m for m in found if m.module === mod && isdefined(m, :source)]
end

"The methods whose code makes a box, as `file under src/ · name`."
_ub_boxed(mod::Module) = sort!(unique("$(relpath(string(m.file), joinpath(pkgdir(Janim), "src"))) · $(m.name)"
                                      for m in _ub_methods(mod) if any(_ub_is_box, Base.uncompressed_ast(m).code)))

# What the test must find: a box in a function and one in a closure of it, and none in the same code written with a `let`.
module _UBSpecimen
sum_boxed(n) = (s = 0.0; for k in 1:n; s += sum(ntuple(i -> s + i, 3)); end; s)
nested_boxed(v) = map(v) do x; t = x; t += 1; ntuple(i -> t + i, 2); end
sum_free(n) = (s = 0.0; for k in 1:n; s += let s = s; sum(ntuple(i -> s + i, 3)); end; end; s)
end

_ub_swirl(s) = (-s[2], s[1] - 0.1 * s[1] * s[1])
_ub_lorenz(s) = (10 * (s[2] - s[1]), s[1] * (28 - s[3]) - s[2], s[1] * s[2] - 8 / 3 * s[3])

"Janim.py's numbers, by name."
_ub_reference() = Dict(first(row) => parse.(Float64, row[2:end])
                       for row in split.(readlines(joinpath(@__DIR__, "data", "flow.tsv")), '\t'))

@testset "No box in what runs every frame" begin
    @testset "a box is seen" begin
        found = [m.name for m in _ub_methods(_UBSpecimen) if any(_ub_is_box, Base.uncompressed_ast(m).code)]
        @test :sum_boxed in found
        @test :sum_free ∉ found
        @test length(found) == 2                                 # …and the closure inside `nested_boxed`
    end

    @testset "none in src/backend nor in src/core" begin
        boxed = filter(s -> startswith(s, "backend") || startswith(s, "core"), _ub_boxed(Janim))
        # an SVG's paint is read once, when the file is
        @test setdiff(boxed, ["core/svg.jl · _svg_paint"]) == String[]
    end

    @testset "the flow is integrated without garbage" begin
        flow(f, s0) = (ode_solution_points(f, s0, 3.0; dt = 0.01); @allocated ode_solution_points(f, s0, 3.0; dt = 0.01))
        @test flow(_ub_swirl, (0.1, 0.2)) < 2 * 300 * sizeof(NTuple{2,Float64})        # little more than its 300 states
        @test flow(_ub_lorenz, (0.1, 0.2, 20.0)) < 2 * 300 * sizeof(NTuple{3,Float64})
    end

    @testset "with Janim.py's numbers" begin
        reference = _ub_reference()
        for k in 0:3
            states = ode_solution_points(_ub_swirl, (0.3k, 0.1 + 0.2k), 3.0; dt = 0.01)
            @test [states[2]..., states[151]..., states[end]...] == reference["swirl_$k"]
            states = ode_solution_points(_ub_lorenz, (0.5k, 1.0, 20.0 + k), 2.0; dt = 0.01)
            @test [states[2]..., states[101]..., states[end]...] == reference["lorenz_$k"]
        end
        lines = StreamLines(_ub_swirl, Axes((-3, 3, 1), (-2, 2, 1)); density = 1.0, dt = 0.2).group.submobjects
        for k in (0, 17, 34)
            @test [Float64(x) for p in lines[k+1].points for x in p] == reference["stream_$k"]
        end
    end
end
