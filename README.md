# Papa Georgios Restaurant Database

![CI — schema + 61 business-rule tests](https://github.com/Kashyeb57/papa-georgios-restaurant-db/actions/workflows/ci.yml/badge.svg)

A MySQL database for a fictional pizza and sushi restaurant, Papa Georgios. I designed it from a written business case: an ERD in Crow's Foot notation, normalized to 3NF, and a SQL script that builds it and enforces the restaurant's rules — promotions, certified-dish staffing, reporting chains, price history, PG Card loyalty points and low-stock alerts, all enforced by the database itself, not by application code.

This was my final project for CS 488 (Database Systems) at Jacksonville State University, Fall 2026. After the course I extended it into a live, one-command demo (dashboard, 3D floor plan, seeded data, CI) without changing the graded schema or tests.

![Blender flythrough of the demo restaurant](demo/flythrough.gif)

*[Watch the full flythrough](demo/flythrough.webm) · [Interactive 3D floor plan](demo/3d/index.html) (open in a browser)*

![Papa Georgios ERD](erd/papa_georgios_erd.png)

## System architecture

![System architecture: MySQL core, demo views, dashboard, 3D and CI](docs/architecture.png)

The graded core (`sql/Papa_Georgios.sql` + `tests/business_rule_tests.sql`) is unchanged. Everything in `demo/` + `dashboard/` is a portfolio extension on top of it. All demo data is fictional.

## Quick start — live demo

**Option A — one command (Docker):**

```powershell
docker compose up --build
```

- Dashboard: http://localhost:8501 · SQL browser (Adminer): http://localhost:8080 (server `db`, user `root`, password `demo_only` — local demo only)
- Stop with `docker compose down`; reset data with `docker compose down -v`

**Option B — your own MySQL 8.0+ (no Docker):**

```powershell
Get-Content sql\Papa_Georgios.sql | mysql -u root -p
Get-Content demo\views.sql       | mysql -u root -p
Get-Content demo\seed_demo.sql   | mysql -u root -p
pip install -r dashboard\requirements.txt
$env:DB_HOST='127.0.0.1'; $env:DB_PORT='3306'; $env:DB_USER='root'; $env:DB_PASS='<your password>'; $env:DB_NAME='pg_restaurant'
streamlit run dashboard\app.py
```

Without the `DB_*` variables the dashboard shows the labelled fallback preview instead of live data.

Full walkthrough, including a live trigger demo (expired-cert rejection, low-stock alert): [`demo/DEMO.md`](demo/DEMO.md). Local MySQL verification script: `demo\run_local_verify.ps1` (rebuilds schema + views + seed, runs all 61 tests, reseeds).

![Dashboard preview (fallback mode, no database needed)](demo/dashboard-fallback.png)

## What the database covers

The design has 36 tables and 39 foreign keys, grouped into these areas (the colors match the ERD):

| Area | Tables |
|---|---|
| Staff (blue) | employee, job_role, employment_history, employee_supervisor, certification, employee_certification, degree, employee_degree, employee_schedule, pay_rate_history, time_entry, preparation_assignment, dish_certification |
| Menu (green) | menu_item, serving_size, menu_item_size, menu_price_history |
| Orders and promotions (orange) | customer, customer_order, order_line, order_stage, order_status_update, order_rating, promotion, promotion_item, order_promotion, order_line_promotion |
| Loyalty and payments (purple) | loyalty_membership, loyalty_event, loyalty_reward, payment |
| Inventory (gray) | supply_category, supply, stock_alert, vendor, vendor_supply |

## Business rules the database enforces

Keys and CHECK constraints handle the simple rules. The rest are handled by 32 triggers, two helper functions and one stored procedure:

- **Promotions:** a promotion only applies when the order date falls inside its start and end dates, and an item coupon only applies to the items it covers. The four kinds of deal (item coupon, whole-order discount, seasonal deal, manager's special) are stored in `promotion_category`.
- **Certified dishes:** cooks and chefs can make regular dishes, but a dish that needs a certification (like sushi) can only be made by a chef whose certificates are current on the prep date.
- **Staff:** the pay type has to match the role (managers and chefs are salaried, cooks, waiters and drivers are hourly), only hourly staff clock in, and shifts run between 10 AM and midnight.
- **Reporting chain:** assistant managers report to the manager, and chefs, waiters and drivers report to assistant managers. An employee can have more than one supervisor.
- **Prices:** each item size has one price at a time, and old prices are kept as history. Order lines store the price paid at the time of the order.
- **PG Card loyalty:** `award_loyalty_points` gives 1 point per whole dollar once an order is fully paid. At 100 points the member gets a $10 coupon and the balance goes back to 0.
- **Inventory:** when stock drops below its reorder threshold, a trigger opens a low-stock alert, and it resolves after restocking.
- **History:** foreign keys block deletes instead of cascading, so orders, payments and preparation records can't disappear by accident.

## Analytics layer

[`demo/analytics.sql`](demo/analytics.sql) turns the course schema into a data project: CTE and window-function queries over the demo views, CI-built on every push.

- **Revenue by day part** (`v_revenue_by_daypart`): lunch/afternoon/dinner/late buckets with revenue share and rank.
- **Customer repeat rate** (`v_customer_repeat`, `v_repeat_summary`): orders per customer, 2nd-order timing via `ROW_NUMBER`, headline repeat %.
- **Top items** (`v_top_items_revenue`): units, gross revenue, revenue share and cumulative share. Honest label: the schema stores no food cost, so this is revenue contribution, **not** profit margin — no cost is invented.
- **Promotion effect** (`v_promo_lift`, `v_promo_category_econ`): avg ticket/lines with vs without a discount, and discount share by deal category. Association, not causal proof.
- Plus worked examples E1–E5, including a trailing-7-day rolling revenue series (`LAG` + window `SUM`).

## Scale and indexes (100k orders)

[`demo/scale_generate.py`](demo/scale_generate.py) deterministically generates ~100k fictional orders (≈200k lines/payments, seed 42) honouring the real promo windows and menu prices; output `demo/scale_load.sql` is gitignored/regenerable. [`demo/scale_indexes.sql`](demo/scale_indexes.sql) is the benchmark script: five `EXPLAIN` queries run **before** adding secondary indexes on `customer_order(order_timestamp)`, `customer_order(customer_id, order_timestamp)`, `payment(payment_timestamp, payment_method)` and `order_line(menu_item_id)`, then re-run after. The graded core still ships only PK/FK indexes; these are a documented extension, not a rewrite.

## Tests

`tests/business_rule_tests.sql` holds **61 accept/reject cases** for the rules above — **61/61 PASS**, verified locally on MySQL and re-run by GitHub Actions on every push ([CI workflow](.github/workflows/ci.yml); the expected count is derived from the test file, not hard-coded). The test file inserts its own sample data, so run it against a test server:

```powershell
mysql -u root -p -t < tests/business_rule_tests.sql
```

## Repository layout

```
sql/Papa_Georgios.sql              the full build script (tables, keys, checks, triggers, procedure)
tests/business_rule_tests.sql      61 accept/reject tests for the rules above
erd/Papa_Georgios_ERD.mwb          MySQL Workbench model
erd/papa_georgios_erd.png          the ERD as an image
docs/Restaurant_Fact_Sheet.xlsx    business facts, rules, cardinalities and the 3NF review
docs/architecture.html             architecture diagram source (regen: python demo/capture_assets.py)
demo/analytics.sql                 CTE + window-function analytics (day part, repeat rate, top items, promo lift)
demo/scale_generate.py             deterministic ~100k-order generator (output gitignored)
demo/scale_indexes.sql             secondary indexes + EXPLAIN before/after benchmark
demo/init_dashboard_user.sql       read-only pg_dashboard user (dashboard no longer uses root)
demo/                              portfolio extension: seed, views, dashboard guide, 3D, Blender, OBS script
dashboard/                         Streamlit KPI dashboard, pinned deps (reads demo views; labelled fallback without a DB)
docker-compose.yml                 one-command demo: MySQL + Adminer + dashboard (localhost only)
.github/workflows/ci.yml           schema + views/seed/analytics build + tests on every push / PR
```

## Design notes

- **3NF:** every non-key column depends on the whole key and nothing else. For example, `order_rating` reaches the customer through the order instead of storing `customer_id` a second time.
- **Bridge tables** handle the many-to-many relationships, such as employees and certifications, vendors and supplies, and items and their sizes.
- **One known limit:** MySQL can't require an order to have at least one line, because the order row has to exist before its lines are added. That rule is documented in the fact sheet instead.

## Roadmap (deliberately not in the graded core)

These were scoped as a separate, reviewable next step rather than folded into the course schema:

- **AUTO_INCREMENT + `place_order` procedure:** migrate surrogate keys to `AUTO_INCREMENT` behind a compatibility view, and add one transactional procedure that writes order + lines + discounts atomically.
- **Finish the money flow:** tax, tips, refunds and coupon redemption at checkout, with the order total persisted on the order row (today totals are computed in `v_order_totals`). The case study only required coupon issuance, hence the current scope.
- **Cost-based margin:** add a real ingredient-cost table so "margin" can replace the revenue-share proxy in `v_top_items_revenue`.

## Author

Joyeb Kashyeb, Computer Science and Mathematics, Jacksonville State University · [joyebkashyeb.com.np](https://joyebkashyeb.com.np)

MIT licensed — see [`LICENSE`](LICENSE).
