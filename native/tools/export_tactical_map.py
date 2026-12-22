"""Plan view in Godot X/Z, derived from the same ČÚZK survey as Polička."""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[2]

def read(name):
    return json.loads((root / "analysis" / (name + ".json")).read_text())

def project(coords):
    return [[round(x, 2), round(-y, 2)] for x, y in coords]

def outlines(records):
    for record in records:
        geometry = record["geometry"]
        parts = geometry["coordinates"]
        for polygon in [parts] if geometry["type"] == "Polygon" else parts:
            yield project(polygon[0][:-1])

roads = []
for road in read("streets"):
    shape = road["geometry"]
    coords = shape["coordinates"]
    roads.extend(project(line) for line in ([coords] if shape["type"] == "LineString" else coords))
data = dict(boundary=project(read("koridor")["en"]), water=list(outlines([read("pond")])),
            buildings=list(outlines(read("buildings"))), roads=roads,
            attribution="© ČÚZK, CC BY 4.0")
(root / "native/data/policka_tactical.json").write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":"))+"\n")
