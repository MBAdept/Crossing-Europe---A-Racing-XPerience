#!/usr/bin/env python3
"""AU-E: gain of MEnv over the car in 1-s windows (tunnel part 7..16 s of tunnel_lautheit), from the --voice-trace WAVs."""
import sys, wave
import numpy as np
def rd(p):
    w = wave.open(p); sr = w.getframerate()
    return sr, np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).reshape(-1, 2) / 32768.0
for d in sys.argv[1:]:
    sr, car = rd(d + "/tunnel_lautheit_MCar.wav"); _, env = rd(d + "/tunnel_lautheit_MEnv.wav")
    g = []
    for t in np.arange(7.0, 16.0, 1.0):
        a, b = int(t * sr), int((t + 1) * sr)
        g.append(10 * np.log10((env[a:b] ** 2).mean() / (car[a:b] ** 2).mean()))
    o = [10 * np.log10((env[int(t*sr):int((t+1)*sr)] ** 2).mean() / (car[int(t*sr):int((t+1)*sr)] ** 2).mean()) for t in (1, 2, 3, 4)]
    print(f"{d.split('/')[-1]:14s} Tunnel: Median {np.median(g):+.1f} dB, Spanne {min(g):+.1f} … {max(g):+.1f}; draußen {np.median(o):+.1f}")
