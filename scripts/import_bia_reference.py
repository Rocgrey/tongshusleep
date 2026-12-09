"""Convert the supplied BIA Sheet1 to a bundled, attributed reference catalog.

Usage: python3 scripts/import_bia_reference.py /path/to/BIA参数说明.xlsx
Only public parameter descriptions are exported; no personal data is read.
"""
import json
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
import zipfile

NS = {"s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
METRICS = {
    "BMI": "bmi", "bmr_kcal": "bmrKcal", "body_cell_mass_index": "bodyCellMassIndex",
    "body_cell_mass_kg": "bodyCellMassKg", "body_fat_kg": "bodyFatKg",
    "body_fat_percentage": "bodyFatPercentage", "body_water_kg": "bodyWaterKg",
    "body_Water_percentage": "bodyWaterPercentage", "bone_mass_kg": "boneMassKg",
    "ecw_kg": "ecwKg", "icw_kg": "icwKg", "extracellular_mass_kg": "extracellularMassKg",
    "fat_free_mass_kg": "fatFreeMassKg", "ideal_weight_kg": "idealWeightKg",
    "impedance_ohm": "impedanceOhm", "intracellular_mass_kg": "intracellularMassKg",
    "muscle_mass_kg": "muscleMassKg", "na_k_ratio": "naKRatio",
    "phase_angle_deg": "phaseAngleDeg", "protein_factor": "proteinFactor",
    "protein_kg": "proteinKg", "visceral_fat_leve": "visceralFatLevel",
}


def extract(path):
    with zipfile.ZipFile(path) as archive:
        strings = ["".join(si.itertext()) for si in ET.fromstring(archive.read("xl/sharedStrings.xml")).findall("s:si", NS)]
        sheet = ET.fromstring(archive.read("xl/worksheets/sheet1.xml"))
    catalog, current = {}, None
    for row in sheet.findall("s:sheetData/s:row", NS):
        cells = {}
        for cell in row.findall("s:c", NS):
            value = cell.find("s:v", NS)
            if value is not None:
                column = "".join(c for c in cell.attrib["r"] if c.isalpha())
                cells[column] = (strings[int(value.text)] if cell.get("t") == "s" else value.text).strip()
        if cells.get("C") in METRICS:
            current = {"explanation": cells.get("I", ""), "generalAdvice": cells.get("K", "") if not cells.get("E") else "", "bands": []}
            catalog[METRICS[cells["C"]]] = current
        if current is not None and cells.get("E"):
            current["bands"].append({"label": cells["E"].replace("（包含）", ""),
                                     "conclusion": cells.get("J", ""), "advice": cells.get("K", "")})
    assert len(catalog) == 22
    # Requested semantic correction: the source's low Na/K row describes balance.
    # Preserve that literal text separately instead of silently losing provenance.
    low_ratio = catalog["naKRatio"]["bands"][0]
    catalog["naKRatio"]["sourceNote"] = "钠钾比偏低档原文：" + low_ratio["conclusion"] + "。该行语义错位，主卡按需求归位；设备比值不等于血液钠钾检测。"
    low_ratio["conclusion"] = "可能钾摄入偏高，但无直接健康危害。"
    return catalog


if __name__ == "__main__":
    target = Path(__file__).resolve().parents[1] / "sleeptongshu/BIAReferenceCatalog.json"
    target.write_text(json.dumps(extract(sys.argv[1]), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
