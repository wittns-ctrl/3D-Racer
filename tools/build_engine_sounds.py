"""Makes the engine sounds of every car: six loops each in assets/audio/engines/<car>/.

    python3 -I tools/build_engine_sounds.py            (all cars)
    python3 -I tools/build_engine_sounds.py supra zonda

Each engine is worked out from how the real one is built. Every cylinder blows a pulse of gas into its
exhaust pipe at its own angle of the crankshaft. The pipes ring, the muffler takes the sharp edge off, and
the intake, turbo, supercharger or gears are added. So a V8 burbles because its cylinders fire unevenly
on each side, and a V12 sings because twelve pulses come evenly. The Kia uses the real recording of a
four-cylinder car in assets/audio/.

Everything is worked out on a ring of samples, so the end of a loop always fits its beginning.
The revs come from resources/cars/<car>.tres. The shares of the redline are the same as in
scripts/engine_sound.gd: change both together. Then import the project again.
"""
import re
import struct
import sys
import wave
from dataclasses import dataclass
from multiprocessing import Pool
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/audio/engines"
RATE = 32000
FINE = 2  # The sounds are made with this many times more samples, and made smaller at the end.
SECONDS = 1.7
LOUDNESS = -17.0  # dB, as the ear hears it.
BALANCE = 0.8  # 1 = every engine gets exactly the balance of deep and high notes that is worked out for it.
SPEED_OF_SOUND = 520.0  # In hot gas.

# name: share of the redline, how far the accelerator is down
LOOPS = {
    "idle": (None, 0.12),
    "power_low": (0.35, 1.0), "power_mid": (0.55, 1.0), "power_high": (0.78, 1.0), "power_top": (1.0, 1.0),
    "coast": (0.6, 0.0),
}


@dataclass
class Engine:
    # Which side of the engine fires, in order. One letter for each cylinder.
    order: str = "LRLRLR"
    # Degrees of the crankshaft from one firing to the next. Empty = all the same.
    gaps: tuple = ()
    # Metres of exhaust pipe on the left and right side, and how strongly they ring.
    pipes: tuple = (2.2, 2.35)
    ring: float = 0.55
    # The sides mix through a pipe between them. 1 = completely.
    mix: float = 0.3
    # Pipes of different length to the cylinders, in milliseconds: a rumble.
    uneven: float = 0.25
    # How different the cylinders are.
    rough: float = 0.07
    # The muffler lets sound through up to here, in hertz. A racing car has hardly any.
    muffler: float = 1600.0
    # Tones the exhaust and the body add: hertz, strength, sharpness.
    tones: tuple = ((95, 0.8, 2.5), (240, 0.5, 3.0))
    # How sharp the pulses are, and how much hiss of gas is in them.
    sharp: float = 1.0
    hiss: float = 0.25
    # How much the loud pulses distort, which makes a rasp.
    rasp: float = 0.8
    # The air going in: hertz and strength.
    intake: tuple = (260, 0.35)
    turbo: float = 0.0
    # Hertz of the turbo's whistle at the redline.
    turbo_tone: float = 8500.0
    # Supercharger: turns for one turn of the engine, and strength.
    blower: tuple = (0.0, 0.0)
    # Straight gears of a racing car: turns, and strength.
    whine: tuple = (0.0, 0.0)
    # The engine shakes at idle, as with a racing camshaft.
    lope: float = 0.1
    # Small bangs in the exhaust after letting go.
    pops: float = 0.0
    # dB louder or quieter than the others.
    gain: float = 0.0


@dataclass
class Motor:
    """An electric motor: tones that turn with it (turns, strength), and a low hum."""
    tones: tuple = ((8, 1.0), (16, 0.4), (24, 0.25))
    hum: tuple = ((1, 1.0), (1.5, 0.6), (2, 0.8), (3, 0.4))
    hum_level: float = 0.8
    wobble: float = 0.15
    hiss: float = 0.1
    rasp: float = 0.6
    gain: float = -4.0


V8_FORD = "RLRLLRLR"
V8_MOPAR = "LRRLRLLR"
V8_CHEVY = "LRLRRLRL"
V8_AMG = "RLRRLRLL"
V8_NISSAN = "LRLLRLRR"
V10_ODD = (54, 90) * 5

ENGINES = {
    # V12, 6.3 litres, no turbo: a clean, high scream.
    "la_ferrari": Engine("LR" * 6, pipes=(1.5, 1.56), ring=0.62, mix=0.55, uneven=0.05, rough=0.04, muffler=3200,
                         tones=((150, 0.4, 2), (520, 0.7, 3), (1150, 0.5, 4)), sharp=1.4, hiss=0.18, rasp=0.9,
                         intake=(420, 0.5), gain=0.5),
    # V6 with the turbos between its sides. Ferrari calls it the little V12.
    "ferrari_296": Engine("LRLRLR", pipes=(1.7, 1.7), ring=0.6, mix=0.9, uneven=0.06, rough=0.04, muffler=2500,
                          tones=((130, 0.5, 2), (430, 0.8, 3), (900, 0.4, 4)), sharp=1.2, hiss=0.2, rasp=1.0,
                          intake=(380, 0.4), turbo=0.10, turbo_tone=9800),
    # V8, 6.2 litres.
    "corvette_c7": Engine(V8_CHEVY, pipes=(2.6, 2.75), ring=0.55, mix=0.35, uneven=0.7, rough=0.09, muffler=1500,
                          tones=((82, 1.0, 2.5), (190, 0.7, 3), (430, 0.3, 3)), rasp=1.0, lope=0.13, pops=0.02),
    # Straight six with two turbos: a hard, metallic buzz.
    "bmw_m4": Engine("LLLRRR", gaps=(120,) * 6, pipes=(2.3, 2.42), ring=0.66, mix=0.6, uneven=0.45, rough=0.07,
                     muffler=1900, tones=((118, 0.7, 3), (340, 0.8, 4), (760, 0.5, 5)), sharp=1.2, hiss=0.3, rasp=1.5,
                     intake=(300, 0.3), turbo=0.07, turbo_tone=9000, pops=0.05),
    # V8 with a supercharger that screams on top of the rumble.
    "shelby_gt500": Engine(V8_FORD, pipes=(2.2, 2.3), ring=0.6, mix=0.25, uneven=0.6, rough=0.08, muffler=2100,
                           tones=((90, 1.0, 2.5), (210, 0.8, 3), (560, 0.4, 3)), sharp=1.15, rasp=1.3,
                           blower=(9.44, 0.22), lope=0.14, pops=0.03, gain=1.0),
    # The biggest supercharger, over a deep, slow V8.
    "challenger": Engine(V8_MOPAR, pipes=(3.1, 3.3), ring=0.5, mix=0.2, uneven=1.0, rough=0.1, muffler=1300,
                         tones=((68, 1.2, 2.5), (150, 0.8, 3), (330, 0.4, 3)), rasp=1.2, blower=(11.8, 0.2),
                         intake=(180, 0.4), lope=0.2, gain=0.5),
    "lotus_emeya": Motor(tones=((6, 0.8), (12, 0.5), (18, 0.3), (23, 0.2)), hum_level=0.9),
    # V8, 6.2 litres, with open pipes at the sides: a dry bark.
    "amg_gt3": Engine(V8_AMG, pipes=(1.35, 1.45), ring=0.55, mix=0.05, uneven=0.5, rough=0.08, muffler=3600,
                      tones=((105, 1.0, 2.5), (290, 0.9, 3), (820, 0.4, 3)), sharp=1.4, hiss=0.35, rasp=1.9,
                      intake=(340, 0.45), whine=(7.3, 0.05), lope=0.2, pops=0.05, gain=1.5),
    # V8, 5.4 litres, revs higher than the AMG and is brighter.
    "mustang_gt3": Engine(V8_FORD, pipes=(1.75, 1.6), ring=0.62, mix=0.1, uneven=0.4, rough=0.08, muffler=4200,
                          tones=((125, 0.8, 2.5), (370, 0.9, 3), (1050, 0.5, 4)), sharp=1.5, hiss=0.3, rasp=1.7,
                          intake=(410, 0.4), whine=(8.9, 0.06), lope=0.2, pops=0.04, gain=1.5),
    # V6 with two turbos: smooth and a little hoarse.
    "audi_rs5": Engine("LRLRLR", pipes=(2.7, 2.95), ring=0.5, mix=0.4, uneven=0.5, rough=0.07, muffler=1400,
                       tones=((105, 0.9, 2.5), (260, 0.7, 3), (610, 0.3, 4)), hiss=0.3, rasp=1.0,
                       turbo=0.06, turbo_tone=8200, pops=0.06),
    # The RB26: a straight six with a big pipe and two turbos you can hear.
    "gtr_r34": Engine("LLLRRR", gaps=(120,) * 6, pipes=(3.4, 3.5), ring=0.7, mix=0.85, uneven=0.2, rough=0.06,
                      muffler=2300, tones=((88, 0.8, 3), (300, 1.0, 4), (680, 0.6, 5)), sharp=1.1, hiss=0.25, rasp=1.1,
                      intake=(230, 0.5), turbo=0.16, turbo_tone=7600, lope=0.15),
    # A small four with a big turbo and hardly a muffler: it barks, bangs and whistles.
    "rally_car": Engine("LLLL", pipes=(1.9, 1.9), ring=0.6, mix=0.0, uneven=0.3, rough=0.13, muffler=3400,
                        tones=((115, 0.9, 2.5), (350, 1.0, 3), (930, 0.6, 3)), sharp=1.5, hiss=0.55, rasp=2.2,
                        intake=(280, 0.4), turbo=0.15, turbo_tone=6900, whine=(6.7, 0.09), lope=0.3, pops=0.18, gain=1.0),
    # A big old V8 with a carburettor: slow and lazy.
    "cutlass": Engine(V8_MOPAR, pipes=(3.8, 4.1), ring=0.45, mix=0.05, uneven=1.4, rough=0.15, muffler=850,
                      tones=((52, 1.3, 2.5), (118, 1.0, 3), (240, 0.4, 3)), sharp=0.7, hiss=0.2, rasp=1.0,
                      intake=(140, 0.6), lope=0.3, gain=0.0),
    # V10 with an even beat: a howl.
    "gallardo": Engine("LR" * 5, pipes=(1.9, 2.05), ring=0.68, mix=0.35, uneven=0.12, rough=0.05, muffler=2700,
                       tones=((125, 0.5, 2.5), (390, 0.9, 4), (840, 0.6, 4)), sharp=1.25, hiss=0.2, rasp=1.3,
                       intake=(330, 0.55), pops=0.04, gain=0.5),
    "cybertruck": Motor(tones=((4, 0.9), (9, 0.55), (13.5, 0.3), (36, 0.1)), hum=((0.5, 1.0), (1, 1.0), (1.5, 0.7),
                        (2.5, 0.5)), hum_level=1.3, wobble=0.25, rasp=1.0),
    # The V12 from AMG, 7.3 litres, through four pipes in the middle: a trumpet.
    "zonda": Engine("LR" * 6, pipes=(1.05, 1.12), ring=0.72, mix=0.15, uneven=0.1, rough=0.05, muffler=4000,
                    tones=((170, 0.5, 2), (610, 1.0, 5), (1350, 0.8, 5)), sharp=1.5, hiss=0.22, rasp=1.6,
                    intake=(480, 0.7), pops=0.05, gain=1.0),
    # LaFerrari's V12 without a muffler and with racing gears.
    "ferrari_fxxk": Engine("LR" * 6, pipes=(1.2, 1.32), ring=0.7, mix=0.3, uneven=0.12, rough=0.06, muffler=5500,
                           tones=((190, 0.4, 2), (720, 0.9, 4), (1600, 0.8, 4)), sharp=1.7, hiss=0.3, rasp=2.0,
                           intake=(520, 0.5), whine=(10.4, 0.07), pops=0.06, gain=2.0),
    # Racing gears make most of the noise here.
    "leaf_nismo": Motor(tones=((10.7, 1.0), (21.4, 0.6), (32.1, 0.3), (5, 0.5)), hum=((1, 0.7), (2, 0.9), (3, 0.7)),
                        hum_level=0.45, wobble=0.1, hiss=0.2, rasp=1.4, gain=-2.5),
    # V10 of 8.4 litres with an uneven beat: more a truck than an Italian.
    "viper_acr": Engine("LR" * 5, gaps=V10_ODD, pipes=(1.6, 1.7), ring=0.5, mix=0.0, uneven=0.8, rough=0.1,
                        muffler=1900, tones=((75, 1.1, 2.5), (175, 0.9, 3), (470, 0.4, 3)), rasp=1.3,
                        intake=(210, 0.4), lope=0.16, gain=1.0),
    # Two rotors instead of pistons: a buzz as sharp as a chainsaw.
    "rx7_bn": Engine("LLLL", pipes=(2.6, 2.6), ring=0.72, mix=0.0, uneven=0.0, rough=0.1, muffler=4200,
                     tones=((140, 0.4, 3), (460, 0.9, 4), (1250, 0.9, 4)), sharp=2.4, hiss=0.4, rasp=2.6,
                     intake=(360, 0.3), turbo=0.12, turbo_tone=8000, lope=0.45, pops=0.1, gain=0.5),
    # A V8 with two turbos: a soft, deep growl.
    "aston_db12": Engine(V8_AMG, pipes=(2.9, 3.0), ring=0.6, mix=0.45, uneven=0.55, rough=0.07, muffler=1500,
                         tones=((78, 1.1, 2.5), (205, 0.9, 3.5), (520, 0.5, 4)), hiss=0.22, rasp=1.2,
                         turbo=0.05, turbo_tone=8800, pops=0.05),
    # A V8 whose sides take turns, with two turbos: flat, hoarse and hissing.
    "mclaren_p1": Engine("LR" * 4, pipes=(1.3, 1.42), ring=0.58, mix=0.2, uneven=0.15, rough=0.06, muffler=2900,
                         tones=((135, 0.6, 2.5), (330, 0.7, 3), (980, 0.6, 4)), sharp=1.3, hiss=0.45, rasp=1.5,
                         turbo=0.17, turbo_tone=9400, pops=0.07, gain=0.5),
    # The Gallardo's V10 grown up, with an uneven beat.
    "huracan": Engine("LR" * 5, gaps=V10_ODD, pipes=(1.55, 1.62), ring=0.7, mix=0.5, uneven=0.15, rough=0.05,
                      muffler=3300, tones=((145, 0.5, 2.5), (450, 1.0, 4), (1020, 0.8, 5)), sharp=1.4, hiss=0.22, rasp=1.7,
                      intake=(370, 0.5), pops=0.08, gain=1.0),
    # Straight six with one turbo: soft at first, then a clean hum.
    "supra": Engine("LLLRRR", gaps=(120,) * 6, pipes=(2.9, 2.9), ring=0.62, mix=1.0, uneven=0.1, rough=0.05, muffler=1600,
                    tones=((98, 0.9, 3), (225, 0.8, 4), (540, 0.5, 4)), hiss=0.22, rasp=0.9, intake=(210, 0.45),
                    turbo=0.11, turbo_tone=7200, pops=0.07),
    # A racing V8, 5.6 litres, through a short pipe on each side.
    "gtr_gt1": Engine(V8_NISSAN, pipes=(1.15, 1.25), ring=0.6, mix=0.1, uneven=0.35, rough=0.07, muffler=5000,
                      tones=((95, 0.9, 2.5), (260, 0.8, 3), (690, 0.8, 4), (1500, 0.4, 4)), sharp=1.6, hiss=0.35, rasp=2.3,
                      intake=(300, 0.5), whine=(6.1, 0.08), lope=0.22, pops=0.06, gain=2.0),
}
# The real recording: which part to use for each loop, and its revs.
RECORDED = {"kia_k4": {"idle": ("engine_idle", 1440), "power_low": ("engine_power_low", 2100),
                       "power_mid": ("engine_power_mid", 2850), "power_high": ("engine_power_high", 3450),
                       "power_top": ("engine_power_top", 3960), "coast": ("engine_coast", 3600)}}


def low_pass(freqs, limit, steps=1):
    return (1.0 / (1.0 + 1j * freqs / limit)) ** steps


def resonance(freqs, tone, sharpness):
    ratio = freqs / tone
    return 1j * ratio / sharpness / (1.0 - ratio ** 2 + 1j * ratio / sharpness)


def add_pulses(size, rate, starts, heights, rise, fall):
    """A ring of samples with a pulse at each time. It rises and dies away."""
    ring = np.zeros(size)
    length = min(int(fall * 9 * rate) + 4, size)
    steps = np.arange(length)
    for start, height in zip(starts, heights):
        at = start * rate
        first = int(np.ceil(at))
        time = (steps + first - at) / rate
        np.add.at(ring, (first + steps) % size, height * (1.0 - np.exp(-time / rise)) * np.exp(-time / fall))
    return ring


def add_whistle(freqs, tone, width, rng):
    """Noise in a narrow band: a whistle that breathes."""
    shape = np.exp(-0.5 * ((freqs - tone) / width) ** 2)
    return shape * np.exp(2j * np.pi * rng.random(len(freqs)))


def ring_tone(size, rate, tone, rng):
    """A tone that fits the ring a whole number of times."""
    count = max(round(tone * size / rate), 1)
    return np.sin(2 * np.pi * count * np.arange(size) / size + rng.random() * 6.28)


def slow_wave(size, rng, turns=5):
    """Goes slowly up and down, around 0, and fits the ring."""
    phase = 2 * np.pi * np.arange(size) / size
    wave_sum = sum(np.sin(phase * k + rng.random() * 6.28) for k in range(1, turns + 1))
    return wave_sum / np.abs(wave_sum).max()


def level(sound):
    return np.sqrt(np.mean(sound ** 2)) + 1e-12


def balance(sound, freqs, engine, load, share):
    """Spreads the sound over deep and high notes, as in a real recording. Without this, one single tone is
    much louder than the rest, and the engine sounds like an organ pipe. The tones of the car stay."""
    bins = np.fft.rfft(sound)
    octaves = np.log2(np.maximum(freqs, 20.0))
    edges = np.arange(np.log2(25.0), np.log2(14000.0), 0.25)
    power = np.abs(bins) ** 2
    # The power in one octave around each edge.
    now = np.array([power[(octaves > e - 0.5) & (octaves <= e + 0.5)].sum() for e in edges])
    now = 10.0 * np.log10(now / now.max() + 1e-7)
    middle = np.log2(engine.tones[0][0] * 1.5)
    limit = np.log2(engine.muffler * (0.55 + 0.45 * load) * (0.8 + 0.4 * share))
    want = np.where(edges < middle, -9.0 * (middle - edges), -3.3 * (edges - middle))
    want -= 7.0 * np.maximum(edges - limit, 0.0)
    for tone, strength, _ in engine.tones[1:]:
        want += 5.0 * strength * np.exp(-0.5 * ((edges - np.log2(tone)) / 0.45) ** 2)
    change = np.clip((want - want.max() - now) * BALANCE, -24.0, 24.0)
    return np.fft.irfft(bins * 10.0 ** (np.interp(octaves, edges, change) / 20.0), len(sound))


def make_engine(engine, rpm, load, share, rng):
    cycle = 120.0 / rpm  # Two turns of the crankshaft: every cylinder fires once.
    cycles = max(round(SECONDS / cycle), 6)
    size = round(cycles * cycle * RATE) * FINE
    rate = size / (cycles * cycle)
    freqs = np.fft.rfftfreq(size, 1.0 / rate)
    count = len(engine.order)
    gaps = engine.gaps or (720.0 / count,) * count
    angles = np.concatenate([[0.0], np.cumsum(gaps)[:-1]]) / 720.0
    trim = 1.0 + engine.rough * rng.standard_normal(count)
    late = engine.uneven * rng.random(count) / 1000.0
    is_slow = share < 0.25

    # No two bangs are the same, least of all at idle and without the accelerator.
    change = 0.05 + 0.10 * (1.0 - load) + (engine.lope if is_slow else 0.0)
    drift = 1.0 + (engine.lope * 0.6 * slow_wave(cycles, rng, 4) if is_slow and cycles > 8 else np.zeros(cycles))
    # A pulse takes a part of a turn, but never less than the gas needs.
    fall = (0.25 + 55.0 / 360.0 * 60000.0 / rpm * 0.35) / 1000.0
    rise = (0.10 + 0.05 * 60000.0 / rpm / 6.0) / 1000.0 / engine.sharp * (1.0 if load > 0.5 else 2.2)

    total = np.zeros(len(freqs), complex)
    sides = {}
    for side in "LR":
        starts, heights = [], []
        for c in range(count):
            if engine.order[c] != side:
                continue
            for k in range(cycles):
                height = trim[c] * drift[k] * max(1.0 + change * rng.standard_normal(), 0.1)
                if load < 0.5 and not is_slow and rng.random() < engine.pops:
                    height *= rng.uniform(1.8, 3.2)
                starts.append((k + angles[c]) * cycle + late[c] + 0.004 * cycle / count * rng.standard_normal())
                heights.append(height)
        if not starts:
            continue
        flow = add_pulses(size, rate, starts, heights, rise, fall)
        # The piston pushes the rest out more slowly.
        push = add_pulses(size, rate, np.array(starts) + fall, np.array(heights) * 0.35, fall * 0.8, fall * 1.6)
        hiss = np.fft.rfft(rng.standard_normal(size) * flow) * (1.0 - low_pass(freqs, 700.0)) * low_pass(freqs, 7000.0)
        sides[side] = np.fft.rfft(flow + push) + hiss * engine.hiss * (1.0 if load > 0.5 else 1.6)
    if len(sides) == 2 and engine.mix > 0.0:
        left, right = sides["L"], sides["R"]
        delay = np.exp(-2j * np.pi * freqs * 0.0009)
        sides = {"L": left + engine.mix * right * delay, "R": right + engine.mix * left * delay}
    for index, side in enumerate(sides):
        trip = 2.0 * engine.pipes[index] / SPEED_OF_SOUND
        echo = engine.ring * np.exp(-freqs / 1800.0) * np.exp(-2j * np.pi * freqs * trip)
        total += sides[side] / (1.0 + echo) * np.exp(-2j * np.pi * freqs * 0.0004 * index)

    # The muffler, the ringing body, and the open end of the pipe, which favours fast changes.
    limit = engine.muffler * (0.55 + 0.45 * load) * (0.75 + 0.45 * share)
    sound = total * (low_pass(freqs, limit, 2) + 0.05 * low_pass(freqs, limit * 3.0))
    sound = sound * (0.5 + sum(strength * resonance(freqs, tone, q) for tone, strength, q in engine.tones) * 1.4)
    sound *= (1j * freqs / 90.0) / (1.0 + 1j * freqs / 90.0)
    sound[0] = 0.0
    exhaust = np.fft.irfft(sound, size)
    exhaust /= level(exhaust)

    # The air going in: a softer pulse, half a cycle away.
    tone, strength = engine.intake
    starts = [(k + angles[c] + 0.5) * cycle for k in range(cycles) for c in range(count)]
    breath = np.fft.rfft(add_pulses(size, rate, starts, [trim[i % count] for i in range(len(starts))], fall, fall * 2.0))
    breath = breath * (resonance(freqs, tone, 2.0) + 0.4 * resonance(freqs, tone * 2.7, 3.0))
    breath[0] = 0.0
    breath = np.fft.irfft(breath, size)
    exhaust += breath / level(breath) * strength * (0.25 + 0.75 * load)

    # Loud gas distorts: more at high revs and with the accelerator down.
    drive = 0.25 + engine.rasp * (0.3 + 0.7 * load) * (0.45 + 0.55 * share)
    exhaust = balance(exhaust, freqs, engine, load, share)
    exhaust /= level(exhaust)
    exhaust = np.tanh(exhaust * drive * 0.45 + 0.15 * drive)
    exhaust = balance(exhaust - exhaust.mean(), freqs, engine, load, share)
    exhaust /= level(exhaust)

    # Chains, valves and injectors tick.
    ticks = add_pulses(size, rate, [s + 0.13 * cycle for s in starts], np.ones(len(starts)), 0.00005, 0.0006)
    noise = np.fft.rfft(rng.standard_normal(size) * (0.3 * ticks.max() + ticks))
    noise = np.fft.irfft(noise * resonance(freqs, 3400.0, 1.2), size)
    exhaust += noise / level(noise) * (0.05 if is_slow else 0.028)

    turns = rpm / 60.0
    if engine.turbo > 0.0:
        tone = engine.turbo_tone * (0.35 + 0.65 * share)
        whistle = add_whistle(freqs, tone, 30.0, rng) + 0.5 * add_whistle(freqs, tone * 0.72, 350.0, rng)
        whistle = np.fft.irfft(whistle, size)
        exhaust += whistle / level(whistle) * engine.turbo * (0.15 + 0.85 * load) * share
    ratio, strength = engine.blower
    if strength > 0.0:
        scream = ring_tone(size, rate, ratio * turns, rng) + 0.45 * ring_tone(size, rate, ratio * 2 * turns, rng) \
            + 0.2 * ring_tone(size, rate, ratio * 3 * turns, rng)
        scream *= 1.0 + 0.2 * slow_wave(size, rng, 9)
        exhaust += scream * strength * (0.2 + 0.8 * load) * (0.3 + 0.7 * share) * 1.6
    ratio, strength = engine.whine
    if strength > 0.0:
        exhaust += (ring_tone(size, rate, ratio * turns, rng) + 0.4 * ring_tone(size, rate, ratio * 2 * turns, rng)) \
            * strength * share * 1.5
    return exhaust


def make_motor(motor, rpm, load, share, rng):
    turns = rpm / 60.0
    count = max(round(SECONDS * turns / 2.0), 8) * 2
    size = round(count / turns * RATE) * FINE
    rate = size / (count / turns)
    freqs = np.fft.rfftfreq(size, 1.0 / rate)
    hum = sum(strength * ring_tone(size, rate, turn * turns, rng) for turn, strength in motor.hum)
    hum = np.tanh(hum * (0.4 + motor.rasp * load))
    hum *= 1.0 + motor.wobble * slow_wave(size, rng, 7)
    whine = np.zeros(size)
    for turn, strength in motor.tones:
        # Two tones close together beat, as with two motors.
        whine += strength * (ring_tone(size, rate, turn * turns, rng) + 0.5 * ring_tone(size, rate, turn * turns * 1.004, rng))
    whine /= level(whine)
    # High tones are weaker at high revs, or they would hurt.
    whine = np.fft.irfft(np.fft.rfft(whine) * low_pass(freqs, 2600.0), size)
    rush = np.fft.irfft(np.fft.rfft(rng.standard_normal(size)) * resonance(freqs, 420.0 + 700.0 * share, 0.8), size)
    return motor.hum_level * hum / level(hum) + whine * (0.35 + 0.65 * load) \
        + motor.hiss * (0.4 + share) * rush / level(rush)


def loudness(sound, rate):
    """Loudness in dB, about as the ear hears it: deep notes count less, bright ones more."""
    freqs = np.fft.rfftfreq(len(sound), 1.0 / rate)
    ear = (freqs / 110.0) ** 2 / (1.0 + (freqs / 110.0) ** 2) * (1.0 + 0.6 * freqs ** 2 / (freqs ** 2 + 1700.0 ** 2))
    return 20.0 * np.log10(level(np.fft.irfft(np.fft.rfft(sound) * ear, len(sound))))


def resize(sound, size):
    """The same ring with another number of samples."""
    bins = np.fft.rfft(sound)
    wanted = np.zeros(size // 2 + 1, complex)
    keep = min(len(bins), len(wanted)) - 1
    wanted[:keep] = bins[:keep]
    return np.fft.irfft(wanted, size) * size / len(sound)


def finish(sound, gain):
    sound = sound - sound.mean()
    sound = sound * 10.0 ** ((LOUDNESS + gain - loudness(sound, RATE)) / 20.0)
    # Round off the highest peaks instead of cutting them.
    edge = 0.7
    over = np.abs(sound) > edge
    sound[over] = np.sign(sound[over]) * (edge + (0.97 - edge) * np.tanh((np.abs(sound[over]) - edge) / (0.97 - edge)))
    return sound


def write_loop(path, sound):
    """A WAV file that says itself that it is a loop, so Godot imports it as one."""
    data = (np.clip(sound, -1.0, 1.0) * 32767.0).round().astype("<i2").tobytes()
    form = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, 1, RATE, RATE * 2, 2, 16)
    loop = struct.pack("<4sI9I6I", b"smpl", 60, 0, 0, 1000000000 // RATE, 60, 0, 0, 0, 1, 0,
                       0, 0, 0, len(sound) - 1, 0, 0)
    chunks = form + loop + struct.pack("<4sI", b"data", len(data)) + data
    path.write_bytes(struct.pack("<4sI4s", b"RIFF", 4 + len(chunks), b"WAVE") + chunks)


def read_recording(name):
    with wave.open(str(ROOT / "assets/audio" / (name + ".wav"))) as file:
        samples = np.frombuffer(file.readframes(file.getnframes()), "<i2").astype(float) / 32768.0
        return samples.reshape(-1, file.getnchannels()).mean(1), file.getframerate()


def read_spec(name):
    text = (ROOT / "resources/cars" / (name + ".tres")).read_text()
    return [float(re.search(key + r" = ([\d.]+)", text)[1]) for key in ("idle_rpm", "redline_rpm")]


def build(name):
    idle, redline = read_spec(name)
    folder = OUT / name
    folder.mkdir(parents=True, exist_ok=True)
    for index, (loop, (share, load)) in enumerate(LOOPS.items()):
        share = share or idle / redline
        rpm = share * redline
        if name in RECORDED:
            recording, recorded_rpm = RECORDED[name][loop]
            sound, rate = read_recording(recording)
            sound = resize(sound, round(len(sound) * RATE / rate * recorded_rpm / rpm))
            gain = 0.0
        else:
            engine = ENGINES[name]
            # The same numbers every time, but others for each car and loop.
            rng = np.random.default_rng([sum(ord(c) * 31 ** i for i, c in enumerate(name)) % 2 ** 32, index])
            make = make_motor if isinstance(engine, Motor) else make_engine
            sound = make(engine, rpm, load, share, rng)
            sound = resize(sound, len(sound) // FINE)
            gain = engine.gain
            if isinstance(engine, Motor) and loop == "idle":
                gain -= 10.0  # An electric car that stands still is almost silent.
        write_loop(folder / (loop + ".wav"), finish(sound, gain))
    return name


def main():
    names = sys.argv[1:] or [*ENGINES, *RECORDED]
    names = [name for name in names if (ROOT / "resources/cars" / (name + ".tres")).exists()]
    with Pool(6) as pool:
        for name in pool.imap_unordered(build, names):
            print("made", name)


if __name__ == "__main__":
    main()
