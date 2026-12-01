#!/usr/bin/env python3
"""Remove the 2 px (Nyquist) stripe pattern that AI-generated backgrounds carry.
Resampled to the screen it shows up as faint grid lines (moire).
Usage: dealias.py [--write] file_or_dir ...   (without --write only reports)"""
import sys, glob, os
import numpy as np
from PIL import Image

def score(a):
    # energy at x/y Nyquist relative to total high-pass
    g = a.mean(axis=2)
    cx = np.abs(np.fft.rfft(g - g.mean(axis=0, keepdims=True), axis=1)[:, -1]).mean()
    cy = np.abs(np.fft.rfft(g - g.mean(axis=1, keepdims=True), axis=0)[-1, :]).mean()
    return cx, cy

def dealias(a):
    out = a.copy()
    for ch in range(a.shape[2]):
        F = np.fft.fft2(a[:, :, ch])
        h, w = F.shape
        # notch the bands around Nyquist on both axes (width ~3% of the spectrum)
        bw_x = max(2, int(w * 0.03)); bw_y = max(2, int(h * 0.03))
        F[:, w // 2 - bw_x: w // 2 + bw_x + 1] *= 0.0
        F[h // 2 - bw_y: h // 2 + bw_y + 1, :] *= 0.0
        out[:, :, ch] = np.real(np.fft.ifft2(F))
    return np.clip(out, 0, 255)

def main():
    write = '--write' in sys.argv
    paths = []
    for p in [x for x in sys.argv[1:] if not x.startswith('--')]:
        paths += sorted(glob.glob(os.path.join(p, '*.png'))) if os.path.isdir(p) else [p]
    for p in paths:
        im = Image.open(p); mode = im.mode
        rgb = np.asarray(im.convert('RGB'), dtype=float)
        b = score(rgb); new = dealias(rgb); a = score(new)
        print(f"{p}: x {b[0]:.0f}->{a[0]:.0f}  y {b[1]:.0f}->{a[1]:.0f}")
        if write:
            res = Image.fromarray(new.astype('uint8'))
            if 'A' in mode:
                res.putalpha(im.convert('RGBA').split()[-1])
            res.save(p)
main()
