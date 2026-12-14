-- Papa Georgios scale indexes + EXPLAIN benchmark (portfolio extension).
-- Run AFTER demo/scale_generate.py output is loaded (demo/scale_load.sql).
-- Protocol: (A) EXPLAIN the benchmark queries BEFORE indexes -> expect full
-- scans (type=ALL) on customer_order / payment. (B) Run the CREATE INDEX
-- block. (C) Re-run the same EXPLAINs -> expect range/ref lookups. Paste the
-- two outputs into the PR/commit notes; numbers here are NOT pre-claimed.
-- All indexes are secondary (the graded core keeps PKs + FK auto-indexes);
-- DROP/CREATE is idempotent-safe: drop-if-exists via index_name check is
-- omitted for readability -- run the DROP block first if re-running.
USE pg_restaurant;

-- =====================================================================
-- A) Benchmark queries -- EXPLAIN BEFORE indexes (run first)
-- =====================================================================
-- Q1: paid revenue in a date range (the dashboard's hottest filter shape).
EXPLAIN SELECT DATE(o.order_timestamp) AS day, COUNT(*) AS orders, SUM(p.amount) AS paid
FROM customer_order o JOIN payment p ON p.order_id = o.order_id
WHERE o.order_timestamp >= '2026-10-01 00:00:00' AND o.order_timestamp < '2026-11-01 00:00:00'
GROUP BY DATE(o.order_timestamp);

-- Q2: one customer's order history (customer-facing lookup).
EXPLAIN SELECT order_id, order_timestamp FROM customer_order
WHERE customer_id = 1500 ORDER BY order_timestamp DESC LIMIT 20;

-- Q3: payments by method in a window (finance reconciliation shape).
EXPLAIN SELECT payment_method, SUM(amount) AS total, COUNT(*) AS n FROM payment
WHERE payment_timestamp >= '2026-10-01 00:00:00' AND payment_timestamp < '2026-11-01 00:00:00'
GROUP BY payment_method;

-- Q4: item sales lookup (menu analytics entry point).
EXPLAIN SELECT SUM(quantity), SUM(quantity * unit_price_at_order)
FROM order_line WHERE menu_item_id = 101;

-- Q5: analytics day-part aggregation entry (order time drives the bucket).
EXPLAIN SELECT HOUR(order_timestamp) AS hr, COUNT(*) FROM customer_order
WHERE order_timestamp >= '2026-10-01 00:00:00' AND order_timestamp < '2026-11-01 00:00:00'
GROUP BY HOUR(order_timestamp);

-- =====================================================================
-- B) Secondary indexes (the "after" state)
-- =====================================================================
-- Time-range + customer indexes for the two fact tables, plus the
-- order_line item lookup. order_line.order_id already gets an index from
-- its FK, so it is intentionally not duplicated here.
DROP INDEX IF EXISTS idx_co_order_ts ON customer_order;
DROP INDEX IF EXISTS idx_co_customer_ts ON customer_order;
DROP INDEX IF EXISTS idx_pay_ts_method ON payment;
DROP INDEX IF EXISTS idx_ol_item ON order_line;

CREATE INDEX idx_co_order_ts      ON customer_order (order_timestamp);
CREATE INDEX idx_co_customer_ts   ON customer_order (customer_id, order_timestamp);
CREATE INDEX idx_pay_ts_method    ON payment (payment_timestamp, payment_method);
CREATE INDEX idx_ol_item          ON order_line (menu_item_id);

-- Covering bonus for Q1/Q5 shapes: (order_timestamp, customer_id) is already
-- served left-to-right by idx_co_order_ts for range scans; the composite
-- idx_co_customer_ts serves Q2 without touching the table for the key part.

-- =====================================================================
-- C) Re-run A) EXPLAINs -- expect type=range/ref, rows << table size
-- =====================================================================
-- (Paste the five EXPLAIN outputs from A and C side by side when reporting.)
SHOW INDEX FROM customer_order;
SHOW INDEX FROM payment;
SHOW INDEX FROM order_line;
