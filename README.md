# One stop or two? F1 tyre strategy from real race data

Every pit stop costs about 20 seconds, but old tyres make every lap slower. When is a second stop worth it?

![Strategy by race](charts/strategy_by_race.png)

## What it found
- **Tyre wear is hidden in the raw data.** In Hungary, lap times hardly changed as tyres aged (-0.002 s per lap), because the car gets faster as it burns fuel. Separating the two shows wear of about **0.05 s per lap, every lap**.
- **Hungary 2025 was close to a coin flip.** One stop and two stops each won 50% of 5,000 simulated races. In the real race, Norris (one stop) beat Piastri (two) by 0.698 s.
- **The model matches what most drivers did in 13 of 18 races.** Always guessing one stop gets 11. The three races with the most safety car laps (Dutch, Emilia Romagna, Miami) were all misses, which makes sense: a safety car makes stopping cheaper, and the model ignores that.

![Tyre wear](charts/tyre_wear.png)
![Hungary simulation](charts/hungary_simulation.png)

## How it works
| Step | File | Tools |
|---|---|---|
| Load 479 JSON files into a database (26,692 laps) | `1_load_data.py` | Python, SQLite |
| Keep only laps that show real pace, measure pit stops | `sql/` | SQL (CTEs, window functions) |
| Separate tyre wear from fuel with a regression | `2_tyre_wear.ipynb` | Python, pandas, statsmodels |
| Compare strategies for every dry race, simulate Hungary | `3_strategy.R` | R, ggplot2 |

The database is included, so you can start at step 2. Python: pandas, matplotlib, statsmodels, jupyter. R: dplyr, ggplot2, sandwich, MASS.

**A data problem worth knowing about:** the source's stint counter gave 4-5 stops per driver in Canada. I count a stop only when the tyre type changes or the tyre age drops (`sql/stops_made.sql`).

## Limits
- The model uses laps from the same race it explains, so it is hindsight, not a forecast.
- It ignores traffic, safety cars, soft tyres and tyre temperature, and assumes wear grows at a steady rate.
- Singapore's wear estimate came out negative, so that result should not be trusted even though the answer matches.
- Left out: three races where wet-weather tyres were used, Monaco and Qatar (2025 rules set the number of stops), and Mexico City (too little variety to separate the effects).

## Data
[TracingInsights 2025](https://github.com/TracingInsights/2025), Apache 2.0, built from official F1 timing with FastF1. This project is not affiliated with Formula 1.
