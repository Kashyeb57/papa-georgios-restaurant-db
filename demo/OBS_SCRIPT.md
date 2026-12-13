# OBS recording script — 3-minute recruiter demo (Joyeb performs this)

OBS Studio 33 is installed (`C:\Program Files\obs-studio\bin\64bit\obs64.exe`).
Record in **MKV** (crash-safe), then remux to MP4. 1920×1080 @ 30 fps, microphone
optional — a silent captioned cut works well too.

## Prep (before recording)

1. `docker compose up --build` (or your local MySQL + seed). Open:
   dashboard `localhost:8501`, Adminer `localhost:8080`, 3D page `demo/3d/index.html`.
2. OBS → Scene Collection: create scenes below. Sources: Display Capture (full screen)
   or Window Capture per app. Add a text source for captions per scene.
3. Settings → Output: Recording Format = `mkv`; Encoder = hardware if available (NVENC/QSV).

## Shot list (~3:00 total)

| Time | Scene | Do this on camera |
|---|---|---|
| 0:00–0:20 | **Repo intro** | GitHub README: point at ERD image, "36 tables, 39 FKs, normalized to 3NF". |
| 0:20–1:20 | **Dashboard** | Click each chart: revenue by item/day, promo usage, prep-by-employee, open alerts. Say: "every number is a live SQL view over the same schema". |
| 1:20–2:10 | **Triggers live** (Adminer) | Run the two DEMO.md snippets: expired-cert prep INSERT (error), stock drop (alert opens). Then `SELECT * FROM v_open_stock_alerts`. |
| 2:10–2:40 | **Tests** (terminal) | `docker compose exec db mysql -uroot -pdemo_only -t pg_restaurant < tests/business_rule_tests.sql` → land on **61/61 PASS**. |
| 2:40–3:00 | **3D outro** | 3D floor plan: drag-orbit once, press **Advance pipeline**, end on kitchen board. Caption: "github.com/Kashyeb57/papa-georgios-restaurant-db". |

## After recording

```powershell
# Remux MKV -> MP4 inside OBS: File > Remux Recordings (or ffmpeg -i in.mkv -c copy out.mp4)
# README-friendly looping WebM (~300 KB) + GIF:
ffmpeg -i demo.mp4 -c:v libvpx-vp9 -crf 31 -b:v 0 -an demo.webm
ffmpeg -i demo.mp4 -vf "fps=12,scale=800:-1:flags=lanczos,palettegen" palette.png
ffmpeg -i demo.mp4 -i palette.png -lavfi "fps=12,scale=800:-1:flags=lanczos[x];[x][1:v]paletteuse" demo.gif
```

Put the WebM/GIF at the **top of the README** (below the title) — autoplay is the
single highest-ROI recruiter tweak. Keep the MP4 as the shareable artifact.

## Honesty captions (burn into video + README)

- "Fictional demo data — CS 488 final project, extended into a live demo after the course."
- "Dashboard/3D/seed are a portfolio extension; the graded schema, triggers and 61 tests are unchanged."
