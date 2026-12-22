"""Audit real frame times and the FHD quality settings in fhd_profiles.gd output.

Usage: python3 -B tests/check_fhd.py path/to/both [--require-120]
"""
import argparse
import json
import math
from pathlib import Path


def check(ok, message):
    if not ok:
        raise ValueError(message)


def evaluate(directory):
    report = json.loads((directory / 'report.json').read_text())
    check(not report['failures'], report['failures'])
    check(report['display_hz'] >= 119 and report['driver'] == 'metal', '120 Hz / Metal')
    expected = {(key, method) for key in ('city', 'promenade', 'city-repeat', 'spawn') for method in (1, 0)}
    results = []
    for sample in report['samples']:
        key, method, profile = (sample[k] for k in ('scene', 'method', 'profile'))
        check((key, method) in expected, f'duplicate or unknown sample {key}, method {method}')
        expected.remove((key, method))
        check(sample['size'] == [1920, 1080] and sample['msaa'] == 2, 'FHD / MSAA 4x')
        check(all(sample[k] for k in ('shadows', 'reflections', 'glow', 'ssao', 'fxaa')), 'effects')
        check(sample['vsync'] == 0 and sample['fps_limit'] == 0, 'uncapped test')
        check(math.isclose(sample['scale'], .9 if method == 1 else 1, abs_tol=1e-6), 'scale')
        check(sample['distance_m'] > 2 and 0 <= sample['mag'] < 30, 'movement and shooting')
        raw = json.loads((directory / f'{key}-{profile}-{method}.json').read_text())
        ms = raw['ms']
        check(len(ms) == sample['frames'] and all(0 < t < math.inf for t in ms), 'frame times')
        check(len(raw['gpu']) == len(raw['cpu']) == len(ms), 'missing GPU/CPU timings')
        events = raw.get('pipeline_events', [])
        for event in events:
            i = event['frame']
            check(0 <= i < len(ms) and abs(ms[i] - event['ms']) < .001, 'inconsistent compiler event')
        check(abs(max(ms) - sample['max_frame_ms']) < .001, 'worst frame mismatch')
        check(abs(sorted(raw['gpu'])[len(ms)//2] - sample['gpu_ms']) < .001, 'GPU median mismatch')
        fps = len(ms) * 1000 / sum(ms)
        slow = sorted(ms, reverse=True)[:math.ceil(len(ms) * .01)]
        low = len(slow) * 1000 / sum(slow)
        check(abs(fps - sample['mean_fps']) < .01 and abs(low - sample['one_percent_low']) < .01, 'FPS mismatch')
        on_time = sum(t <= 1000 / 120 for t in ms)
        results.append(dict(scene=key, scale=round(sample['scale'], 3), frames=len(ms),
                            fps=round(fps, 3), low=round(low, 3), worst_ms=max(ms),
                            on_time=on_time, late=len(ms)-on_time, gpu_ms=round(sample['gpu_ms'], 3),
                            compiled=sum(e['new'] for e in events) if 'pipeline_events' in raw else None))
    check(not expected, f'missing {expected}')
    return dict(version=report['version'], device=report['device'], intervals=results,
                mean_120=all(s['mean_fps'] >= 120 for s in report['samples']),
                every_frame_120=all(s['late'] == 0 for s in results))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--require-120', action='store_true')
    args = parser.parse_args()
    result = evaluate(args.directory)
    print(json.dumps(result, indent=2))
    if args.require_120 and not result['every_frame_120']:
        raise SystemExit(1)
