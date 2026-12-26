import os
import subprocess

FFMPEG = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffmpeg.exe"
FFPROBE = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffprobe.exe"

ROOT = r"d:\UIT\NamBonUIT\primalps1"
SCRATCH = r"C:\Users\HP\.gemini\antigravity\brain\c99350e9-1f6c-42f7-9202-cf5626d4b240\scratch"
PLATE_MP4 = os.path.join(SCRATCH, "_story_title_plate.mp4")
BOT_S16_AVI = os.path.join(SCRATCH, "bot_scenes_1_6.avi")
BOT_S7_AVI = os.path.join(SCRATCH, "bot_s7.avi")
AUDIO_DIR = os.path.join(ROOT, "demo_godot", "assets", "audio")

# IMPORTANT: New v2 output file — NEVER overwrites primal_slacker_trailer.mp4!
OUT_MP4 = os.path.join(ROOT, "renders", "primal_slacker_trailer_v2.mp4")
WORK_DIR = os.path.join(SCRATCH, "trailer_v2_build")

VF_CLEAN = "scale=1280:720:flags=lanczos,fps=30,format=yuv420p,setsar=1"
VF_GAMEPLAY = "scale=1280:720:flags=lanczos,eq=contrast=1.03:saturation=1.05,fps=30,format=yuv420p,setsar=1"

STORY_DUR = 17.95
TITLE_START = 42.40
TITLE_DUR = 3.68

# Curated 100% live Auto-Player Bot clips: (source_avi, start_sec, dur_sec, label)
BOT_CLIPS = [
    (BOT_S16_AVI,  0.00, 1.50, "b1_cave_takedown"),      # Real F TAKEDOWN cave guard + crimson burst
    (BOT_S16_AVI,  4.25, 3.20, "b2_goat_spear_skin"),    # Real aimed Spear Kill + Knife Skinning
    (BOT_S16_AVI,  9.10, 3.90, "b3_saber_bear_clash"),   # Live Sabertooth vs Grizzly Bear riverside + 2 Spears
    (BOT_S16_AVI, 14.10, 4.00, "b4_night_torch_raid"),   # Blazing Fire Torch night raid + torch bash + spear kill
    (BOT_S16_AVI, 20.70, 2.25, "b5_ice_cave_sprint"),    # Sprint into towering Glacial Ice Cave Citadel arch
    (BOT_S16_AVI, 23.10, 4.90, "b6_boss_kravn_duel"),    # Heavy Juggernauts + Boss Kravn 1200 HP corridor duel
    (BOT_S7_AVI,   0.00, 3.05, "b7_mammoth_you_died"),   # Point-blank Spear vs Elder Mammoth -> Trampled -> YOU DIED
]


def run(cmd, desc):
    print(f"[RUN] {desc}")
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        print(res.stderr[-2500:])
        raise RuntimeError(f"Failed ({res.returncode}): {desc}")
    return res


def probe_dur(path):
    res = subprocess.run([
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        path
    ], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    return float(res.stdout.strip())


def main():
    os.makedirs(WORK_DIR, exist_ok=True)
    seg_files = []
    timeline = {}
    t_cursor = 0.0

    # 1. Story Hook (0.00 - 17.95s) with its original audio intact
    p1 = os.path.join(WORK_DIR, "00_story.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-ss", "0.00", "-t", f"{STORY_DUR:.3f}", "-i", PLATE_MP4,
        "-vf", VF_CLEAN,
        "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo",
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        p1
    ], "Extract Story Hook (0.00-17.95s)")
    d_p1 = probe_dur(p1)
    seg_files.append(p1)
    timeline["story"] = (t_cursor, d_p1)
    t_cursor += d_p1

    # 2. Bot-Played Real Gameplay Clips (video + authentic native Godot stereo SFX!)
    for idx, (src, ss, dur, label) in enumerate(BOT_CLIPS, start=1):
        out_c = os.path.join(WORK_DIR, f"{idx:02d}_{label}.mp4")
        run([
            FFMPEG, "-y", "-v", "warning",
            "-ss", f"{ss:.3f}", "-t", f"{dur:.3f}", "-i", src,
            "-vf", VF_GAMEPLAY,
            # Keep native Godot stereo gameplay SFX crisp & balanced, slight fade on edges to avoid clicks
            "-af", f"aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.18,afade=t=in:st=0:d=0.04,afade=t=out:st={max(0.05, dur-0.04):.3f}:d=0.04",
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
            out_c
        ], f"Extract bot clip {label} ({ss:.2f}s +{dur:.2f}s)")
        d_c = probe_dur(out_c)
        seg_files.append(out_c)
        timeline[label] = (t_cursor, d_c)
        t_cursor += d_c

    # 3. Finale Title Card (42.40 - 46.08s) with original audio intact
    p3 = os.path.join(WORK_DIR, "99_title.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-ss", f"{TITLE_START:.3f}", "-t", f"{TITLE_DUR:.3f}", "-i", PLATE_MP4,
        "-vf", VF_CLEAN,
        "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.08",
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        p3
    ], "Extract Title Card (42.40-46.08s)")
    d_p3 = probe_dur(p3)
    seg_files.append(p3)
    timeline["title"] = (t_cursor, d_p3)
    total_dur = t_cursor + d_p3

    print("\n=== V2 TIMELINE MAP ===")
    for k, (st, d) in timeline.items():
        print(f"  {k:22s}: {st:6.2f}s -> {st+d:6.2f}s (dur {d:.2f}s)")
    print(f"  TOTAL DURATION        : {total_dur:.2f}s\n")

    # Concat all clips (preserving native video + native Godot SFX track cleanly!)
    concat_txt = os.path.join(WORK_DIR, "concat_v2.txt")
    with open(concat_txt, "w", encoding="utf-8") as f:
        for sf in seg_files:
            f.write(f"file '{sf.replace(chr(92), '/')}'\n")

    master_base = os.path.join(WORK_DIR, "master_v2_base.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-f", "concat", "-safe", "0", "-i", concat_txt,
        "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p", "-r", "30",
        "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
        master_base
    ], "Concat master v2 video + native audio")

    # Layer driving tribal war drums (mus_combat -> mus_boss_ull) + comic impact slam on YOU DIED!
    t_b1 = timeline["b1_cave_takedown"][0]
    t_b5 = timeline["b5_ice_cave_sprint"][0]
    t_b7 = timeline["b7_mammoth_you_died"][0]
    # Exact frame Elder Mammoth tramples & YOU DIED flashes in b7: +1.70s after b7 start!
    t_died = t_b7 + 1.70

    def a(rel):
        return os.path.join(AUDIO_DIR, rel)

    mus_combat = a("music/mus_combat.ogg")
    mus_boss = a("music/mus_boss_ull.ogg")
    sfx_slam = a("enemies/udam_club_smash.wav")
    sfx_mammoth = a("wildlife/mammoth_trumpet.wav")

    d_combat = (t_b5 + 0.85) - t_b1
    d_boss = t_died - t_b5

    fc = ";".join([
        # [0:a] Native Story + Native Godot Gameplay Audio + Native Title Audio
        "[0:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.00[base]",
        # [1:a] Driving tribal combat drums during B1..B4
        f"[1:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=0:{d_combat:.3f},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.12,afade=t=out:st={d_combat-0.75:.3f}:d=0.75,volume=0.86,adelay={int(t_b1*1000)}|{int(t_b1*1000)}[m1]",
        # [2:a] Epic Boss Kravn war drums during B5..B7 -> DEAD CUT RIGHT AT YOU DIED!
        f"[2:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=2.0:{d_boss:.3f},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.50,afade=t=out:st={max(0.05, d_boss-0.06):.3f}:d=0.06,volume=0.96,adelay={int(t_b5*1000)}|{int(t_b5*1000)}[m2]",
        # [3:a] Extra bassy crunch slam right on Mammoth Trample / YOU DIED!
        f"[3:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=0:1.2,asetpts=PTS-STARTPTS,volume=1.15,adelay={int((t_died-0.12)*1000)}|{int((t_died-0.12)*1000)}[slam]",
        # [4:a] Mammoth trumpet right as spear hits Elder Mammoth!
        f"[4:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=0:1.4,asetpts=PTS-STARTPTS,volume=0.92,adelay={int((t_b7+0.85)*1000)}|{int((t_b7+0.85)*1000)}[trump]",
        # Mix cleanly without clipping
        f"[base][m1][m2][slam][trump]amix=inputs=5:duration=longest:dropout_transition=0:normalize=0,atrim=0:{total_dur:.3f},alimiter=limit=0.95:attack=5:release=50[aout]"
    ])

    run([
        FFMPEG, "-y", "-v", "warning",
        "-i", master_base,
        "-i", mus_combat,
        "-i", mus_boss,
        "-i", sfx_slam,
        "-i", sfx_mammoth,
        "-filter_complex", fc,
        "-map", "0:v", "-map", "[aout]",
        "-c:v", "copy",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-movflags", "+faststart",
        "-shortest",
        OUT_MP4
    ], "Mix final primal_slacker_trailer_v2.mp4")

    probe = run([
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration,size:stream=codec_type,codec_name,width,height,r_frame_rate,sample_rate,channels",
        "-of", "default=noprint_wrappers=1",
        OUT_MP4
    ], "Probe primal_slacker_trailer_v2.mp4")
    print("=== FINAL V2 TRAILER PROBE ===")
    print(probe.stdout)


if __name__ == "__main__":
    main()
