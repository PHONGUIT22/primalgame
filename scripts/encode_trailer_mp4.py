import bpy
import os
import sys

# ==============================================================================
# PRIMAL KARGOR — BLENDER 5.2 VSE H.264 + AAC MP4 ENCODER
# Converts Godot Movie Maker raw MJPEG+PCM AVI -> compact 1280x720 30fps MP4
# ==============================================================================

BASE_DIR = r"D:\UIT\NamBonUIT\primalps1"
RAW_AVI = os.path.join(BASE_DIR, "renders", "_raw_trailer.avi")
OUT_MP4 = os.path.join(BASE_DIR, "renders", "primal_slacker_trailer.mp4")


def main():
    if not os.path.exists(RAW_AVI):
        print("ERROR: Raw trailer AVI not found:", RAW_AVI)
        sys.exit(1)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.render.fps_base = 1.0
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.use_sequencer = True

    # Ensure clean sRGB color management (no double tone-mapping on pre-rendered Godot video!)
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'

    sed = scene.sequence_editor_create()
    strips = getattr(sed, "strips", None)
    if strips is None:
        strips = sed.sequences

    # Load video track + embedded stereo PCM audio track from Godot's MJPEG AVI
    vid = strips.new_movie(name="TrailerVideo", filepath=RAW_AVI, channel=2, frame_start=1)
    aud = None
    try:
        aud = strips.new_sound(name="TrailerAudio", filepath=RAW_AVI, channel=1, frame_start=1)
        aud.volume = 1.0
    except Exception as ex:
        print("WARN: Could not attach embedded audio stream:", ex)

    # Also check fallback standalone WAV if Godot emitted one
    raw_wav = os.path.splitext(RAW_AVI)[0] + ".wav"
    if aud is None and os.path.exists(raw_wav):
        aud = strips.new_sound(name="TrailerAudioWav", filepath=raw_wav, channel=1, frame_start=1)
        aud.volume = 1.0

    dur = max(1, int(vid.frame_final_duration))
    scene.frame_start = 1
    scene.frame_end = dur
    print(f"Loaded AVI: frames={dur} ({dur/30.0:.2f}s), has_audio={aud is not None}")

    # Configure H.264 + AAC MPEG-4 output (handle Blender 5.2 media_type if present)
    img_s = scene.render.image_settings
    if hasattr(img_s, "media_type"):
        img_s.media_type = 'VIDEO'
    img_s.file_format = 'FFMPEG'

    ff = scene.render.ffmpeg
    ff.format = 'MPEG4'
    ff.codec = 'H264'
    ff.constant_rate_factor = 'HIGH'
    ff.ffmpeg_preset = 'GOOD'
    ff.gopsize = 15
    ff.audio_codec = 'AAC'
    ff.audio_bitrate = 192
    ff.audio_channels = 'STEREO'
    ff.audio_mixrate = 48000

    os.makedirs(os.path.dirname(OUT_MP4), exist_ok=True)
    if os.path.exists(OUT_MP4):
        os.remove(OUT_MP4)
    scene.render.filepath = OUT_MP4
    scene.render.use_file_extension = False

    print("Encoding H.264/AAC MP4 ->", OUT_MP4)
    bpy.ops.render.render(animation=True)

    if os.path.exists(OUT_MP4):
        sz_mb = os.path.getsize(OUT_MP4) / (1024.0 * 1024.0)
        print(f"SUCCESS: Exported {OUT_MP4} ({sz_mb:.2f} MB)")
    else:
        print("ERROR: Output MP4 missing after render!")
        sys.exit(2)


if __name__ == "__main__":
    main()
