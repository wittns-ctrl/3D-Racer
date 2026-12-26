"""Draws the ripples of the water and the paint of the barriers. Needs Python with numpy and Pillow.

    python3 -I tools/draw_water.py

The ripples are real wind waves: thousands of small waves of every length and direction, added up.
The picture repeats without a seam. It holds the slope of the water, like every normal map.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image

from build_tracks import ROOT, barrier_picture

SIZE = 512
# The picture covers this many metres. Waves are at most LONGEST and at least SHORTEST long.
METRES, LONGEST, SHORTEST = 16.0, 5.0, 0.12

rng = np.random.default_rng(3)
k = np.fft.fftfreq(SIZE, METRES / SIZE) * 2 * np.pi
kx, ky = np.meshgrid(k, k)
size = np.hypot(kx, ky)
size[0, 0] = 1.0
along = kx / size
# The Phillips spectrum: how strong the wind makes the waves of each length and direction.
power = np.exp(-(2 * np.pi / LONGEST / size) ** 2) / size ** 4 * (0.35 + along ** 2) * np.exp(-(size * SHORTEST / 2 / np.pi) ** 2)
power[0, 0] = 0.0
waves = (rng.normal(size=size.shape) + 1j * rng.normal(size=size.shape)) * np.sqrt(power)
slope_x, slope_y = (np.fft.ifft2(1j * d * waves).real for d in (kx, ky))
scale = 0.30 / np.sqrt((slope_x ** 2 + slope_y ** 2).mean())
normal = np.stack([-slope_x * scale, slope_y * scale, np.ones_like(slope_x)], -1)
normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
os.makedirs(f"{ROOT}/assets/textures/water", exist_ok=True)
os.makedirs(f"{ROOT}/assets/textures/barrier", exist_ok=True)
Image.fromarray(((normal * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(f"{ROOT}/assets/textures/water/ripples.png")
barrier_picture().save(f"{ROOT}/assets/textures/barrier/barrier.jpg", quality=93)
