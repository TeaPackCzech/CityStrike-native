"""Rebuild the CityStrike sample bank from the CC0 takes in field_sources.json.
Usage: python arsenal_audio.py <source-directory> <output-directory>
Requires numpy, scipy and soundfile. Supply each unmodified source as ID.mp3
or ID.wav according to its URL. The manifest pins exact bytes and cue names.
"""
import hashlib
import json
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt, resample_poly

RATE = 44100
source_dir, output = map(Path, sys.argv[1:])
output.mkdir(exist_ok=True, parents=True)
manifest = json.loads(Path(__file__).with_name('field_sources.json').read_text())
used = set()
bank = {}


@lru_cache(None)
def original(key):
    item = manifest['sources'][str(key)]
    path = source_dir / (str(key) + Path(item['src']).suffix)
    assert hashlib.sha256(path.read_bytes()).hexdigest() == item['sha256'], path
    data, rate = sf.read(path, always_2d=True)
    return data.mean(axis=1), rate


def cut(key, start, end, speed=1., low=60, high=None, fade=.016):
    used.add(key)
    data, rate = original(key)
    x = data[round(start*rate):round(end*rate)]
    x = resample_poly(x, RATE//10, round(rate*speed/10))
    x = sosfilt(butter(2, low, 'highpass', fs=RATE, output='sos'), x)
    if high:
        x = sosfilt(butter(2, high, fs=RATE, output='sos'), x)
    x[:16] *= np.linspace(0, 1, 16)
    n = min(len(x)//3, round(fade*RATE))
    x[-n:] *= np.linspace(1, 0, n)
    return x / abs(x).max()


def mix(*layers):
    # Each tuple is (delay in seconds, relative amplitude, recorded slice).
    x = np.zeros(max(round(t*RATE)+len(a) for t, gain, a in layers))
    for t, gain, a in layers:
        i = round(t*RATE)
        x[i:i+len(a)] += gain*a
    return x


def save(name, x, peak=.86, target=.125):
    # Control short-term loudness without flattening the late outdoor reflections.
    n = round(.04*RATE)
    ms = np.cumsum(np.pad(x*x, (n, n)))
    rms = np.sqrt((ms[n:] - ms[:-n]).max()/n)
    drive = np.clip(target/rms, .65/abs(x).max(), 1.65/abs(x).max())
    x = peak*np.tanh(drive*x)
    assert np.isfinite(x).all() and abs(x).max() > .1
    sf.write(output/(name+'.wav'), x, RATE, subtype='PCM_16')
    assert name not in bank
    bank[name] = sorted(used)
    used.clear()


# Preserve the recorded attack, with a tighter decay on compressed range takes.
# Start points within a tuple refer to separate single rounds of the same take.
def report(key, start, length, speed, decay, variant, dark=False):
    pos = start[variant] if isinstance(start, tuple) else start
    x = cut(key, pos, pos+length, speed, 43, 5600 if dark else None, min(.11, length*.27))
    return x * np.exp(-decay * np.maximum(np.arange(len(x))/RATE-.035, 0))


# Main take, secondary body/reflection, mix ratio, mechanical pitch.
m16 = (187677, (.021,1.743,3.225), .70, 1., 2.1)
scar = (231245, (.640,5.962,8.009), 1.14, 1., 1.2)
glock = (828786,.003,.48,1.,6.)
usp = (734062,.039,.49,1.,2.)
magnum = (231248,2.012,.62,1.,2.)
mp7 = (732250,0,.62,1.,3.)
sig = (828790,(.016,.765,1.46),.59,1.,2.)
hk = (725696,(.028,.128,.218),.072,1.,3.)
g36 = (196400,0,.72,1.,3.)
garand = (386842,0,.75,1.,2.1)
m4 = (737569,.029,.81,1.,6.1)
ak = (351778,5.251,.89,1.,2.7)
shotgun = (257963,.026,1.1,1.,1.4)
nine = (427592,.121,.62,1.,2.4)
small = (734061,.035,.47,1.,2.8)
sniper = (351777,2.002,1.25,1.,.85)


def pitched(take, speed):
    return (*take[:3], speed, take[4])


guns = {
    'burst': (glock, nine, .54, 1.11),
    'quiet': (usp, pitched(glock,.87), .37, .98),
    'service': (nine, pitched(small,.91), .76, 1.045),
    'heavy': (magnum, (734055,.027,.69,.86,1.4), .92, .825),
    'precision_pistol': ((427598,.026,.64,1.14,3.), small, .62, 1.21),
    'dual': (small, (159704,.161,.40,1.08,2.), .78, 1.155),
    'micro': ((257874,(.106,.302,.492),.158,1.1,3.), pitched(usp,1.12), .56, 1.12),
    'silent_smg': (mp7, pitched(sig,1.15), .42, 1.185),
    'compact': ((201667,(0,.077,.155),.069,1.,3.), pitched(nine,1.09), .6, 1.035),
    'ump45': ((740897,.005,.77,.94,5.), pitched(usp,.89), .73, .93),
    'p_dw': ((740896,(.037,.103,.162),.055,1.,3.), pitched(glock,1.19), .46, 1.08),
    'assault': (ak, pitched(scar,.93), .68, .87),
    'carbine': (m4, m16, .89, 1.02),
    'galil': (pitched(m16,.91), pitched(ak,1.14), .48, .945),
    'economy_rifle': (pitched(hk,1.09), pitched(g36,1.04), .88, 1.1),
    'optical': (pitched(g36,.96), pitched(m16,1.13), .76, .985),
    'scoped': (pitched(m16,1.07), pitched(m4,.88), .51, .915),
    'machinegun': ((725798,(.040,.139,.208),.062,.94,3.), pitched(scar,1.075), .73, .81),
    'scatter': ((159705,.095,1.09,.92,1.3), pitched(shotgun,.89), .95, .88),
    'auto_scatter': (shotgun, (386758,.015,.44,1.04,2.), .69, 1.01),
    'light_sniper': ((182051,0,.98,1.12,1.6), garand, .8, 1.06),
    'semi_sniper': (pitched(garand,1.04), pitched(g36,.86), .61, .955),
    'marksman': (pitched(sniper,.84), pitched(scar,.76), .93, .78),
    'g3sg1': (scar, pitched(garand,.85), .8, .89)
}
silenced = {
    'quiet': ((827945,.016,.53,.98,2.), sig, .49, .98),
    'carbine': (pitched(mp7,.91), (737570,.007,.75,1.08,5.3), .31, 1.02)
}


def firing(weapon, spec, cue):
    main, body, amount, pitch = spec
    soft = cue == 'suppressed' or weapon == 'silent_smg'
    for i, speed in enumerate((1., .976, 1.023)):
        crack = report(*pitched(main, main[3]*speed), i)
        tail = report(*pitched(body, body[3]/speed), i, soft)
        layers = [(0,1.,crack), ((.003,.005,.002)[i],amount,tail)]
        if weapon not in ('scatter','light_sniper','marksman'):
            layers.append((.04/speed, .34 if soft else .115, cut(827946,0,.086,pitch*speed)))
        if weapon == 'marksman':
            layers.append((.022,.52,report(737570,.008,1.75,.78,2.,i,True)))
        save(f'{weapon}_{cue}_{i}', mix(*layers), .96, .29 if weapon in ('marksman','scatter','heavy') else .24)


for name, spec in guns.items():
    firing(name, spec, 'shot')
for name, spec in silenced.items():
    firing(name, spec, 'suppressed')

# Build each action separately, so pausing or cancelling a reload never
# schedules a future magazine impact. Recorded slide, latch, spring and pouch.
def handling(name, pitch, index):
    pistol = index < 6
    auto = index in range(6,11)
    pump = name in ('scatter','auto_scatter')
    p = pitch
    latch = [(448988,.026,.1), (827946,0,.085), (94122,.118,.24),
             (351777,.738,.91), (351778,3.257,3.43)][index%5]
    grip = [(736383,.19,.53), (351778,.53,.9), (736383,.28,.59)][index%3]
    slide = [(500294,.195,.51), (679878,.09,.53), (351778,4.31,4.72),
             (737219,.012,.36), (386741,.04,.3)][index%5]

    def c(take, scale=1.):
        return cut(*take, p*scale, 95)

    def cue(action, base, *layers):
        save(name+'_'+action, mix((0,1,base), *layers), .92,.167)

    cue('draw', c(grip,1.2), (.075,.55,c(latch)))
    cue('aim', c((736383,.21,.46),1.4))
    cue('inspect', c((351778,.46,.88)), (.125,.31,c(latch,.93)))
    cue('holster', c((736383,.22,.68),1.12), (.147,.39,c((159704,3.025,3.18))))
    cue('dry', c((159704,3.025,3.19)), (.009,.47,c(latch,1.07)))
    cue('release', c(latch,1.07), (.033,.45,c((351778,1.32,1.428))))
    if name == 'machinegun':
        cue('out', c((737219,.015,.39)), (.13,.56,c((315753,.26,.56))))
        cue('in', c((737219,.455,.78)), (.012,.69,c((139001,.03,.36))))
    elif pump:
        cue('out', c((159705,1.449,1.83)))
        cue('in', c((159705,2.799,3.19)))
        cue('shell', c((108793,.093,.37)), (.077,.8,c((145209,1.226,1.58))))
    else:
        drag = (386741,.044,.275) if pistol else (679878,.092,.314) if auto else (351778,1.319,1.697)
        cue('out', c(drag), (.048,.52,c((736383,.217,.52),1.17)), (.071,.33,c(latch,.82)))
        seat = (679878,.335,.586) if pistol else (351778,2.92,3.224)
        cue('in', c(seat), (.066 if pistol else .106,.71,c(latch)), (.018,.53,c((736383,.326,.56))))
    if pump:
        cue('rack', c((200966,.128,.851),1.33))
    elif pistol:
        cue('rack', c((500294,.198,.522),1.48), (.112,.79,c((827946,0,.086))))
    elif name in ('assault','galil'):
        cue('rack', c((351778,4.316,4.736)), (.108,.41,c(latch)))
    else:
        cue('rack', c(slide,1.15), (.136,.84,c((737219,.482,.68),1.19)))
    if name == 'scatter':
        cue('bolt_open', c((159705,1.449,1.84)), (.012,.6,c((200966,.13,.414))))
        cue('bolt_close', c((159705,2.791,3.28)), (.01,.65,c((200966,.44,.82))))
    if name in ('light_sniper','marksman'):
        cue('bolt_open', c((351777,.575,.961)), (.082,.56,c((737219,.017,.26))))
        cue('bolt_close', c((351777,1.142,1.535)), (.11,.6,c((737219,.489,.72))))
    if name in ('marksman','light_sniper','semi_sniper','optical','scoped','g3sg1'):
        cue('zoom', c((139001,.05,.215),1.23), (.047,.61,c(latch)))
    if name in ('quiet','carbine'):
        cue('thread', c((386741,.04,.18),.8), (.02,.6,c((139001,.15,.28))))
    if name in ('burst','economy_rifle'):
        cue('switch', c(latch), (.035,.8,c((448988,.027,.1),1.2)))


for i,(weapon,spec) in enumerate(guns.items()):
    handling(weapon,spec[-1],i)

for name,p in [('flash',1.17),('frag',.92),('smoke',1.02),('bomb',.83),('utility',1.09)]:
    def item(action, take, *extra):
        save(name+'_'+action, mix((0,1.,cut(*take,p)),*extra))
    item('holster',(736383,.188,.653),(.112,.48,cut(67605,.03,.23,p)))
    if name=='utility':
        item('draw',(259556,1.265,1.86),(.01,.58,cut(736383,.2,.52)))
        item('slash',(344408,.218,.651),(.09,.37,cut(259556,2.415,2.775)))
        item('stab',(259559,.173,.615),(.018,.85,cut(344408,.184,.623,1.4)))
        item('hit',(259559,1.035,1.417),(.02,.74,cut(346693,.781,1.16)))
        continue
    item('draw',(736383,.14,.56),(.105,.5,cut(336562,.037,.27,p)))
    item('pin',(351778,1.315,1.596),(.062,.57,cut(336562,.196,.38,p)))
    item('throw',(344408,.181,.635),(.023,.58,cut(351778,.52,.888,p)))
    if name!='bomb':
        item('bounce',(337233,1.355,1.69),(.013,.75,cut(166509,0,.23,p)))
save('frag_detonate',mix((0,1,cut(67470,0,1.17)),(.009,.65,cut(231245,.64,2.06,.69))))
save('flash_detonate',mix((0,1,cut(414515,.292,.54)),(.005,.62,cut(187677,.022,.62,1.25))))
save('smoke_detonate',mix((0,1,cut(414515,.29,.47,.74)),(.048,.44,cut(367125,0,2.11,.88,fade=.39))))

# Boot impacts and sole scuffs on paving. Keep left/right pairs from a run.
for i, (paving, shoe) in enumerate(zip((.624,1.043,1.392,1.816,2.59,2.998),
                                     (1.372,1.826,2.3,2.739,3.188,3.587))):
    save(f'run_{i}',mix((0,1,cut(273116,paving-.036,paving+.254,1.06,78)),
                        (.006,.6,cut(273117,shoe-.031,shoe+.227,.95)),
                        (.041,.24,cut(351778,.537,.83,1.21+i*.027))),.91,.182)
for i,t in enumerate((.683,1.232,2.355)):
    p = (.99,1.05,.94)[i]
    save(f'jump_{i}',mix((0,.8,cut(219673,t-.035,t+.226,p)),
                         (.042,1,cut(736383,.18,.58,p)),(.062,.39,cut(351778,.46,.88,p))))
    save(f'land_{i}',mix((0,1,cut(346693,.774,1.294,p)),
                         (.009,.88,cut(219673,t-.039,t+.34,p)),
                         (.048,.61,cut(166509,0,.31,p)),(.063,.26,cut(315753,.257,.6,p))),.94,.214)
assert bank == manifest['cues']
print('Verified and rendered',len(bank),'cues from',len(set().union(*bank.values())),'recordings')
