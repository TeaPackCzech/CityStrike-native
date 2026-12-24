"""Render original, layered tactical FPS sounds at 32 kHz, with no external samples."""
from pathlib import Path
from random import Random
from math import exp, sin, tau, tanh, sqrt
from array import array
import json
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'weapons/audio/tactical'
RATE = 32000
# Blast resonance, crack, pressure, decay, outdoor reflection, mechanical pitch.
PROFILES = {
    'burst': (205, .80, .62, .095, .26, 2450),
    'quiet': (148, .66, .90, .12, .29, 1860),
    'service': (183, .95, .76, .105, .31, 2200),
    'heavy': (89, .93, 1.59, .18, .43, 1250),
    'precision_pistol': (265, 1.15, .55, .082, .22, 3050),
    'dual': (220, .88, .68, .10, .25, 2680),
    'scatter': (76, .57, 1.54, .215, .42, 870),
    'auto_scatter': (108, .71, 1.31, .155, .36, 1120),
    'micro': (125, .58, .78, .074, .26, 1510),
    'silent_smg': (262, .18, .32, .052, .08, 2900),
    'compact': (185, .91, .61, .075, .23, 2050),
    'ump45': (120, .73, .93, .108, .27, 1490),
    'p_dw': (295, 1.13, .52, .066, .20, 3250),
    'galil': (161, .99, 1.07, .13, .33, 1610),
    'economy_rifle': (210, 1.13, .82, .097, .28, 2750),
    'assault': (105, 1.08, 1.35, .166, .39, 1070),
    'carbine': (183, 1.25, 1.04, .117, .30, 2180),
    'optical': (162, .92, .99, .128, .35, 1980),
    'scoped': (218, .97, .87, .105, .31, 2830),
    'light_sniper': (149, 1.08, 1.11, .16, .43, 1740),
    'semi_sniper': (196, 1.18, 1.13, .14, .36, 2330),
    'marksman': (63, 1.18, 1.84, .255, .55, 945),
    'g3sg1': (88, 1.04, 1.44, .19, .45, 1360),
    'machinegun': (133, 1.13, 1.27, .142, .35, 790),
}


def write(name, signal, peak=.86):
    path = OUT / (name + '.wav')
    maximum = max(map(abs, signal))
    gain = peak / maximum
    data = array('h', (int(max(-1, min(1, v * gain)) * 32767) for v in signal))
    with wave.open(str(path), 'wb') as sound:
        sound.setparams((1, 2, RATE, 0, 'NONE', ''))
        sound.writeframes(data.tobytes())


def blast(name, profile, seed, suppressed=False):
    rng = Random(seed)
    hz, crack, pressure, decay, echo, metal = profile
    if suppressed:
        hz *= 1.28
        crack *= .18
        pressure *= .42
        decay *= .56
        echo *= .16
    length = max(.26, .24 + 2.5 * decay + .38 * echo)
    signal = [0.] * int(RATE * length)
    low = mid = fast = phase = 0.
    reflections = [(int(RATE * d), g * echo) for d, g in
                   [(.023, .36), (.047, .28), (.079, .23), (.125, .19), (.194, .13), (.27, .07)]]
    for i in range(len(signal)):
        t = i / RATE
        white = rng.uniform(-1, 1)
        low += .027 * (white - low)
        mid += .18 * (white - mid)
        fast += .67 * (white - fast)
        phase += tau * hz * (1.0 + .9 * exp(-65 * t)) / RATE
        shock = (white - mid) * crack * 2.65 * exp(-t / .0038)
        bark = (fast - low) * crack * .88 * exp(-t / (.016 + decay * .13))
        pressure_wave = (2.8 * low + .65 * sin(phase) + .20 * sin(phase * 2.17)) * pressure * exp(-t / (decay * .38))
        action = 0.
        for at, level in ((.014, .31), (.038, .17)):
            if t >= at:
                x = t - at
                action += level * ((fast - mid) + .35 * sin(tau * metal * x)) * exp(-x / .009)
        direct = tanh((shock + bark + pressure_wave + action) * 1.35)
        reflected = sum(signal[i - delay] * gain for delay, gain in reflections if i >= delay)
        air = (mid - low) * echo * 1.4 * exp(-t / (decay * .8))
        signal[i] = (direct + reflected + air) * min(1., (length - t) * 32)
    write(name, signal)


# Each mechanical sound has a contact sequence, resonance and broadband handling texture.
# Offsets correspond to the individual mechanism inside the animation cue.
MECHANICS = {
    'draw': [(.0, .34), (.047, .71), (.09, .41)],
    'holster': [(.0, .26), (.069, .41)],
    'release': [(.0, .84), (.023, .42)],
    'out': [(.0, .35), (.035, .66), (.087, .34)],
    'in': [(.0, .45), (.022, 1.), (.056, .28)],
    'rack': [(.0, .72), (.045, .48), (.10, 1.), (.136, .38)],
    'bolt_open': [(.0, .82), (.04, .56), (.10, .44)],
    'bolt_close': [(.0, .34), (.043, 1.), (.077, .57)],
    'thread': [(.0, .42), (.038, .51), (.076, .38)],
    'switch': [(.0, .74), (.025, .48)],
    'dry': [(.0, 1.), (.018, .22)],
    'zoom': [(.0, .60), (.03, .44)],
    'inspect': [(.0, .27), (.055, .38)],
    'aim': [(.0, .23), (.037, .28)],
    'shell': [(.0, .42), (.055, .90), (.081, .4)],
    'pin': [(.0, .38), (.055, .84), (.089, .52)],
    'throw': [(.0, .32), (.074, .64)],
    'slash': [(.022, .45), (.067, .53)],
    'stab': [(.01, .66), (.041, .72)],
    'hit': [(.0, 1.), (.041, .45)],
}


def mechanism(name, cue, metal, weight, seed):
    rng = Random(seed)
    impacts = MECHANICS[cue]
    duration = impacts[-1][0] + (.12 if cue in ('rack', 'bolt_open', 'bolt_close') else .09)
    signal = []
    slow = fast = 0.
    soft = cue in ('draw', 'holster', 'inspect', 'aim', 'throw', 'slash', 'stab')
    for i in range(int(duration * RATE)):
        t = i / RATE
        n = rng.uniform(-1, 1)
        slow += .06 * (n - slow)
        fast += .55 * (n - fast)
        texture = (fast - slow) * .28 + slow * .50
        rub = .31 * texture * sin(min(1., t / duration) * 3.14159) ** 2
        sample = rub * (2.2 if soft or cue == 'thread' else .6)
        for j, (at, level) in enumerate(impacts):
            x = t - at
            if x < 0: continue
            attack = min(1., x * (85 if soft else 3000))
            hz = metal * (1.0 + j * .13)
            ring = (sin(tau * hz * x) * .28 + sin(tau * hz * 1.67 * x) * .14) * exp(-x * (75 + 15 * j))
            click = (n - slow) * .58 * exp(-x * (170 if not soft else 68))
            thud = sin(tau * (metal * .076 + 55) * x) * weight * .5 * exp(-x * 95)
            sample += attack * level * ((texture + thud) * exp(-x * 53) + (click + ring) * (.28 if soft else 1.))
        signal.append(tanh(sample) * min(1., (duration - t) * 120))
    write(name, signal, .72)


def boot(name, seed, strength, duration):
    rng = Random(seed)
    signal = []
    low = mid = fast = 0.
    for i in range(int(duration * RATE)):
        t = i / RATE
        n = rng.uniform(-1, 1)
        low += .035 * (n - low)
        mid += .16 * (n - mid)
        fast += .67 * (n - fast)
        heel = min(1, t * 1700) * exp(-t / .023)
        toe = max(0., t - .057) if t > .057 else 0.
        slap = min(1., toe * 900) * exp(-toe / .023)
        grit = (fast - mid) * (heel + .46 * slap) * .7
        body = (2.5 * low + sin(tau * (93 * t - 45 * t*t)) * .38) * (heel + .48 * slap)
        scuff = (mid - low) * .4 * sin(t / duration * 3.14159)**2
        signal.append((grit + strength * body + scuff) * min(1., (duration - t)*85))
    write(name, signal, .78)


def air_effect(name, seed, duration, attack, cutoff, impact=False):
    rng = Random(seed)
    fast = slow = 0.
    signal = []
    for i in range(int(duration * RATE)):
        t = i / RATE
        white = rng.uniform(-1, 1)
        fast += (white - fast) * (1 - exp(-tau * cutoff * exp(-2 * t / duration) / RATE))
        slow += .036 * (white - slow)
        x = t / attack
        air = (fast - slow) * x**3 * exp(3 - 3*x)
        if impact:
            air = .52 * air + (sin(tau * (162*t - 340*t*t)) * exp(-34*t) + white * exp(-120*t)) * min(1.,t*900)
        signal.append(air * min(1., (duration-t)*70))
    write(name, signal, .82)


def extra_effects():
    air_effect('utility_slash', 7300, .30, .095, 4600)
    air_effect('utility_stab', 7301, .21, .061, 2800)
    air_effect('utility_hit', 7302, .22, .074, 5200, True)
    blast('frag_detonate', (66, .72, 1.65, .26, .48, 880), 7400)
    blast('flash_detonate', (380, 1.8, .38, .062, .20, 3500), 7401)
    air_effect('smoke_detonate', 7402, .85, .12, 5500)
    for i, weapon in enumerate(('frag','flash','smoke')):
        mechanism(f'{weapon}_bounce', 'in', 900+i*310, .68, 7510+i)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    equipment = json.loads((ROOT / 'data/equipment.json').read_text())
    assert set(PROFILES) == {k for k, v in equipment.items() if v['slot'] in ('primary', 'secondary')}
    common = ['draw', 'holster', 'release', 'out', 'in', 'rack', 'dry', 'inspect', 'aim']
    for i, (weapon, profile) in enumerate(PROFILES.items()):
        for variant in range(3):
            blast(f'{weapon}_shot_{variant}', profile, 1000+i*19+variant)
        if weapon in ('quiet', 'carbine'):
            for variant in range(3):
                blast(f'{weapon}_suppressed_{variant}', profile, 3100+i*19+variant, True)
        extra = []
        if weapon in ('quiet', 'carbine'): extra += ['thread']
        if weapon in ('burst', 'economy_rifle'): extra += ['switch']
        if weapon in ('marksman', 'light_sniper', 'scatter'): extra += ['bolt_open', 'bolt_close']
        if weapon in ('scatter', 'auto_scatter'): extra += ['shell']
        if weapon in ('marksman', 'light_sniper', 'semi_sniper', 'g3sg1', 'scoped', 'optical'): extra += ['zoom']
        for j, cue in enumerate(common + extra):
            mechanism(f'{weapon}_{cue}', cue, profile[-1], profile[2], 4000+i*53+j)
    for i, weapon in enumerate(('utility','frag','flash','smoke','bomb')):
        for j, cue in enumerate(['draw', 'holster'] + (['slash', 'stab', 'hit'] if weapon == 'utility' else ['pin', 'throw'])):
            mechanism(f'{weapon}_{cue}', cue, 2100 + i*240, .7, 6200+i*29+j)
    for i in range(6):
        boot(f'run_{i}', 8500+i, .95 + .05*i, .19 + .01*(i%3))
    for i in range(3):
        boot(f'jump_{i}', 8600+i, .65, .15)
        boot(f'land_{i}', 8700+i, 1.5, .25)
    extra_effects()
    print(f'Rendered {sum(not p.name.startswith("._") for p in OUT.glob("*.wav"))} original audio files')


if __name__ == '__main__':
    main()
