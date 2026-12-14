# Papa Georgios — reproducible index benchmark (no numbers invented)

This file is the protocol + results sheet for `demo/scale_indexes.sql`.
Fill in the measured numbers once you run it locally; nothing below is
pre-claimed.

## Protocol

```powershell
# 1) fresh schema + small seed (menu/promos 101-103), then the 100k load
python demo/scale_generate.py --orders 100000 --customers 10000
mysql -u root -p < demo/scale_load.sql
# 2) BEFORE/AFTER EXPLAIN + EXPLAIN ANALYZE for Q1-Q5, index DDL, re-run
mysql -u root -p < demo/scale_indexes.sql
```

- Q1 paid revenue by day in a month window; Q2 one customer's history;
  Q3 payments by method in a window; Q4 item sales lookup;
  Q5 day-part aggregation entry.
- Section A runs plain `EXPLAIN` + `EXPLAIN ANALYZE` **before** indexes;
  section B creates the four secondary indexes (guarded, re-runnable);
  section C re-runs the same queries with `EXPLAIN ANALYZE`.
- Expected signature: `type=ALL` full scans before; range/ref lookups
  after; record `rows` examined and actual execution times.

## Results (fill in after your run)

| Query | Before (key / rows / ms) | After (key / rows / ms) |
|---|---|---|
| Q1 revenue by day (month) | _pending_ | _pending_ |
| Q2 customer history | _pending_ | _pending_ |
| Q3 payments by method (month) | _pending_ | _pending_ |
| Q4 item sales lookup | _pending_ | _pending_ |
| Q5 day-part counts (month) | _pending_ | _pending_ |

Machine, MySQL version, dataset size: _pending_.

## Methodology notes

- Median/p95 latency: re-run section C queries 5x each in a MySQL client
  and record each `actual time` line; report median and max.
- Index size overhead: note the `Index_length` delta from
  `SHOW TABLE STATUS` before/after.
- Concurrent checkout test: run two `award_loyalty_points` calls for the
  same order in parallel sessions; exactly one must succeed (the loser
  gets the duplicate-award SIGNAL).
