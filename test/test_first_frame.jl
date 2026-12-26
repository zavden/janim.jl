# What a new process pays before its first frame is compiling: 300 methods and
# 9 seconds for a scene with a formula, a text and a circle, when everything
# that takes a mobject, a set of animations or the user's `construct` was
# compiled once per shape, per combination and per scene. Now what runs once per
# animation says `@nospecialize`, what runs per frame is compiled for the
# engine's shapes when the package is, and so is what most scenes play first
# (src/Janim.jl, at the end).
#
# How long it takes depends on the machine; how much is left to compile does
# not. So a process of its own draws a frame with Julia listing every method it
# compiles (`--trace-compile`), and the list is counted. The image is also
# searched for what must not travel in it: the faces the workload opened are
# pointers of the process that made it, and the next one would crash on them.
#
# It draws in that process and in this one (320×180): a GPU, or
# `JANIM_HEADLESS=1`. Run it alone with `julia --project test/test_first_frame.jl`.

using Janim
using Test

const _FF_SCENE = raw"""
using Janim
stores = (:_FONT_CACHE, :_TEX_SVG_MEMO, :_TPL_CAL, :_SAVED_STATES, :_TARGETS, :_CHECKPOINTS, :_USER_WGSL, :_WGPU_SHARED_RVS)
println("carried ", join((s for s in stores if !isempty(getfield(Janim, s))), ","))
println("open ", Janim._SHARED_GPU[] !== nothing || Janim._WGPU_READY[] || Janim._VIDEO_READY[])

function construct(scene)
    formula = Tex(raw"\int_0^1 x^2\,dx = \frac{1}{3}")
    label = shift!(TextMobject("first frame"; size = 0.4), 2 * DOWN)
    ring = shift!(Circle(; color = BLUE), 2 * UP)
    play!(scene, Write(formula), FadeIn(label; shift = UP), ShowCreation(ring); run_time = 0.4)
    play!(scene, animate(formula, (scale!, 1.3)), FadeOut(label), Transform(ring, Star()); run_time = 0.4)
    wait!(scene, 0.2)
end
first_frame() = render_frame(construct, 0.6; fps = 10, resolution = (320, 180))
"""

"The scene's file, and what a new process says and compiles when it draws it."
function _ff_run(folder)
    scene, script, trace = joinpath.(folder, ("scene.jl", "script.jl", "trace.txt"))
    write(scene, _FF_SCENE)
    write(script, "include($(repr(scene)))\nprintln(\"frame \", bytes2hex(Janim.sha256(vec(first_frame()))))\n")
    command = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) --trace-compile=$trace $script`
    said = Dict{String,String}()
    for line in eachline(command)
        occursin(' ', line) || continue
        key, value = split(line, ' '; limit = 2)
        said[key] = value
    end
    return scene, said, filter(startswith("precompile("), readlines(trace))
end

@testset "The first frame of a new process" begin
    mktempdir() do folder
        scene, said, compiled = _ff_run(folder)

        @testset "little is left to compile" begin
            println("    ", length(compiled), " methods compiled before the first frame")
            @test length(compiled) < 180
            # and nothing that every shape or every animation goes through
            shared = ("play!", "begin!", "become!", "align_points!", "align_data!",
                      "get_family", "get_bounding_box", "has_updaters", "_add_children!", "_families", "_describe",
                      "_sync_mirror!", "_stage_member!", "_expand!", "_draw_family", "active_fill_gradient", "render_frame")
            again = [line for line in compiled for name in shared
                     if occursin("typeof(Janim.$name)", line) && (name in ("play!", "render_frame") || occursin("VMobject{:", line))]
            @test again == String[]
        end

        @testset "the doors are compiled once, whatever goes through them" begin
            for stage in (Scene, Timeline)
                @test which(play!, (stage, Vararg{Animation})).nospecializeinfer
                @test which(add!, (stage, Vararg{Mobject})).nospecializeinfer
                @test which(remove!, (stage, Vararg{Mobject})).nospecializeinfer
            end
            @test which(AnimationGroup, (Vararg{Animation},)).nospecializeinfer
            @test which(VGroup, (Vararg{Mobject},)).nospecializeinfer
            for (door, args) in ((render_frame, (Function, Float64)), (animation_map, (Function,)), (Scene, (Function,)))
                @test which(door, args).nospecialize & 1 == 1             # its first argument, the user's `construct`
            end
        end

        @testset "the image carries nothing of the process that made it" begin
            @test said["carried"] == ""
            @test said["open"] == "false"
        end

        @testset "and the frame is the one this process draws" begin
            world = Module(:FirstFrame)
            Core.eval(world, :(using Janim; println(::Any...) = nothing))
            Base.include(world, scene)
            image = Base.invokelatest(Base.invokelatest(getfield, world, :first_frame))
            @test any(!iszero, image)
            @test said["frame"] == bytes2hex(Janim.sha256(vec(image)))
        end
    end
end
