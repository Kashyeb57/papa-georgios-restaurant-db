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

-- E5: Running 7-CALENDAR-day paid revenue (cash basis via v_revenue_by_day).
-- RANGE over a numeric day index (TO_DAYS) so missing days still count as
-- days -- ROWS BETWEEN 6 PRECEDING would silently span >7 calendar days.
WITH daily AS (
    SELECT order_day, amount_paid AS paid, TO_DAYS(order_day) AS day_num
    FROM v_revenue_by_day
)
SELECT order_day, paid,
       LAG(paid) OVER (ORDER BY day_num) AS prev_day_paid,
       ROUND(100 * (paid - LAG(paid) OVER (ORDER BY day_num))
             / NULLIF(LAG(paid) OVER (ORDER BY day_num), 0), 2) AS day_change_pct,
       SUM(paid) OVER (ORDER BY day_num RANGE BETWEEN 6 PRECEDING AND CURRENT ROW) AS trailing_7d_paid
FROM daily ORDER BY day_num;

-- =====================================================================
-- 6) RFM customer segmentation (NTILE quintiles + rule CASE)
-- =====================================================================
-- Recency anchored at the dataset max order date (reproducible, unlike
-- CURDATE()). NOTE: on the 5-order demo seed every customer has 1 order, so
-- segments are degenerate there -- run against demo/scale_generate.py output
-- (100k orders, 10k customers) for meaningful quintiles. Synthetic-data
-- patterns are assumptions of the generator, not market findings.
CREATE OR REPLACE VIEW v_rfm_segments AS
WITH anchor AS (
    SELECT MAX(order_timestamp) AS max_ts FROM customer_order
),
rfm AS (
    SELECT t.customer_id,
           DATEDIFF((SELECT max_ts FROM anchor), MAX(t.order_timestamp)) AS recency_days,
           COUNT(DISTINCT t.order_id) AS frequency_orders,
           SUM(t.amount_paid) AS monetary_paid
    FROM v_order_totals t
    GROUP BY t.customer_id
),
scored AS (
    -- Recency is INVERTED vs the others: fewer days since last order = better,
    -- so it sorts DESC (5 = ~0 days ago). customer_id is a deterministic
    -- tiebreak so equal values never split quintiles arbitrarily run-to-run.
    SELECT customer_id, recency_days, frequency_orders, monetary_paid,
           NTILE(5) OVER (ORDER BY recency_days DESC, customer_id) AS r_quintile,      -- 5 = most recent
           NTILE(5) OVER (ORDER BY frequency_orders ASC, customer_id) AS f_quintile,   -- 5 = most frequent
           NTILE(5) OVER (ORDER BY monetary_paid ASC, customer_id) AS m_quintile       -- 5 = highest spend
    FROM rfm
)
SELECT customer_id, recency_days, frequency_orders, monetary_paid,
       r_quintile, f_quintile, m_quintile,
       CONCAT(r_quintile, f_quintile, m_quintile) AS rfm_score,
       CASE
         WHEN r_quintile = 5 AND f_quintile >= 4 THEN 'Champions'
         WHEN f_quintile = 5 AND m_quintile >= 4 THEN 'Loyal high-value'
         WHEN r_quintile >= 4 AND frequency_orders = 1 THEN 'New customers'
         WHEN r_quintile <= 2 AND f_quintile >= 3 THEN 'At risk (was frequent)'
         WHEN r_quintile = 1 THEN 'Dormant'
         ELSE 'Regular'
       END AS segment
FROM scored;

-- =====================================================================
-- 7) Market-basket pairs (support / confidence / lift, de-duplicated)
-- =====================================================================
-- One row per UNORDERED item pair (a.item_id < b.item_id). Support is a
-- share of orders containing both items; lift > 1 means co-occurrence above
-- independence. Item presence is order-level (quantity ignored) -- standard
-- basket definition. Meaningful only on the 100k scale load (see note above).
CREATE OR REPLACE VIEW v_market_basket AS
WITH order_items AS (
    SELECT DISTINCT order_id, menu_item_id FROM order_line
),
item_orders AS (
    SELECT menu_item_id, COUNT(*) AS orders_with_item FROM order_items GROUP BY menu_item_id
),
pairs AS (
    SELECT a.menu_item_id AS item_a, b.menu_item_id AS item_b, COUNT(*) AS pair_orders
    FROM order_items a
    JOIN order_items b ON b.order_id = a.order_id AND b.menu_item_id > a.menu_item_id
    GROUP BY a.menu_item_id, b.menu_item_id
),
totals AS (SELECT COUNT(DISTINCT order_id) AS total_orders FROM order_line)
SELECT p.item_a, ia.item_name AS item_a_name,
       p.item_b, ib.item_name AS item_b_name,
       p.pair_orders,
       ROUND(p.pair_orders / t.total_orders, 6) AS support,
       ROUND(p.pair_orders / iao.orders_with_item, 6) AS confidence_a_to_b,
       ROUND(p.pair_orders / ibo.orders_with_item, 6) AS confidence_b_to_a,
       ROUND((p.pair_orders / t.total_orders)
             / NULLIF((iao.orders_with_item / t.total_orders) * (ibo.orders_with_item / t.total_orders), 0), 4) AS lift
FROM pairs p
JOIN item_orders iao ON iao.menu_item_id = p.item_a
JOIN item_orders ibo ON ibo.menu_item_id = p.item_b
JOIN menu_item ia ON ia.menu_item_id = p.item_a
JOIN menu_item ib ON ib.menu_item_id = p.item_b
JOIN totals t ON 1 = 1
ORDER BY lift DESC, pair_orders DESC;

-- E6: RFM segment sizes + value (run on scale load for real quintiles).
SELECT segment, COUNT(*) AS customers, SUM(monetary_paid) AS segment_paid
FROM v_rfm_segments GROUP BY segment ORDER BY segment_paid DESC;

-- E7: Strongest basket pairs (lift > 1, at least 20 co-occurring orders).
SELECT item_a_name, item_b_name, pair_orders, support, lift
FROM v_market_basket WHERE lift > 1 AND pair_orders >= 20 ORDER BY lift DESC LIMIT 10;
