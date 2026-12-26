# A part of a video is the same frames as the whole. `render_segment` runs the
# scene and draws only its frames, `render_parallel` gives each process a
# segment and joins them, and both lean on one property: the same code gives
# the same frames, whichever of them are drawn, in whichever process, with any
# number of threads. Compared hash by hash, on the bytes the encoder gets
# (`FrameHashes`, test/frame_hashes.jl): the mp4s are not compared, x264 is not
# ours.
#
# The scenes are test/segment_scenes.jl's, and draw (256×144): a GPU, or
# `JANIM_HEADLESS=1`. The farm's two workers are processes that compile the
# renderer again: half a minute. Run them alone with
# `julia --project test/test_segments.jl`.

using Janim
using Test

isdefined(@__MODULE__, :FrameHashes) || include("frame_hashes.jl")

module SegmentScenes
include("segment_scenes.jl")
end

const _SG = (fps = 10, resolution = (256, 144))
const _SG_FILE = joinpath(@__DIR__, "segment_scenes.jl")

"The hashes of a segment, drawn in this process."
_sg_segment(construct, frames) = mktempdir() do folder
    FrameHashes.tapped(() -> render_segment(construct, joinpath(folder, "x.mp4"); frames, _SG..., encoder_threads = 1))
end

"Frames in a video file, by decoding it."
_sg_count(path) = parse(Int, readchomp(`$(Janim.FFMPEG_jll.ffprobe()) -v error -count_frames -select_streams v:0
                                        -show_entries stream=nb_read_frames -of csv=p=0 $path`))

@testset "A segment is the same frames as the whole" begin
    for (name, construct, total) in (("a scene", SegmentScenes.construct, 45),
                                     ("a composition", SegmentScenes.construct_layers, 25))
        @testset "$name" begin
            whole = FrameHashes.of_scene(construct; _SG...)
            @test length(whole) == total
            @test length(unique(whole)) == total             # every frame shows something new
            @test FrameHashes.of_scene(construct; _SG...) == whole
            for frames in (1:1, 1:9, 7:20, total-4:total)
                @test _sg_segment(construct, frames) == whole[frames]
            end
        end
    end

    @testset "the farm" begin
        # The workers write the hashes themselves, and run with another number
        # of threads than this process.
        whole = FrameHashes.of_scene(SegmentScenes.construct; _SG...)
        mktempdir() do folder
            out = joinpath(folder, "farm.mp4")
            withenv("JANIM_TEST_FRAMES" => folder) do
                render_parallel(_SG_FILE, out; n = 2, frames_total = length(whole), _SG...,
                                threads_per_process = Threads.nthreads() == 1 ? 4 : 1)
            end
            rows = [split(line, '\t') for start in (1, 23) for line in eachline(joinpath(folder, "segment_$start.tsv"))]
            @test parse.(Int, first.(rows)) == eachindex(whole)
            @test last.(rows) == whole
            @test _sg_count(out) == length(whole)
        end
    end
end
