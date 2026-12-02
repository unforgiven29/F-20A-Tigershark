"""Generates the ALR-46 audio (Sounds/Effects/Aircrafts/F20A/*.wav), 44.1 kHz mono 16 bit.
The receiver's PRF audio is the detected pulse video: a train of short pulses at the emitter PRF. The files are
made at a 1 kHz PRF; Systems/alr46.lua sets the playback pitch to PRF/1000 for each emitter.
  rwr_prf.wav     continuous 1 kHz pulse train (loops; handoff audio)
  rwr_newguy.wav  three pulse-train beeps within 1.5 s (new guy audio)
  rwr_launch.wav  ~7 beeps of a 1 kHz tone in 1.5 s (launch / ML interrupt audio)
Run: python3 Tools/audio/make_rwr_sounds.py"""
import math, struct, wave, os
SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "Sounds", "Effects", "Aircrafts", "F20A")

def pulse_train(dur, prf=1000.0, width=60e-6, amp=0.55):
    n = int(SR * dur)
    period = SR / prf
    out = []
    for i in range(n):
        ph = (i % period) / SR
        # detected video pulse with a short exponential decay (receiver video bandwidth)
        v = amp * math.exp(-ph / width) if ph < 8 * width else 0.0
        out.append(v - amp * 0.06)
    return out

def tone(dur, f=1000.0, amp=0.5):
    return [amp * math.sin(2 * math.pi * f * i / SR) for i in range(int(SR * dur))]

def envelope(sig, attack=0.004, release=0.006):
    n = len(sig)
    a, r = int(SR * attack), int(SR * release)
    return [s * min(1.0, i / max(1, a), (n - i) / max(1, r)) for i, s in enumerate(sig)]

def beeps(gen, n, on, total):
    period = total / n
    out = []
    for k in range(n):
        out += envelope(gen(on))
        out += [0.0] * int(SR * (period - on))
    return out

def write(name, sig):
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32000)) for s in sig))

write("rwr_prf.wav", pulse_train(2.0))                                     # loops cleanly (integer pulses)
write("rwr_newguy.wav", beeps(lambda d: pulse_train(d), 3, 0.30, 1.5))
write("rwr_launch.wav", beeps(lambda d: tone(d), 7, 0.11, 1.5))
print("written to", os.path.abspath(OUT))
