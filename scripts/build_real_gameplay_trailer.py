import os
import subprocess
import sys

FFMPEG = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffmpeg.exe"
FFPROBE = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffprobe.exe"

ROOT = r"d:\UIT\NamBonUIT\primalps1"
GAMEPLAY_WEBM = os.path.join(ROOT, "renders", "gameplay.webm")
PLATE_MP4 = r"C:\Users\HP\.gemini\antigravity\brain\c99350e9-1f6c-42f7-9202-cf5626d4b240\scratch\_story_title_plate.mp4"
AUDIO_DIR = os.path.join(ROOT, "demo_godot", "assets", "audio")
OUT_MP4 = os.path.join(ROOT, "renders", "primal_slacker_trailer.mp4")
WORK_DIR = r"C:\Users\HP\.gemini\antigravity\brain\c99350e9-1f6c-42f7-9202-cf5626d4b240\scratch\trailer_build"

# Exact active borderless 16:9 Godot viewport inside 1920x1020 recording:
# Removes top Windows title bar (y=0..29) and left/right black pillarboxes (x=0..78, x=1839..1919).
GP_VF = "crop=1760:990:79:30,scale=1280:720:flags=lanczos,eq=contrast=1.04:saturation=1.06,fps=30,format=yuv420p,setsar=1"
PLATE_VF = "scale=1280:720:flags=lanczos,fps=30,format=yuv420p,setsar=1"

# Curated authentic gameplay clips (start_sec, duration_sec, label)
GAMEPLAY_CLIPS = [
    (17.85,  2.15, "c1_cave_takedown"),      # Sneak up + F TAKEDOWN cave guard
    (124.50, 3.00, "c2_goat_hunt_skin"),     # Throw knife -> Headshot Mountain Goat -> Skin
    (154.70, 2.50, "c3_daylight_krok"),      # Two Krok raiders charging -> Mid-air knife headshot
    (258.30, 2.30, "c4_night_bonfire"),      # Claim West Cliff Foothill -> Ignite bonfire
    (57.85,  2.00, "c5_ice_cave_approach"),  # Crest ridge straight toward towering Ice Cave Citadel arch
    (92.20,  3.15, "c6_boss_kravn_duel"),    # Boss Kravn 1200 HP charges -> spear throw + club smash
    (101.70, 2.25, "c7_juggernaut_horde"),   # Wall of bone-armored Heavy Juggernauts -> point-blank spear
    (281.80, 1.55, "c8_mammoth_herd"),       # Giant Mammoth family in misty pine forest
    (286.45, 4.70, "c9_mammoth_you_died"),   # Spear Headshot -170 HP -> Trampled -> YOU DIED (clean cut before PAUSED!)
]

STORY_DUR = 17.95
TITLE_START = 42.40
TITLE_DUR = 3.68


def probe_dur(path):
    res = subprocess.run([
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1",
        path
    ], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    return float(res.stdout.strip())


def run(cmd, desc):
    print(f"[RUN] {desc}")
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        print(res.stderr[-2500:])
        raise RuntimeError(f"Command failed ({res.returncode}): {desc}")
    return res


def main():
    os.makedirs(WORK_DIR, exist_ok=True)

    # Compute exact timeline positions of each clip
    seg_files = []
    timeline = {}
    t_cursor = 0.0

    # 1. Part 1: Story Hook video (0.00 - 17.95s)
    p1_vid = os.path.join(WORK_DIR, "00_story.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-ss", "0.00", "-t", f"{STORY_DUR:.3f}", "-i", PLATE_MP4,
        "-an", "-vf", PLATE_VF,
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
        p1_vid
    ], "Extract Story Hook video (0.00-17.95s)")
    seg_files.append(p1_vid)
    d_p1 = probe_dur(p1_vid)
    timeline["story"] = (t_cursor, d_p1)
    t_cursor += d_p1

    # 2. Part 2: Real Gameplay Montage clips
    for idx, (ss, dur, label) in enumerate(GAMEPLAY_CLIPS, start=1):
        out_clip = os.path.join(WORK_DIR, f"{idx:02d}_{label}.mp4")
        # Fast seek 4s before target, then accurate seek inside -i for VP9 frame accuracy!
        pre_ss = max(0.0, ss - 4.0)
        rem_ss = ss - pre_ss
        run([
            FFMPEG, "-y", "-v", "warning",
            "-ss", f"{pre_ss:.3f}", "-i", GAMEPLAY_WEBM,
            "-ss", f"{rem_ss:.3f}", "-t", f"{dur:.3f}",
            "-an", "-vf", GP_VF,
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
            out_clip
        ], f"Extract real gameplay clip {label} ({ss:.2f}s +{dur:.2f}s)")
        seg_files.append(out_clip)
        d_c = probe_dur(out_clip)
        timeline[label] = (t_cursor, d_c)
        t_cursor += d_c

    # 3. Part 3: Finale Title Card video (42.40 - 46.08s)
    p3_vid = os.path.join(WORK_DIR, "99_title.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-ss", f"{TITLE_START:.3f}", "-t", f"{TITLE_DUR:.3f}", "-i", PLATE_MP4,
        "-an", "-vf", PLATE_VF,
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
        p3_vid
    ], "Extract Title Card video (42.40-46.08s)")
    seg_files.append(p3_vid)
    d_p3 = probe_dur(p3_vid)
    timeline["title"] = (t_cursor, d_p3)
    total_dur = t_cursor + d_p3

    print("\n=== TIMELINE MAP ===")
    for k, (st, d) in timeline.items():
        print(f"  {k:22s}: {st:6.2f}s -> {st+d:6.2f}s (dur {d:.2f}s)")
    print(f"  TOTAL DURATION        : {total_dur:.2f}s\n")

    # Concat all video segments into seamless master video
    concat_txt = os.path.join(WORK_DIR, "concat.txt")
    with open(concat_txt, "w", encoding="utf-8") as f:
        for sf in seg_files:
            f.write(f"file '{sf.replace(chr(92), '/')}'\n")

    master_vid = os.path.join(WORK_DIR, "master_video.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-f", "concat", "-safe", "0", "-i", concat_txt,
        "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p",
        "-r", "30",
        master_vid
    ], "Concat master video")

    # 4. Build Master 48kHz Stereo Audio Mix
    # Inputs list: (path, filter_expr_builder)
    def a(rel):
        return os.path.join(AUDIO_DIR, rel)

    t_c1 = timeline["c1_cave_takedown"][0]
    t_c2 = timeline["c2_goat_hunt_skin"][0]
    t_c3 = timeline["c3_daylight_krok"][0]
    t_c4 = timeline["c4_night_bonfire"][0]
    t_c5 = timeline["c5_ice_cave_approach"][0]
    t_c6 = timeline["c6_boss_kravn_duel"][0]
    t_c7 = timeline["c7_juggernaut_horde"][0]
    t_c8 = timeline["c8_mammoth_herd"][0]
    t_c9 = timeline["c9_mammoth_you_died"][0]
    t_title = timeline["title"][0]

    # Moment of YOU DIED in c9: exact frame at +3.42s after c9 start!
    t_died = t_c9 + 3.42

    # Audio tracks: (file_path, start_trim, dur_trim, timeline_delay_sec, vol, fade_in, fade_out, extra_af)
    tracks = [
        # Original Story Hook audio (0 - d_p1)
        (PLATE_MP4, 0.0, d_p1, 0.0, 0.96, 0.0, 0.12, ""),
        # Original Title Card finale audio (42.40 - end)
        (PLATE_MP4, TITLE_START, d_p3, t_title, 1.05, 0.05, 0.15, ""),

        # Driving tribal war drums: mus_combat (C1 -> C5) — punchy & matches Story loudness!
        (a("music/mus_combat.ogg"), 0.0, (t_c5 + 0.9) - t_c1, t_c1, 0.98, 0.12, 0.70, ""),
        # Escalating Boss Kravn epic drums: mus_boss_ull (C5 -> hard cut right at YOU DIED!)
        (a("music/mus_boss_ull.ogg"), 2.0, t_died - t_c5, t_c5, 1.12, 0.55, 0.06, ""),

        # Subtle environment ambience beds
        (a("ambience/amb_campfire_loop.ogg"), 0.0, 2.20, t_c4 + 0.25, 0.52, 0.18, 0.30, ""),
        (a("ambience/amb_glacier_wind.ogg"), 0.0, (t_c8 - t_c5), t_c5, 0.42, 0.25, 0.35, ""),

        # C1 Cave Takedown SFX (stab hits around +1.30s)
        (a("combat/takedown_stab.wav"), 0.0, 1.5, t_c1 + 1.25, 1.20, 0.0, 0.05, ""),

        # C2 Goat Hunt Headshot & Skinning SFX
        (a("combat/throw_whoosh.wav"), 0.0, 0.8, t_c2 + 0.85, 1.05, 0.0, 0.0, ""),
        (a("combat/hit_headshot.wav"), 0.0, 1.0, t_c2 + 1.25, 1.18, 0.0, 0.0, ""),
        (a("wildlife/goat_bleat.wav"), 0.0, 1.2, t_c2 + 1.30, 0.90, 0.0, 0.1, ""),
        (a("combat/skinning_carve.wav"), 0.0, 1.0, t_c2 + 2.00, 0.98, 0.0, 0.1, ""),

        # C3 Daylight Krok Raiders Knife Fight SFX
        (a("enemies/udam_alert_call.wav"), 0.0, 1.2, t_c3 + 0.08, 0.85, 0.0, 0.1, ""),
        (a("combat/throw_whoosh.wav"), 0.0, 0.8, t_c3 + 1.25, 1.05, 0.0, 0.0, ""),
        (a("combat/hit_headshot.wav"), 0.0, 1.0, t_c3 + 1.70, 1.20, 0.0, 0.0, ""),

        # C4 Night Outpost Bonfire Ignition SFX
        (a("ui/ui_campfire_light.wav"), 0.0, 2.2, t_c4 + 0.55, 1.15, 0.0, 0.1, ""),

        # C6 Boss Kravn 1200 HP Duel SFX
        (a("enemies/speak_chief.wav"), 0.0, 1.8, t_c6 + 0.12, 0.85, 0.05, 0.15, ""),
        (a("combat/throw_whoosh.wav"), 0.0, 0.8, t_c6 + 0.75, 1.05, 0.0, 0.0, ""),
        (a("enemies/udam_club_smash.wav"), 0.0, 1.4, t_c6 + 1.75, 1.15, 0.0, 0.1, ""),
        (a("player/player_hurt.wav"), 0.0, 1.0, t_c6 + 1.85, 0.95, 0.0, 0.05, ""),

        # C7 Heavy Juggernaut Horde Spear Throw SFX
        (a("combat/throw_whoosh.wav"), 0.0, 0.8, t_c7 + 0.90, 1.05, 0.0, 0.0, ""),
        (a("combat/hit_flesh.wav"), 0.0, 1.0, t_c7 + 1.25, 1.15, 0.0, 0.0, ""),

        # C8 Mammoth Herd Reveal Trumpet
        (a("wildlife/mammoth_trumpet.wav"), 0.0, 2.0, t_c8 + 0.10, 1.02, 0.05, 0.20, ""),

        # C9 Elder Mammoth Headshot -> Trampled -> YOU DIED Comedy Slam!
        (a("combat/throw_whoosh.wav"), 0.0, 0.8, t_c9 + 0.65, 1.05, 0.0, 0.0, ""),
        (a("combat/hit_headshot.wav"), 0.0, 1.0, t_c9 + 1.15, 1.22, 0.0, 0.0, ""),
        (a("wildlife/mammoth_trumpet.wav"), 0.0, 1.8, t_c9 + 1.45, 1.15, 0.0, 0.15, ""),
        (a("enemies/udam_club_smash.wav"), 0.0, 1.5, t_died - 0.15, 1.30, 0.0, 0.10, ""),
        (a("player/player_hurt.wav"), 0.0, 1.2, t_died - 0.08, 1.18, 0.0, 0.05, ""),
    ]

    cmd = [FFMPEG, "-y", "-v", "warning"]
    # Input 0 is master_video
    cmd += ["-i", master_vid]
    for path, ss, dur, delay, vol, fi, fo, extra in tracks:
        cmd += ["-i", path]

    fc_parts = []
    mix_labels = []
    for i, (path, ss, dur, delay, vol, fi, fo, extra) in enumerate(tracks, start=1):
        lbl = f"a{i}"
        delay_ms = int(round(delay * 1000.0))
        chain = [
            "aresample=48000",
            "aformat=sample_fmts=fltp:channel_layouts=stereo",
            f"atrim=start={ss:.3f}:duration={dur:.3f}",
            "asetpts=PTS-STARTPTS",
        ]
        if fi > 0.0:
            chain.append(f"afade=t=in:st=0:d={fi:.3f}")
        if fo > 0.0 and dur > fo:
            chain.append(f"afade=t=out:st={dur - fo:.3f}:d={fo:.3f}")
        if extra:
            chain.append(extra)
        chain.append(f"volume={vol:.3f}")
        if delay_ms > 0:
            chain.append(f"adelay={delay_ms}|{delay_ms}")
        fc_parts.append(f"[{i}:a]" + ",".join(chain) + f"[{lbl}]")
        mix_labels.append(f"[{lbl}]")

    fc_parts.append(
        "".join(mix_labels)
        + f"amix=inputs={len(tracks)}:duration=longest:dropout_transition=0:normalize=0,"
        + f"atrim=0:{total_dur:.3f},alimiter=limit=0.95:attack=5:release=50[aout]"
    )
    filter_complex = ";".join(fc_parts)

    cmd += [
        "-filter_complex", filter_complex,
        "-map", "0:v", "-map", "[aout]",
        "-c:v", "copy",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-movflags", "+faststart",
        "-shortest",
        OUT_MP4
    ]

    run(cmd, "Mix audio & mux final primal_slacker_trailer.mp4")

    # Probe final output
    probe = run([
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration,size:stream=codec_type,codec_name,width,height,r_frame_rate,sample_rate,channels",
        "-of", "default=noprint_wrappers=1",
        OUT_MP4
    ], "Probe final trailer")
    print("=== FINAL TRAILER PROBE ===")
    print(probe.stdout)


if __name__ == "__main__":
    main()
