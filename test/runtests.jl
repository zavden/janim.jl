using Janim
using Test

struct ShiftByOneTile
    linear::Bool
end

function Janim._apply_effect!(cg::Janim.GPUCompositor, rv::Janim.GPURenderVM, ef::ShiftByOneTile, src::Int)
    Janim._quad!(cg, rv, :test_repeat_uv, Janim._scratch(cg, src); a=src, linear=ef.linear)
end

@testset "Compositor edge sampling" begin
    cam = Camera(width=256, height=144)
    rv = Janim.setup_render_vm(cam.width, cam.height)
    cg = Janim.setup_compositor(cam.width, cam.height)
    alpha(layer) = Janim.read_layer_rgba(cg, rv, nothing, layer; cam)[4, :, :]
    try
        @testset "Blur crossing axis $axis, side $side" for axis in 1:2, side in (-1, 1)
            tile = Rectangle(width=2, height=2)
            set_fill!(tile; color="#FFFFFF", opacity=1)
            set_stroke!(tile; width=0)
            pos = axis == 1 ? Point3f(side * cam.frame_width / 2, 0, 0) : Point3f(0, side * cam.frame_height / 2, 0)
            move_to!(tile, pos)
            source = alpha(Layer(tile))
            for effect in (DirectionalBlur(.25, (axis - 1) * pi / 2), Blur(.25), Bloom(sigma=.12))
                result = alpha(Layer(tile; effects=[effect]))
                strip = axis == 1 ? result : transpose(result)
                half = size(strip, 1) ÷ 2
                opposite = side < 0 ? strip[half+1:end, :] : strip[1:half, :]
                @test all(iszero, opposite)
                @test strip[side < 0 ? 1 : end, size(strip, 2) ÷ 2] >= 254
                @test any((source .== 0) .& (result .> 0))
            end
        end

        @testset "Registered shader repeats" begin
            effect_shader!(:test_repeat_uv, """
                @fragment fn fs_test_repeat_uv(in: QuadOut) -> @location(0) vec4<f32> {
                    return sample_a(in.uv + vec2<f32>(1.0, -1.0));
                }
                """)
            tile = Rectangle(width=2, height=2)
            set_fill!(tile; color="#FFFFFF", opacity=1)
            set_stroke!(tile; width=0)
            source = alpha(Layer(tile))
            @test extrema(source) == (0, 255)
            for linear in (false, true)
                result = alpha(Layer(tile; effects=[ShiftByOneTile(linear)]))
                @test maximum(abs.(Int.(result) .- Int.(source))) <= 1
            end
        end
    finally
        Janim.close_compositor!(cg)
        Janim.close_render_vm!(rv)
    end
end

include("test_partial_tips.jl")
include("test_unboxed.jl")
include("test_grow_arrow.jl")
include("test_brace.jl")
include("test_line_negative_arc_buff.jl")
include("test_dashed_by_length.jl")
include("test_stroke_end_handle.jl")
include("test_wiggle.jl")
include("test_code.jl")
include("test_first_frame.jl")
include("test_text_span.jl")
include("test_composed_animations.jl")
include("test_time_span.jl")
include("test_composed_mobjects.jl")
include("test_poles_and_hulls.jl")
include("test_reductions.jl")
include("test_scene_names.jl")
include("test_scene_round.jl")
include("test_mobject_round.jl")
include("test_tracks.jl")
include("test_render_round.jl")
include("test_expansion.jl")
include("test_draw_cache.jl")
include("test_segments.jl")
include("test_frame_hashes.jl")
include("test_video_colour.jl")
