"""Download reviewed CC0 sources. Run the Swift mastering tool after this script.

All source/licensing records stay in project documentation, outside app screens.
WAV/MP3 sources may be excerpts; Ogg/FLAC sources are fetched in full.
"""
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "work/sleep-audio-cc0"
BASE = "https://opengameart.org/sites/default/files/"
spec = importlib.util.spec_from_file_location("download", Path(__file__).with_name("download_audio_source.py"))
download = importlib.util.module_from_spec(spec)
spec.loader.exec_module(download)

# IDs retain the existing 24 covers. Each entry is a distinct work or recording.
SOURCES = [
    (0, "月光慢板", "Piano Melody Solo 18", "Tozan", "piano-melody-solo-18", "pianomelodysolo18_0.ogg", "钢琴 · 轻缓分句", "music"),
    (1, "静夜琴语", "Piano Melody Solo 19", "Tozan", "piano-melody-solo-19", "pianomelodysolo19_0.ogg", "钢琴 · 安静旋律", "music"),
    (2, "午后小憩", "Afternoon Nap", "Tsorthan Grove", "afternoon-nap", "audio_preview/afternoon_nap_0.ogg.mp3", "竖琴与弦乐 · 柔和铺陈", "music"),
    (3, "薄荷月色", "Catmint in C Major", "Kistol", "catmint", "catmint_in_c_major_looped.ogg", "钢琴 · 温柔回旋", "music"),
    (4, "摇篮小调", "Lullaby", "Alex McCulloch (Pro Sensory)", "lullaby-0", "Lullaby.mp3", "无词摇篮曲 · 轻缓节奏", "music"),
    (5, "勿忘晚安", "Forget Me Not in F Major", "Kistol", "forget-me-not", "forget_me_not_in_f_major_looped.ogg", "钢琴 · 舒展和弦", "music"),
    (6, "弦间小夜曲", "Serenade", "Alex McCulloch (Pro Sensory)", "serenade-guitar", "Serenade_0.mp3", "吉他 · 柔和弹拨", "music"),
    (7, "午夜的梦", "A Midnight's Dream", "Tsorthan Grove", "a-midnights-dream", "audio_preview/a_midnights_dream.ogg.mp3", "竖琴与木管 · 轻盈音景", "music"),
    (8, "微光初醒", "First Light Particles", "Yoiyami", "first-light-particles-%E2%80%93-cc0-atmospheric-pianoambient-track", "first_light_particles_1.mp3", "钢琴与氛围 · 无鼓点", "music"),
    (9, "深蓝夜色", "Yoiyami-core Theme", "Yoiyami", "yoiyami-core-theme-%E2%80%93-deep-blue-ambient-piano", "yoiyami_core_theme_1.mp3", "钢琴与尺八音色 · 夜色和声", "music"),
    (10, "云间长息", "Vaporware", "The Cynic Project", "calm-piano-1-vaporware", "003_Vaporware_2.mp3", "氛围钢琴 · 缓慢展开", "music"),
    (11, "落日晚步", "Sunset Walk", "Kilua Boy", "sunset-walk-ambient-quiet-sweet-loop", "SunsetWalk.ogg", "柔和键盘 · 安静旋律", "music"),
    (12, "林间远鸣", "Park ambience birds", "Thimras", "park-ambiences", "park_ambience_birds.wav", "森林实录 · 远处鸟鸣", "nature"),
    (13, "小河缓流", "Park ambience river", "Thimras", "park-ambiences", "park_ambience_river.wav", "河流实录 · 水流与自然底声", "nature"),
    (14, "炉火微光", "Fireplace sound loop", "PagDev", "fireplace-sound-loop", "fire.wav", "炉火实录 · 轻轻燃烧", "nature"),
    (15, "夏夜虫鸣", "Crickets ambient noise", "Ted Kerr (Wolfgang_)", "crickets-ambient-noise-loopable", "crickets_1.mp3", "夜间实录 · 连续虫鸣", "nature"),
    (16, "檐下雨滴", "Rain gutter loop", "Ogrebane", "rain-gutter-loop", "rain-gutter-loop_0.mp3", "屋檐实录 · 雨滴与落水", "nature"),
    (17, "洞中滴水", "Dripping Water Loop", "Independent.nu", "dripping-water-loop", "atmosbasement.mp3_.flac", "水滴实录 · 空间回响", "nature"),
    (18, "窗边细雨", "Rain loopable - 1", "Ylmir", "rain-loopable", "1_7.mp3", "雨声实录 · 均匀雨幕", "nature"),
    (19, "缓潮海岸", "Alkai Beach", "jasinski", "beach-ocean-waves", "wave_04_cc0-18363__jasinski__alkaibeach.flac", "海浪实录 · 浪涌与退潮", "nature"),
    (20, "岸边轻浪", "Water waves", "transitking", "water-waves", "wave_02_cc0-11505__transitking__wavesound.flac", "水岸实录 · 轻浪拍岸", "nature"),
    (21, "旷野轻风", "Park ambience wind", "Thimras", "park-ambiences", "park_ambience_wind.wav", "风声实录 · 开阔原野", "nature"),
]


def main():
    WORK.mkdir(parents=True, exist_ok=True)
    rows = []
    for identifier, title, original, artist, slug, filename, descriptor, kind in SOURCES:
        extension = filename.rsplit(".", 1)[-1]
        rows.append(dict(id=identifier, title=title, originalTitle=original, artist=artist,
                         descriptor=descriptor, kind=kind, sourceURL="https://opengameart.org/content/" + slug,
                         license="CC0 1.0", licenseURL="https://creativecommons.org/publicdomain/zero/1.0/",
                         downloadURL=BASE + filename, sourceFile=f"source-{identifier:02}.{extension}",
                         file=f"sleep-{identifier:02}.m4a"))
    (WORK / "reviewed-sources.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n")
    if "--catalog-only" in sys.argv:
        return
    def fetch(row):
        ext = row["sourceFile"].rsplit(".", 1)[-1]
        download.fetch(row["downloadURL"], WORK / row["sourceFile"], limit=30_000_000 if ext in ["ogg", "flac"] else 6_291_456)
        print("Ready", row["id"], flush=True)
    with ThreadPoolExecutor(max_workers=6) as pool:
        list(pool.map(fetch, rows))
    for row in rows:
        if row["id"] not in [19,20]:
            continue
        indices = [1,2,3] if row["id"] == 19 else [1,3,4]
        suffix = "18363__jasinski__alkaibeach.flac" if row["id"] == 19 else "11505__transitking__wavesound.flac"
        row["additionalSources"] = []
        for number in indices:
            filename = f"wave_0{number}_cc0-{suffix}"
            local = f"extra-{row['id']}-{number}.flac"
            download.fetch(BASE+filename, WORK/local, limit=2_000_000)
            row["additionalSources"].append(dict(sourceFile=local, downloadURL=BASE+filename))
    (WORK / "reviewed-sources.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
