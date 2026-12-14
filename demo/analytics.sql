-- Papa Georgios analytics layer (portfolio extension; read-only).
-- Run AFTER sql/Papa_Georgios.sql + demo/seed_demo.sql (or demo/scale_generate.py output).
-- Fintech/data-role style analysis with CTEs and window functions.
-- HONEST SCOPE NOTE: the base schema stores no per-item food cost, so "margin"
-- cannot be computed here. The ranking below is gross-revenue contribution
-- (revenue share), clearly labelled -- no cost is invented.
-- Requires: demo/views.sql (v_order_totals) loaded first for v_order_totals reuse.
USE pg_restaurant;

-- =====================================================================
-- 1) Revenue by day part (window functions: totals + share + rank)
-- =====================================================================
-- Day parts for a 10 AM-midnight restaurant: lunch 11-14, afternoon 14-17,
-- dinner 17-21, late 21-24, other (before 11).
CREATE OR REPLACE VIEW v_revenue_by_daypart AS
WITH dayparted AS (
    SELECT o.order_id,
           CASE
             WHEN HOUR(o.order_timestamp) >= 11 AND HOUR(o.order_timestamp) < 14 THEN 'lunch_11_14'
             WHEN HOUR(o.order_timestamp) >= 14 AND HOUR(o.order_timestamp) < 17 THEN 'afternoon_14_17'
             WHEN HOUR(o.order_timestamp) >= 17 AND HOUR(o.order_timestamp) < 21 THEN 'dinner_17_21'
             WHEN HOUR(o.order_timestamp) >= 21 THEN 'late_21_24'
             ELSE 'other_before_11'
           END AS daypart,
           t.amount_paid,
           t.gross_amount
    FROM customer_order o
    JOIN v_order_totals t ON t.order_id = o.order_id
),
agg AS (
    SELECT daypart,
           COUNT(*) AS orders,
           SUM(amount_paid) AS paid_revenue,
           SUM(gross_amount) AS gross_revenue,
           AVG(amount_paid) AS avg_paid_ticket
    FROM dayparted GROUP BY daypart
)
SELECT daypart, orders, paid_revenue, gross_revenue, avg_paid_ticket,
       ROUND(100 * paid_revenue / NULLIF(SUM(paid_revenue) OVER (), 0), 2) AS paid_revenue_share_pct,
       RANK() OVER (ORDER BY paid_revenue DESC) AS revenue_rank
FROM agg;

-- =====================================================================
-- 2) Customer repeat rate (CTEs + ROW_NUMBER for first/second order)
-- =====================================================================
CREATE OR REPLACE VIEW v_customer_repeat AS
WITH per_customer AS (
    SELECT customer_id,
           COUNT(*) AS order_count,
           SUM(amount_paid) AS total_paid,
           MIN(order_timestamp) AS first_order_at,
           MAX(order_timestamp) AS last_order_at,
           DATEDIFF(MAX(order_timestamp), MIN(order_timestamp)) AS tenure_days
    FROM v_order_totals GROUP BY customer_id
),
ranked AS (
    SELECT customer_id, order_timestamp,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY order_timestamp) AS order_seq
    FROM v_order_totals
),
second_orders AS (
    SELECT customer_id, order_timestamp AS second_order_at
    FROM ranked WHERE order_seq = 2
)
SELECT c.customer_id, c.order_count, c.total_paid, c.first_order_at, c.last_order_at, c.tenure_days,
       CASE WHEN c.order_count >= 2 THEN 1 ELSE 0 END AS is_repeat_customer,
       s.second_order_at,
       CASE WHEN s.second_order_at IS NOT NULL
            THEN DATEDIFF(s.second_order_at, c.first_order_at) END AS days_to_second_order
FROM per_customer c
LEFT JOIN second_orders s ON s.customer_id = c.customer_id;

-- Repeat-rate summary (one row): share of customers with 2+ orders.
CREATE OR REPLACE VIEW v_repeat_summary AS
SELECT COUNT(*) AS customers,
       SUM(CASE WHEN order_count >= 2 THEN 1 ELSE 0 END) AS repeat_customers,
       ROUND(100 * SUM(CASE WHEN order_count >= 2 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2)
         AS repeat_customer_pct,
       ROUND(AVG(order_count), 2) AS avg_orders_per_customer,
       ROUND(AVG(total_paid), 2) AS avg_customer_value
FROM v_customer_repeat;

-- =====================================================================
-- 3) Top items by revenue contribution ("margin proxy" -- see scope note)
-- =====================================================================
-- No food-cost column exists in the schema, so this is gross revenue share,
-- NOT profit margin. Cumulative share shows how concentrated revenue is.
CREATE OR REPLACE VIEW v_top_items_revenue AS
WITH item_agg AS (
    SELECT m.menu_item_id, m.item_name,
           SUM(l.quantity) AS units_sold,
           SUM(l.quantity * l.unit_price_at_order) AS gross_revenue
    FROM order_line l JOIN menu_item m ON m.menu_item_id = l.menu_item_id
    GROUP BY m.menu_item_id, m.item_name
)
SELECT menu_item_id, item_name, units_sold, gross_revenue,
       ROUND(100 * gross_revenue / NULLIF(SUM(gross_revenue) OVER (), 0), 2) AS revenue_share_pct,
       ROUND(100 * SUM(gross_revenue) OVER (ORDER BY gross_revenue DESC
              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
             / NULLIF(SUM(gross_revenue) OVER (), 0), 2) AS cumulative_share_pct,
       RANK() OVER (ORDER BY gross_revenue DESC) AS revenue_rank,
       DENSE_RANK() OVER (ORDER BY units_sold DESC) AS units_rank
FROM item_agg;

-- =====================================================================
-- 4) Promotion effect on order size (CTE flags + window averages)
-- =====================================================================
-- Compares orders with/without any applied discount. Association, not causal
-- proof: promos may be targeted at larger baskets. Labelled as such in docs.
CREATE OR REPLACE VIEW v_promo_lift AS
WITH flagged AS (
    SELECT t.order_id, t.customer_id, t.order_timestamp,
           t.gross_amount, t.discount_amount, t.amount_paid,
           CASE WHEN t.discount_amount > 0 THEN 'with_promo' ELSE 'no_promo' END AS promo_group,
           (SELECT COUNT(*) FROM order_line l WHERE l.order_id = t.order_id) AS line_count
    FROM v_order_totals t
),
agg AS (
    SELECT promo_group, COUNT(*) AS orders,
           AVG(gross_amount) AS avg_gross,
           AVG(amount_paid) AS avg_paid,
           AVG(discount_amount) AS avg_discount,
           AVG(line_count) AS avg_lines
    FROM flagged GROUP BY promo_group
)
SELECT promo_group, orders, avg_gross, avg_paid, avg_discount, avg_lines,
       ROUND(100 * orders / NULLIF(SUM(orders) OVER (), 0), 2) AS order_share_pct
FROM agg;

-- Per-category promo economics (which deal types actually get used, and for how much).
CREATE OR REPLACE VIEW v_promo_category_econ AS
WITH applied AS (
    SELECT pr.promotion_category, pr.promotion_type, pr.discount_kind,
           COUNT(*) AS applications,
           SUM(x.discount_applied) AS total_discount,
           AVG(x.discount_applied) AS avg_discount_per_use
    FROM promotion pr
    JOIN (SELECT promotion_id, discount_applied FROM order_promotion
          UNION ALL
          SELECT promotion_id, discount_applied FROM order_line_promotion) x
      ON x.promotion_id = pr.promotion_id
    GROUP BY pr.promotion_category, pr.promotion_type, pr.discount_kind
)
SELECT promotion_category, promotion_type, discount_kind, applications,
       total_discount, avg_discount_per_use,
       ROUND(100 * total_discount / NULLIF(SUM(total_discount) OVER (), 0), 2) AS discount_share_pct,
       RANK() OVER (ORDER BY total_discount DESC) AS discount_rank
FROM applied;

-- =====================================================================
-- Worked example queries (runnable SELECTs, not views)
-- =====================================================================
-- E1: Lunch vs dinner paid revenue (day-part story for a recruiter demo).
SELECT * FROM v_revenue_by_daypart ORDER BY paid_revenue DESC;

-- E2: Repeat customers only, best first.
SELECT customer_id, order_count, total_paid, days_to_second_order
FROM v_customer_repeat WHERE is_repeat_customer = 1 ORDER BY total_paid DESC;

-- E3: Headline repeat rate.
SELECT * FROM v_repeat_summary;

-- E4: Does promo usage concentrate revenue? Top 3 items cumulative share.
SELECT item_name, gross_revenue, revenue_share_pct, cumulative_share_pct
FROM v_top_items_revenue ORDER BY revenue_rank LIMIT 3;

-- E5: Running 7-day paid revenue sparkline data (LAG + rolling SUM window).
WITH daily AS (
    SELECT DATE(order_timestamp) AS order_day, SUM(amount_paid) AS paid
    FROM v_order_totals GROUP BY DATE(order_timestamp)
)
SELECT order_day, paid,
       LAG(paid) OVER (ORDER BY order_day) AS prev_day_paid,
       ROUND(100 * (paid - LAG(paid) OVER (ORDER BY order_day))
             / NULLIF(LAG(paid) OVER (ORDER BY order_day), 0), 2) AS day_change_pct,
       SUM(paid) OVER (ORDER BY order_day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS trailing_7d_paid
FROM daily ORDER BY order_day;
