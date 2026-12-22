"""The surveyed pond is the southern limit of the playable city.

Keep the original promenade clear, including its 2.44 m walkable deck. The
geometry is offset slightly into the water and affects players only.
"""
from pathlib import Path
import json
from shapely.geometry import LineString, shape
from shapely.geometry.polygon import orient

ROOT=Path(__file__).resolve().parents[2]


def water_region():
    pond=shape(json.loads((ROOT/'analysis/pond.json').read_text())['geometry'])
    park=json.loads((ROOT/'build/art/scene.json').read_text())['park']
    promenade=LineString(park).buffer(1.72,cap_style='round',join_style='round')
    region=pond.buffer(-.22).difference(promenade)
    assert region.is_valid and not region.is_empty
    return region


def rings():
    region=water_region()
    polygons=list(region.geoms) if region.geom_type=='MultiPolygon' else [region]
    for polygon in polygons:
        face=orient(polygon,sign=1)
        yield list(face.exterior.coords)
        for hole in face.interiors:yield list(hole.coords)
