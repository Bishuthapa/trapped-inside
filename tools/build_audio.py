"""Build the game's sound effects and music from the original CC0 downloads.

Each recipe below names the clips that make up one game sound. Clips are cut,
layered and brought to a chosen loudness, so no sound jumps out of the mix.
Sources and licences: docs/CREDITS.md (folder numbers match the list there).

    python tools/build_audio.py <folder with the unpacked downloads>

Needs ffmpeg on the PATH. Output: assets/audio/sfx/*.ogg, assets/audio/music/*.ogg
"""
import array
import math
import pathlib
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

RATE = 44100
ROOT = pathlib.Path(__file__).resolve().parent.parent
SFX = ROOT / "assets/audio/sfx"
MUSIC = ROOT / "assets/audio/music"

BATTLE = "01/RPG_Sound_Pack_battle_"
ITEM = "01/RPG_Sound_Pack_inventory_"
NPC = "01/RPG_Sound_Pack_NPC_"
SWORD = "02/sword_-_StarNinjas_sword."
CLASH = "03/sword_clash."
RPG = "04/OGG_"
DUCK = "05/"
METAL = "06/"
UI = "08/Audio_"
HARP = "09/src"
BONE = "10/Deep_Break_"
PIANO = "13/src"
FANFARE = "14/src"


def layer(src, gain=0.0, at=0.0, speed=1.0, snap=False):
    """One clip. gain dB (after levelling), at = start in s, speed < 1 is lower and slower.
    snap skips a slow build-up, so the loudest moment lands with the hit."""
    return dict(src=src, gain=gain, at=at, speed=speed, snap=snap)


def cut(src, gain=0.0, speed=1.0):
    return layer(src, gain, 0.0, speed, True)


L = layer
# name: (loudness dB, max length s, [variant, ...]) and a variant is a list of layers.
RECIPES = {
    # --- Player sword ---
    "sword_swing": (-19, 0.34, [
        [L(BATTLE + "swing"), L(SWORD + "3", -9)],
        [L(BATTLE + "swing", 0, 0, 1.1), L(SWORD + "4", -9)],
        [L(BATTLE + "swing", 0, 0, 0.92), L(SWORD + "6", -9)]]),
    "sword_heavy": (-16, 0.6, [[L(BATTLE + "swing", 0, 0, 0.68), L(SWORD + "1", -7)]]),
    "hit": (-15, 0.3, [
        [cut(RPG + "chop"), cut(RPG + "knifeSlice", -4)],
        [cut(RPG + "chop", 0, 0.92), cut(RPG + "knifeSlice2", -5)],
        [cut(RPG + "dropLeather"), cut(RPG + "knifeSlice", -4, 1.12)]]),
    "hit_large": (-13, 0.5, [[cut(METAL + "wood_slam_02", 0, 0.7), cut(RPG + "knifeSlice2", -3), cut(RPG + "chop", -4, 0.75)]]),
    "crit": (-17, 0.5, [[L(ITEM + "metal-ringing", 0, 0, 1.15)]]),
    "kill": (-14, 0.5, [[cut(RPG + "knifeSlice2"), cut(RPG + "chop", -2, 0.75)]]),
    # --- Player body ---
    "hurt": (-14, 0.4, [
        [cut(RPG + "dropLeather", 0, 0.8), L(ITEM + "armor-light", -5)],
        [cut(RPG + "dropLeather", 0, 0.88), L(ITEM + "chainmail1", -5)]]),
    "player_death": (-13, 1.4, [[L(METAL + "wood_slam_02", 0, 0, 0.6), L(RPG + "dropLeather", -2, 0, 0.7), L(METAL + "metal_falling_02", -7, 0.25)]]),
    "dash": (-19, 0.35, [[L(RPG + "cloth1", -3, 0, 1.3), L(BATTLE + "swing2", 0, 0, 0.62)]]),
    "perfect_dodge": (-16, 0.9, [[L(ITEM + "metal-ringing", 0, 0, 0.7), L(UI + "glass_004", -6), L(BATTLE + "swing", -5, 0, 0.5)]]),
    "footstep": (-27, 0.22, [[L(RPG + "footstep0%d" % i)] for i in (0, 1, 2, 3, 6)]),
    # --- Enemy attacks: a warning, then the attack ---
    "warn_blade": (-23, 0.4, [[L(BATTLE + "sword-unsheathe2")]]),
    "warn_fire": (-24, 0.45, [[L(DUCK + "spell_fire_07")]]),
    "warn_magic": (-24, 0.5, [[L(NPC + "shade_shade3")]]),
    "warrior_swing": (-18, 0.4, [[L(BATTLE + "swing", 0, 0, 0.8), L(RPG + "cloth1", -8)]]),
    "knight_swing": (-17, 0.55, [[L(BATTLE + "swing", 0, 0, 0.6), L(ITEM + "chainmail1", -7)]]),
    "fireball_throw": (-18, 0.7, [[L(DUCK + "spell_fire_06"), L(BATTLE + "swing", -5, 0, 0.75)]]),
    "fireball_hit": (-17, 0.6, [[cut(DUCK + "spell_fire_04", 0, 1.2), cut(DUCK + "stones_04", -2, 0.7)]]),
    "orb_cast": (-18, 0.88, [[L(BATTLE + "magic1")]]),
    "orb_hit": (-18, 0.5, [[L(DUCK + "spell_02")]]),
    "shaman_heal": (-20, 1.1, [[L(HARP, 0, 0, 0.8)]]),
    # --- Shield Knight ---
    "block": (-16, 0.55, [[L(CLASH + "5")], [L(CLASH + "2")], [L(CLASH + "10")]]),
    "guard_break": (-13, 1.0, [[L(METAL + "metal_slam_01", 0, 0, 0.8), L(CLASH + "1", -3), L(METAL + "metal_falling_02", -6, 0.12)]]),
    # --- Voices: goblin = small beast, warrior = ogre, knight = deeper ogre, shaman = shade ---
    "goblin_hurt": (-19, 0.4, [[L(NPC + "gutteral_beast_mnstr%d" % i, 0, 0, 1.3)] for i in (1, 12, 15)]),
    "goblin_death": (-17, 0.8, [[L(NPC + "gutteral_beast_mnstr%d" % i, 0, 0, 1.2)] for i in (5, 9)]),
    "warrior_hurt": (-19, 0.45, [[L(NPC + "ogre_ogre%d" % i, 0, 0, 1.05)] for i in (1, 5)]),
    "warrior_death": (-17, 0.8, [[L(NPC + "ogre_ogre%d" % i)] for i in (2, 3)]),
    "knight_hurt": (-19, 0.5, [[L(NPC + "ogre_ogre%d" % i, 0, 0, 0.85), L(ITEM + "chainmail1", -9)] for i in (1, 5)]),
    "knight_death": (-16, 1.2, [[L(NPC + "ogre_ogre4", 0, 0, 0.8), L(METAL + "metal_falling_02", -6, 0.3)]]),
    "shaman_hurt": (-19, 0.5, [[L(NPC + "shade_shade%d" % i)] for i in (1, 14)]),
    "shaman_death": (-17, 1.3, [[L(NPC + "shade_shade12")]]),
    "champion_hurt": (-17, 0.7, [[L(NPC + "giant_giant%d" % i, 0, 0, 0.95)] for i in (1, 4)]),
    "champion_roar": (-13, 1.4, [[L(NPC + "giant_giant2", 0, 0, 0.72)]]),
    "champion_death": (-13, 1.6, [[L(NPC + "giant_giant5", 0, 0, 0.6), L(METAL + "wood_slam_02", -3, 0.55, 0.5)]]),
    "enrage": (-14, 1.2, [[L(NPC + "giant_giant3", 0, 0, 0.75)]]),
    # --- Dungeon ---
    "summon": (-19, 1.6, [[L(BATTLE + "spell")]]),
    "spike_warn": (-24, 0.4, [[L(RPG + "metalLatch"), L(BATTLE + "sword-unsheathe4", -6, 0.05, 0.8)]]),
    "spike_up": (-20, 0.45, [[cut(METAL + "metal_slam_01"), L(BATTLE + "sword-unsheathe5", -4, 0, 1.2)]]),
    "break_wood": (-17, 0.57, [[L(METAL + "wood_breaking_01")], [L(METAL + "wood_breaking_02")]]),
    "break_pot": (-17, 0.6, [[cut(DUCK + "stones_04"), L(DUCK + "item_stone_03", -3, 0.05, 1.2)], [cut(DUCK + "stones_04", 0, 1.15), L(DUCK + "item_stone_02", -3, 0.06)]]),
    "chest_open": (-16, 1.6, [[L(METAL + "lock_open_01"), L(RPG + "creak2", -3, 0.3), L(DUCK + "item_coins_04", -2, 0.65)]]),
    "door_open": (-17, 1.5, [[L(METAL + "metal_open_01"), L(RPG + "doorOpen_2", -5, 0.1)]]),
    "key_pickup": (-17, 0.6, [[L(METAL + "keys_07")]]),
    "bone_pickup": (-23, 0.3, [[cut(BONE + str(i), 0, 1.35)] for i in (9, 6, 2)]),
    "heart": (-19, 0.9, [[L(HARP, 0, 0, 1.25)]]),
    "heal": (-17, 3.0, [[L(HARP)]]),
    "timer_tick": (-22, 0.2, [[L(UI + "bong_001")]]),
    # --- Menus and endings ---
    "ui_hover": (-29, 0.1, [[L(UI + "select_008")]]),
    "ui_click": (-22, 0.2, [[L(UI + "select_002")]]),
    "card_flip": (-20, 0.77, [[cut(RPG + "bookFlip1")]]),
    "upgrade_pick": (-17, 0.6, [[L(UI + "confirmation_002"), L(RPG + "bookClose", -5)]]),
    "buy": (-17, 0.8, [[L(RPG + "handleCoins"), L(UI + "confirmation_001", -5, 0.15)]]),
    "equip": (-19, 0.5, [[L(ITEM + "armor-light")]]),
    "victory": (-17, 11.8, [[L(FANFARE)]]),
    "defeat": (-19, 5.0, [[L(PIANO)]]),
}


def find(src_dir, name):
    return next(p for ext in ("wav", "ogg", "mp3") if (p := src_dir / f"{name}.{ext}").exists())


def decode(path, speed=1.0, seconds=0.0):
    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=sample_rate",
                            "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True).stdout
    chain = f"asetrate={int(int(probe.strip().strip(',')) * speed)},aresample={RATE},highpass=f=35"
    cmd = ["ffmpeg", "-v", "error", "-i", str(path), "-map", "0:a:0", "-af", chain, "-ac", "1"]
    if seconds:
        cmd += ["-t", str(seconds)]
    raw = subprocess.run(cmd + ["-f", "f32le", "-"], capture_output=True, check=True).stdout
    return array.array("f", raw)


def loudness(x):
    """Level of the loudest 50 ms, in dB. Fairer than the average for short sounds."""
    size, best = RATE // 20, 1e-9
    for i in range(0, max(len(x) - size // 2, 1), size // 2):
        part = x[i:i + size]
        best = max(best, sum(v * v for v in part) / size)
    return 10 * math.log10(best)


def trim_start(x):
    """Drop silence before the sound, so it plays the moment the action happens."""
    limit = max(map(abs, x), default=0) * 0.03
    first = next((i for i, v in enumerate(x) if abs(v) > limit), 0)
    return x[max(first - RATE // 500, 0):]


def snap_start(x):
    size = RATE // 100
    steps = range(0, max(len(x) - size, 1), size)
    loudest = max(steps, key=lambda i: sum(v * v for v in x[i:i + size]))
    return x[max(loudest - size * 2, 0):]


def render(src_dir, layers, target, length):
    out = array.array("f", bytes(4 * int(length * RATE)))
    for part in layers:
        x = trim_start(decode(find(src_dir, part["src"]), part["speed"], length + 2.0))
        if part["snap"]:
            x = snap_start(x)
        amp = 10 ** ((-18 + part["gain"] - loudness(x)) / 20)
        start = int(part["at"] * RATE)
        for i in range(min(len(x), len(out) - start)):
            out[start + i] += x[i] * amp
    amp = 10 ** ((target - loudness(out)) / 20)
    fade = int(min(length * 0.35, 1.5) * RATE)
    for i in range(len(out)):
        v = out[i] * amp * min(1.0, (len(out) - i) / fade)
        # Soft limit: peaks are rounded off below full scale instead of clipping.
        out[i] = v if abs(v) < 0.6 else math.copysign(0.6 + 0.3 * math.tanh((abs(v) - 0.6) / 0.3), v)
    end = len(out)
    while end > 1 and abs(out[end - 1]) < 0.0004:
        end -= 1
    return out[:end]


def encode(x, path):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-bitexact",
                    "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", str(path)], input=x.tobytes(), check=True)


def build_sfx(src_dir, only):
    jobs = []
    for name, (target, length, variants) in RECIPES.items():
        if only and name not in only:
            continue
        for i, layers in enumerate(variants):
            file = f"{name}_{i}.ogg" if len(variants) > 1 else f"{name}.ogg"
            jobs.append((file, layers, target, length))

    def run(job):
        file, layers, target, length = job
        x = render(src_dir, layers, target, length)
        encode(x, SFX / file)
        return f"{file:24} {len(x) / RATE:5.2f}s {loudness(x):6.1f} dB  peak {max(map(abs, x)):.2f}"

    with ThreadPoolExecutor(4) as pool:
        for line in pool.map(run, jobs):
            print(line)


def build_music(src_dir):
    # All three tracks loop as they are, so only the volume changes. A fixed
    # gain keeps the end and the beginning at the same level.
    jobs = {"explore": ("11/src", -23.0), "boss": ("12/src", -20.0), "menu": ("13/src", -21.0)}
    # MP3 adds a sliver of silence at both ends, which would be heard as a gap.
    no_gap = "silenceremove=start_periods=1:start_threshold=-55dB,areverse," * 2
    for name, (src, target) in jobs.items():
        path = find(src_dir, src)
        log = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(path), "-map", "0:a:0", "-af", "ebur128=framelog=quiet", "-f", "null", "-"],
                             capture_output=True, text=True, errors="replace").stderr
        measured = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-map", "0:a:0", "-af", no_gap + f"volume={target - measured}dB,aresample={RATE}",
                        "-bitexact", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", str(MUSIC / f"{name}.ogg")], check=True)
        print(f"{name}.ogg {measured} -> {target} LUFS")


if __name__ == "__main__":
    source = pathlib.Path(sys.argv[1])
    SFX.mkdir(parents=True, exist_ok=True)
    build_sfx(source, sys.argv[2:])
    if not sys.argv[2:] or "music" in sys.argv[2:]:
        build_music(source)
