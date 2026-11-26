"""Synthesize mono PCM cues and the Caldera engine loop. No sample libraries."""
from pathlib import Path
import math
import random
import struct
import wave

out = Path(__file__).resolve().parents[1] / "game/assets"
rng = random.Random(916)
for name, seconds in [("tune",.55),("pulse",.27),("bump",.19),("step",.105),("motor",1),("siren",1.5),("coin",.32)]:
    rate = 16000
    frames = bytearray()
    for i in range(round(rate * seconds)):
        t = i/rate
        phase = t/seconds
        noise = rng.uniform(-1,1)
        if name == "motor":
            s = .48*math.sin(math.tau*48*t)+.24*math.sin(math.tau*96*t)+.13*math.sin(math.tau*144*t)
        elif name=="siren":
            s = .30*math.sin(math.tau*(485*t-110*seconds/math.tau*math.sin(math.tau*phase)))
        elif name=="pulse":
            s = math.sin(math.tau*(740*t-840*t*t))*.76+.19*noise
        elif name in ("coin","tune"):
            notes = (440,554.37,659.25,880) if name=="tune" else (698.46,932.33)
            s = .7*math.sin(math.tau*notes[min(len(notes)-1,int(phase*len(notes)))]*t)
        else:
            s = noise*.5+math.sin(math.tau*61*t)*.4
        env = 1 if name in ("motor","siren") else min(1,t*180)*(1-phase)**1.6
        frames.extend(struct.pack("<h",int(s*env*18000)))
    with wave.open(str(out/(name+".wav")),"wb") as f:
        f.setparams((1,2,rate,0,"NONE","not compressed"))
        f.writeframes(frames)
