import os
import subprocess
from concurrent.futures import ThreadPoolExecutor

FFMPEG = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffmpeg.exe"
FFPROBE = r"D:\ffmpeg\ffmpeg-8.1-full_build\bin\ffprobe.exe"

ROOT = r"d:\UIT\NamBonUIT\primalps1"
SCRATCH = r"C:\Users\HP\.gemini\antigravity\brain\c99350e9-1f6c-42f7-9202-cf5626d4b240\scratch"
PLATE_MP4 = os.path.join(SCRATCH, "_story_title_plate.mp4")
MY_GP_AVI = os.path.join(ROOT, "renders", "my_gameplay_20261226_122947.avi")
BOSS_WEBM = os.path.join(ROOT, "renders", "bossbattle.webm")
AUDIO_DIR = os.path.join(ROOT, "demo_godot", "assets", "audio")

# IMPORTANT: Trailer #3 (60 FPS smooth) — NEVER overwrites trailer v1 or v2!
OUT_MP4 = os.path.join(ROOT, "renders", "primal_slacker_trailer_v3.mp4")
WORK_DIR = os.path.join(SCRATCH, "trailer_v3_build_60fps")

TARGET_FPS = 60
# Optical-flow 60fps interpolation with scene-change detection (zero ghosting across camera cuts!)
MINTERP_60 = "minterpolate=fps=60:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1:scd=fdiff:scd_threshold=10"

VF_STORY_60 = f"scale=1280:720:flags=lanczos,{MINTERP_60},format=yuv420p,setsar=1"
VF_TITLE_60 = "scale=1280:720:flags=lanczos,fps=60,format=yuv420p,setsar=1"
VF_NATIVE_GP_60 = f"scale=1280:720:flags=lanczos,eq=contrast=1.03:saturation=1.05,{MINTERP_60},format=yuv420p,setsar=1"
# Exact borderless 16:9 crop for bossbattle.webm (1920x1020 -> 1760x990) + smooth 60fps motion!
VF_BOSS_WEBM_60 = f"crop=1760:990:80:30,scale=1280:720:flags=lanczos,eq=brightness=0.05:contrast=1.07:saturation=1.10,{MINTERP_60},format=yuv420p,setsar=1"
VF_MAMMOTH_60 = f"scale=1280:720:flags=lanczos,{MINTERP_60},format=yuv420p,setsar=1"

STORY_DUR = 17.95
TITLE_START = 42.40
TITLE_DUR = 3.68

# User's REAL combat highlights from my_gameplay_20261226_122947.avi (native stereo audio)
MY_FIGHT_CLIPS = [
    (  8.10, 2.05, "m1_cave_takedown"),      # Real cave exit -> F TAKEDOWN crimson stab
    ( 52.35, 4.25, "m2_village_ambush"),     # Burst from tall grass -> Village Takedown & Krok alarm brawl
    (108.05, 2.15, "m3_night_spear_snipe"),  # Night outpost spear throw at torch-lit Krok warrior
    (119.90, 5.75, "m4_night_campfire_4v1"), # Intense 4v1 Spear brawl vs torch-wielding Krok raiders
    ( 60.85, 1.65, "m5_ice_cave_sprint"),    # Sprint toward towering Glacial Ice Cave Citadel arch
]

# User's NEW Ice Cave Boss Battle from renders/bossbattle.webm (clean borderless 1v1 spear duel vs Kravn!)
NEW_BOSS_CLIPS = [
    ( 14.55, 5.40, "b6_boss_kravn_duel"),
]

# Pre-extracted borderless 1280x720 Mammoth climax clips
CACHED_MAMMOTH_DIR = os.path.join(SCRATCH, "trailer_build")
OLD_MAMMOTH_FILES = [
    (os.path.join(CACHED_MAMMOTH_DIR, "08_c8_mammoth_herd.mp4"),     "o8_mammoth_herd"),
    (os.path.join(CACHED_MAMMOTH_DIR, "09_c9_mammoth_you_died.mp4"), "o9_mammoth_you_died"),
]


def run(cmd, desc):
    print(f"[RUN] {desc}", flush=True)
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if res.returncode != 0:
        print(res.stderr[-2500:], flush=True)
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

    # Pre-convert VFR bossbattle.webm to seekable 60fps CFR first (preserves every frame above 30fps!)
    boss_cfr = os.path.join(WORK_DIR, "_bossbattle_cfr60.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-i", BOSS_WEBM,
        "-r", "60",
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p",
        boss_cfr
    ], "Convert bossbattle.webm to seekable 60fps CFR")

    # Build ordered list of independent 60fps clip jobs and execute in parallel across 4 CPU workers!
    jobs = []

    # 1. Story Hook (0.00 - 17.95s)
    p1 = os.path.join(WORK_DIR, "00_story.mp4")
    jobs.append(("story", p1, [
        FFMPEG, "-y", "-v", "warning",
        "-ss", "0.00", "-t", f"{STORY_DUR:.3f}", "-i", PLATE_MP4,
        "-vf", VF_STORY_60,
        "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo",
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        p1
    ], "60fps Story Hook (0.00-17.95s)"))

    # 2. User's REAL Combat Clips from my_gameplay_20261226_122947.avi
    idx = 1
    for ss, dur, label in MY_FIGHT_CLIPS:
        out_c = os.path.join(WORK_DIR, f"{idx:02d}_{label}.mp4")
        jobs.append((label, out_c, [
            FFMPEG, "-y", "-v", "warning",
            "-ss", f"{ss:.3f}", "-t", f"{dur:.3f}", "-i", MY_GP_AVI,
            "-vf", VF_NATIVE_GP_60,
            "-af", f"aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.18,afade=t=in:st=0:d=0.04,afade=t=out:st={max(0.05, dur-0.04):.3f}:d=0.04",
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
            "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
            out_c
        ], f"60fps fight clip {label} ({ss:.2f}s +{dur:.2f}s)"))
        idx += 1

    # 2b. User's NEW Boss Kravn Ice Cave Duel from bossbattle.webm
    for ss, dur, label in NEW_BOSS_CLIPS:
        out_c = os.path.join(WORK_DIR, f"{idx:02d}_{label}.mp4")
        jobs.append((label, out_c, [
            FFMPEG, "-y", "-v", "warning",
            "-ss", f"{ss:.3f}", "-t", f"{dur:.3f}", "-i", boss_cfr,
            "-f", "lavfi", "-t", f"{dur:.3f}", "-i", "anullsrc=r=48000:cl=stereo",
            "-map", "0:v:0", "-map", "1:a:0",
            "-vf", VF_BOSS_WEBM_60,
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
            "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
            "-shortest",
            out_c
        ], f"60fps boss duel clip {label} ({ss:.2f}s +{dur:.2f}s)"))
        idx += 1

    # 3. Mammoth Climax clips
    for src_mp4, label in OLD_MAMMOTH_FILES:
        out_c = os.path.join(WORK_DIR, f"{idx:02d}_{label}.mp4")
        d_src = probe_dur(src_mp4)
        jobs.append((label, out_c, [
            FFMPEG, "-y", "-v", "warning",
            "-i", src_mp4,
            "-f", "lavfi", "-t", f"{d_src:.3f}", "-i", "anullsrc=r=48000:cl=stereo",
            "-map", "0:v:0", "-map", "1:a:0",
            "-vf", VF_MAMMOTH_60,
            "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
            "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
            "-shortest",
            out_c
        ], f"60fps mammoth clip {label} ({d_src:.2f}s)"))
        idx += 1

    # 4. Finale Title Card (42.40 - 46.08s — crisp text fade at 60fps)
    p3 = os.path.join(WORK_DIR, "99_title.mp4")
    jobs.append(("title", p3, [
        FFMPEG, "-y", "-v", "warning",
        "-ss", f"{TITLE_START:.3f}", "-t", f"{TITLE_DUR:.3f}", "-i", PLATE_MP4,
        "-vf", VF_TITLE_60,
        "-af", "aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.08",
        "-c:v", "libx264", "-preset", "fast", "-crf", "16", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        p3
    ], "60fps Title Card (42.40-46.08s)"))

    with ThreadPoolExecutor(max_workers=4) as pool:
        futs = [pool.submit(run, cmd, desc) for (_, _, cmd, desc) in jobs]
        for fut in futs:
            fut.result()

    seg_files = []
    timeline = {}
    t_cursor = 0.0
    for label, out_path, _, _ in jobs:
        d_c = probe_dur(out_path)
        seg_files.append(out_path)
        timeline[label] = (t_cursor, d_c)
        t_cursor += d_c
    total_dur = t_cursor

    print("\n=== V3 60FPS TIMELINE MAP ===", flush=True)
    for k, (st, d) in timeline.items():
        print(f"  {k:24s}: {st:6.2f}s -> {st+d:6.2f}s (dur {d:.2f}s)")
    print(f"  TOTAL DURATION          : {total_dur:.2f}s\n", flush=True)

    concat_txt = os.path.join(WORK_DIR, "concat_v3_60.txt")
    with open(concat_txt, "w", encoding="utf-8") as f:
        for sf in seg_files:
            f.write(f"file '{sf.replace(chr(92), '/')}'\n")

    master_base = os.path.join(WORK_DIR, "master_v3_60_base.mp4")
    run([
        FFMPEG, "-y", "-v", "warning",
        "-f", "concat", "-safe", "0", "-i", concat_txt,
        "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p", "-r", str(TARGET_FPS),
        "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
        master_base
    ], "Concat master v3 60fps video + native audio")

    # Layer driving tribal war drums (mus_combat -> mus_boss_ull) + synced Boss Duel SFX + Mammoth SFX -> DEAD STOP ON YOU DIED!
    t_m1 = timeline["m1_cave_takedown"][0]
    t_m5 = timeline["m5_ice_cave_sprint"][0]
    t_b6, d_b6 = timeline["b6_boss_kravn_duel"]
    t_o8 = timeline["o8_mammoth_herd"][0]
    t_o9 = timeline["o9_mammoth_you_died"][0]
    t_died = t_o9 + 3.42

    def a(rel):
        return os.path.join(AUDIO_DIR, rel)

    d_combat = (t_m5 + 0.85) - t_m1
    d_boss = t_died - t_m5

    extra_tracks = [
        (a("music/mus_combat.ogg"),          0.0, d_combat, t_m1,          0.86, 0.12, 0.75),
        (a("music/mus_boss_ull.ogg"),        2.0, d_boss,   t_m5,          0.98, 0.55, 0.06),
        (a("ambience/amb_glacier_wind.ogg"), 0.0, d_b6,     t_b6,          0.34, 0.15, 0.25),
        (a("combat/throw_whoosh.wav"),       0.0, 0.7,      t_b6 + 0.40,   1.05, 0.00, 0.00),
        (a("combat/hit_flesh.wav"),          0.0, 0.8,      t_b6 + 0.82,   1.12, 0.00, 0.00),
        (a("combat/throw_whoosh.wav"),       0.0, 0.7,      t_b6 + 2.55,   1.05, 0.00, 0.00),
        (a("combat/hit_flesh.wav"),          0.0, 0.8,      t_b6 + 2.85,   1.12, 0.00, 0.00),
        (a("enemies/udam_alert_call.wav"),   0.0, 1.0,      t_b6 + 3.20,   0.62, 0.04, 0.18),
        (a("combat/throw_whoosh.wav"),       0.0, 0.7,      t_b6 + 3.45,   1.15, 0.00, 0.00),
        (a("player/player_hurt.wav"),        0.0, 0.9,      t_b6 + 3.80,   1.18, 0.00, 0.05),
        (a("combat/throw_whoosh.wav"),       0.0, 0.7,      t_b6 + 4.65,   1.08, 0.00, 0.00),
        (a("combat/hit_headshot.wav"),       0.0, 0.9,      t_b6 + 5.02,   1.15, 0.00, 0.05),
        (a("wildlife/mammoth_trumpet.wav"),  0.0, 1.8,      t_o8 + 0.10,   1.02, 0.05, 0.20),
        (a("combat/throw_whoosh.wav"),       0.0, 0.8,      t_o9 + 0.65,   1.05, 0.00, 0.00),
        (a("combat/hit_headshot.wav"),       0.0, 1.0,      t_o9 + 1.15,   1.22, 0.00, 0.00),
        (a("wildlife/mammoth_trumpet.wav"),  0.0, 1.8,      t_o9 + 1.45,   1.15, 0.00, 0.15),
        (a("enemies/udam_club_smash.wav"),   0.0, 1.5,      t_died - 0.15, 1.32, 0.00, 0.10),
        (a("player/player_hurt.wav"),        0.0, 1.2,      t_died - 0.08, 1.18, 0.00, 0.05),
    ]

    cmd = [FFMPEG, "-y", "-v", "warning", "-i", master_base]
    for path, *_ in extra_tracks:
        cmd += ["-i", path]

    fc_parts = ["[0:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.00[base]"]
    mix_labels = ["[base]"]
    for i, (path, ss, dur, delay, vol, fi, fo) in enumerate(extra_tracks, start=1):
        lbl = f"a{i}"
        delay_ms = int(round(delay * 1000.0))
        ch = [
            "aresample=48000",
            "aformat=sample_fmts=fltp:channel_layouts=stereo",
            f"atrim=start={ss:.3f}:duration={dur:.3f}",
            "asetpts=PTS-STARTPTS",
        ]
        if fi > 0.0:
            ch.append(f"afade=t=in:st=0:d={fi:.3f}")
        if fo > 0.0 and dur > fo:
            ch.append(f"afade=t=out:st={max(0.02, dur - fo):.3f}:d={fo:.3f}")
        ch.append(f"volume={vol:.3f}")
        if delay_ms > 0:
            ch.append(f"adelay={delay_ms}|{delay_ms}")
        fc_parts.append(f"[{i}:a]" + ",".join(ch) + f"[{lbl}]")
        mix_labels.append(f"[{lbl}]")

    fc_parts.append(
        "".join(mix_labels)
        + f"amix=inputs={len(mix_labels)}:duration=longest:dropout_transition=0:normalize=0,"
        + f"atrim=0:{total_dur:.3f},alimiter=limit=0.95:attack=5:release=50[aout]"
    )

    cmd += [
        "-filter_complex", ";".join(fc_parts),
        "-map", "0:v", "-map", "[aout]",
        "-c:v", "copy",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2",
        "-movflags", "+faststart",
        "-shortest",
        OUT_MP4
    ]

    run(cmd, "Mix final 60fps primal_slacker_trailer_v3.mp4")

    probe = run([
        FFPROBE, "-v", "error",
        "-show_entries", "format=duration,size:stream=codec_type,codec_name,width,height,r_frame_rate,avg_frame_rate,sample_rate,channels",
        "-of", "default=noprint_wrappers=1",
        OUT_MP4
    ], "Probe 60fps primal_slacker_trailer_v3.mp4")
    print("=== FINAL V3 60FPS PROBE ===", flush=True)
    print(probe.stdout, flush=True)


if __name__ == "__main__":
    main()
