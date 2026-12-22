"""Generate CityStrike's three mono melee samples with deterministic filtered noise."""
from math import exp, sin, tau
from pathlib import Path
from random import Random
from struct import pack
import wave

rate = 44100
rng = Random(829)
folder = Path(__file__).resolve().parents[1] / 'weapons' / 'audio'


def render(name, duration, attack, cutoff):
    samples = []
    fast = slow = 0.0
    for i in range(round(duration * rate)):
        t = i / rate
        x = t / attack
        noise = rng.uniform(-1, 1)
        fast += (noise - fast) * (1 - exp(-tau * cutoff * exp(-2 * t / duration) / rate))
        slow += (noise - slow) * .026
        air = (fast - slow) * x**3 * exp(3 - 3*x)
        if name == 'knife_hit':
            # Short transient over a descending, damped thud.
            thud = sin(tau * (168*t - 400*t*t)) * exp(-32*t)
            air = .52 * air + (thud + noise * exp(-116*t)) * min(1, t*900)
        samples.append(air * min(1, (duration-t) * 90))
    gain = 28000 / max(map(abs, samples))
    with wave.open(str(folder / (name + '.wav')), 'wb') as sound:
        sound.setparams((1, 2, rate, 0, 'NONE', ''))
        sound.writeframes(b''.join(pack('<h', int(x * gain)) for x in samples))


render('slash', .345, .106, 4250)
render('stab', .262, .076, 1760)
render('knife_hit', .245, .103, 7300)
