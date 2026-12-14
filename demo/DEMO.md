# Papa Georgios — live demo guide (portfolio extension)

> The graded CS 488 deliverables (`sql/Papa_Georgios.sql`, `tests/business_rule_tests.sql`,
> ERD, fact sheet) are **unchanged**. Everything in `demo/` + `dashboard/` + the 3D page was
> added afterwards as a portfolio extension. All restaurant data is **fictional/synthetic**.

## Option A — one command (Docker, recommended for recruiters)

Prerequisite: [Docker Desktop](https://www.docker.com/products/docker-desktop/) (Windows/macOS/Linux).

```powershell
docker compose up --build
```

- Dashboard: http://localhost:8501
- SQL browser (Adminer): http://localhost:8080 — server `db`, user `root`, password `demo_only`
  (local demo only; override with `DB_PASS` in a local `.env`)
- Stop: `docker compose down` · Reset data: `docker compose down -v`

Init order on first boot: `01_schema.sql` → `02_views.sql` → `03_seed.sql`.

## Option B — your own MySQL 8.0+ (no Docker)

```powershell
# PowerShell-safe piping (the < redirection in README is cmd.exe syntax):
Get-Content sql\Papa_Georgios.sql | mysql -u root -p
Get-Content demo\views.sql       | mysql -u root -p
Get-Content demo\seed_demo.sql   | mysql -u root -p
streamlit run dashboard\app.py   # fallback preview if DB_* env vars are unset
```

## Try a trigger live (Adminer or mysql client)

```sql
-- Expired sushi cert must be REJECTED:
INSERT INTO preparation_assignment VALUES (900, 103, 104, '2026-10-14 18:10:00');
-- -> ERROR 1644: certified dishes need a chef with current certificates

-- Stock crossing the reorder threshold OPENS an alert automatically:
UPDATE supply SET stock_quantity = 5 WHERE supply_id = 101;
SELECT * FROM v_open_stock_alerts;

-- Loyalty: demo/order_201.sql creates + pays fresh order 201 and calls the
-- real procedure (105: 16 + 21 = 37). Seed orders 101-105 already have
-- events, so awarding them again is correctly rejected.
mysql -u root -p pg_restaurant < demo/order_201.sql
```

## 3D floor plan

Open `demo/3d/index.html` in a browser (needs internet once for the three.js CDN),
or serve the folder: `python -m http.server 8000` → http://localhost:8000/demo/3d/
Press **Advance pipeline** to walk orders through MAKING → BAKING → PREPARING → ON_THE_WAY.

Live feed: export the kitchen board into `demo/3d/orders.json`:

```sql
SELECT order_id, stage_code FROM v_latest_order_stage ORDER BY order_id;
-- plus a "table" number per order; save as JSON array next to index.html
```

## Blender flythrough (optional, no account needed)

Requires Blender 4.3+ (`blender.exe` on PATH or full path). Builds a procedural
restaurant and animates a camera sweep:

```powershell
& "C:\Program Files\Blender Foundation\Blender 4.3\blender.exe" -b --python demo\blender_flythrough.py
& "C:\Program Files\Blender Foundation\Blender 4.3\blender.exe" -b --python demo\blender_flythrough.py -- --render flythrough\frame_
ffmpeg -framerate 30 -i flythrough\frame_%04d.png -c:v libx264 demo\flythrough.mp4
```

## Files

| Path | What |
|---|---|
| `demo/seed_demo.sql` | Fictional demo data (IDs 101+), payments/loyalty computed to satisfy the procedure |
| `demo/generate_demo_seed.py` | Regenerates the seed (run from repo root: `python demo/generate_demo_seed.py`) |
| `demo/views.sql` | Read-only analytics views (`v_order_totals`, `v_revenue_by_item`, …) |
| `demo/3d/` | three.js floor plan + kitchen board |
| `demo/blender_flythrough.py` | Procedural Blender scene/camera (headless render) |
| `demo/OBS_SCRIPT.md` | 3-minute recruiter video shot list |
| `dashboard/` | Streamlit KPI dashboard (MySQL live or labelled fallback) |
| `docker-compose.yml` | db + Adminer + dashboard, localhost-only |
