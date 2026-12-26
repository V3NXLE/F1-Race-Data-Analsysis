"""Turn the TracingInsights 2025 race files into a SQLite database.

Get the source files first (about 480 small files):
    git clone --filter=blob:none --no-checkout --depth 1 https://github.com/TracingInsights/2025.git source
    cd source && git sparse-checkout set --no-cone '/*/Race/*/laptimes.json' && git checkout
"""
from pathlib import Path
import json, sqlite3, sys
import pandas as pd

HERE = Path(__file__).parent
SOURCE = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "source"
COLUMNS = {"drv": "driver", "team": "team", "lap": "lap", "time": "lap_time", "compound": "compound",
           "stint": "stint", "life": "tyre_age", "pos": "position", "status": "track_status",
           "pin": "pit_in", "pout": "pit_out", "iacc": "accurate", "wR": "rain", "lSD": "started_at"}

frames = []
for f in sorted(SOURCE.glob("*/Race/*/laptimes.json")):
    d = pd.DataFrame({new: json.loads(f.read_text())[old] for old, new in COLUMNS.items()})
    frames.append(d.assign(race=f.parts[-4].replace(" Grand Prix", "")))
laps = pd.concat(frames, ignore_index=True).replace("None", None)
for c in ("lap_time", "tyre_age", "position", "pit_in", "pit_out", "stint"):
    laps[c] = pd.to_numeric(laps[c])
for c in ("accurate", "rain"):
    laps[c] = laps[c].fillna(False).astype(int)
laps["is_in_lap"], laps["is_out_lap"] = laps.pit_in.notna().astype(int), laps.pit_out.notna().astype(int)

races = laps.groupby("race").agg(race_date=("started_at", "min"), total_laps=("lap", "max")).reset_index()
races["race_date"] = races.race_date.str[:10]
races = races.sort_values("race_date").reset_index(drop=True)
races.insert(0, "race_id", races.index + 1)
laps = laps.merge(races[["race", "race_id"]], on="race").drop(columns=["race", "started_at", "pit_in", "pit_out"])
assert not laps.duplicated(["race_id", "driver", "lap"]).any()

(HERE / "data").mkdir(exist_ok=True)
with sqlite3.connect(HERE / "data" / "f1_2025.db") as db:
    races.to_sql("races", db, if_exists="replace", index=False)
    laps.to_sql("laps", db, if_exists="replace", index=False)
    db.execute("CREATE UNIQUE INDEX IF NOT EXISTS lap_key ON laps (race_id, driver, lap)")
print(f"{len(races)} races, {laps.driver.nunique()} drivers, {len(laps):,} laps")
