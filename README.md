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
streamlit run dashboard\app.py
```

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

## Tests

`tests/business_rule_tests.sql` holds **61 accept/reject cases** for the rules above — **61/61 PASS**, verified locally on MySQL and re-run by GitHub Actions on every push ([CI workflow](.github/workflows/ci.yml)). The test file inserts its own sample data, so run it against a test server:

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
demo/                              portfolio extension: seed, views, dashboard guide, 3D, Blender, OBS script
dashboard/                         Streamlit KPI dashboard (reads demo views; labelled fallback without a DB)
docker-compose.yml                 one-command demo: MySQL + Adminer + dashboard (localhost only)
.github/workflows/ci.yml           schema build + 61 tests on every push / PR
```

## Design notes

- **3NF:** every non-key column depends on the whole key and nothing else. For example, `order_rating` reaches the customer through the order instead of storing `customer_id` a second time.
- **Bridge tables** handle the many-to-many relationships, such as employees and certifications, vendors and supplies, and items and their sizes.
- **Out of scope:** refunds and redeeming the $10 coupon at checkout. The case study only asks for the coupon to be issued.
- **One known limit:** MySQL can't require an order to have at least one line, because the order row has to exist before its lines are added. That rule is documented in the fact sheet instead.

## Author

Joyeb Kashyeb, Computer Science and Mathematics, Jacksonville State University · [joyebkashyeb.com.np](https://joyebkashyeb.com.np)

MIT licensed — see [`LICENSE`](LICENSE).
