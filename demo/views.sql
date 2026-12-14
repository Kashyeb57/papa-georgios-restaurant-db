-- Papa Georgios demo analytics views (portfolio extension, read-only).
-- Run after sql/Papa_Georgios.sql + demo/seed_demo.sql. All figures are
-- fictional demo data; views never write to the base tables.
USE pg_restaurant;

-- Order economics: gross, promo discounts, amount due, amount paid.
-- Preaggregated joins (one pass per fact table) instead of correlated
-- subqueries, so the optimizer can stream it over the 100k-order scale load.
CREATE OR REPLACE VIEW v_order_totals AS
SELECT o.order_id,
       o.customer_id,
       o.order_timestamp,
       COALESCE(g.gross_amount, 0) AS gross_amount,
       COALESCE(w.whole_discount, 0) + COALESCE(i.item_discount, 0) AS discount_amount,
       COALESCE(g.gross_amount, 0) - COALESCE(w.whole_discount, 0) - COALESCE(i.item_discount, 0) AS amount_due,
       COALESCE(p.amount_paid, 0) AS amount_paid
FROM customer_order o
LEFT JOIN (
    SELECT order_id, SUM(quantity * unit_price_at_order) AS gross_amount
    FROM order_line GROUP BY order_id
) g ON g.order_id = o.order_id
LEFT JOIN (
    SELECT order_id, SUM(discount_applied) AS whole_discount
    FROM order_promotion GROUP BY order_id
) w ON w.order_id = o.order_id
LEFT JOIN (
    SELECT l.order_id, SUM(lp.discount_applied) AS item_discount
    FROM order_line_promotion lp JOIN order_line l USING (order_line_id)
    GROUP BY l.order_id
) i ON i.order_id = o.order_id
LEFT JOIN (
    SELECT order_id, SUM(amount) AS amount_paid
    FROM payment GROUP BY order_id
) p ON p.order_id = o.order_id;

-- Revenue and units by menu item (gross, item-promo allocated, net).
-- Whole-order promos are deliberately NOT allocated here (no invented rule);
-- net_revenue = gross - item-level promo discounts on that item's lines.
CREATE OR REPLACE VIEW v_revenue_by_item AS
SELECT m.menu_item_id, m.item_name,
       SUM(l.quantity) AS units_sold,
       SUM(l.quantity * l.unit_price_at_order) AS gross_revenue,
       COALESCE(SUM(lp_agg.item_discount), 0) AS item_discount_amount,
       SUM(l.quantity * l.unit_price_at_order) - COALESCE(SUM(lp_agg.item_discount), 0) AS net_revenue
FROM order_line l
JOIN menu_item m ON m.menu_item_id = l.menu_item_id
-- Group discounts PER ORDER LINE first: joining a per-item subquery back
-- onto every line would multiply each discount by the item's line count.
LEFT JOIN (
    SELECT l2.order_line_id, SUM(lp.discount_applied) AS item_discount
    FROM order_line_promotion lp JOIN order_line l2 USING (order_line_id)
    GROUP BY l2.order_line_id
) lp_agg ON lp_agg.order_line_id = l.order_line_id
GROUP BY m.menu_item_id, m.item_name;

-- Revenue by day (cash basis: payment date, not order date, so late-night
-- orders paid after midnight land on the day the money arrived).
CREATE OR REPLACE VIEW v_revenue_by_day AS
SELECT DATE(p.payment_timestamp) AS order_day,
       COUNT(DISTINCT p.order_id) AS orders,
       SUM(p.amount) AS amount_paid
FROM payment p
GROUP BY DATE(p.payment_timestamp);

-- Promotion usage by category.
CREATE OR REPLACE VIEW v_promo_usage AS
SELECT pr.promotion_category, pr.promotion_type,
       COUNT(*) AS applications,
       SUM(x.discount_applied) AS total_discount
FROM promotion pr
JOIN (
    SELECT promotion_id, discount_applied FROM order_promotion
    UNION ALL
    SELECT promotion_id, discount_applied FROM order_line_promotion
) x ON x.promotion_id = pr.promotion_id
GROUP BY pr.promotion_category, pr.promotion_type;

-- Open low-stock alerts (opened by the supply triggers).
CREATE OR REPLACE VIEW v_open_stock_alerts AS
SELECT s.supply_id, s.supply_name, s.stock_quantity, s.reorder_threshold,
       a.alert_timestamp
FROM stock_alert a JOIN supply s ON s.supply_id = a.supply_id
WHERE a.alert_status = 'OPEN';

-- Preparation workload by employee, role resolved AT PREPARATION TIME
-- (historical: a cook promoted to chef keeps credit under the old role,
-- and people who have since left still appear in past reports).
CREATE OR REPLACE VIEW v_prep_by_employee AS
SELECT e.employee_id, CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
       r.role_name, COUNT(*) AS preparations
FROM preparation_assignment pa
JOIN employee e ON e.employee_id = pa.employee_id
JOIN employment_history h ON h.employee_id = e.employee_id
  AND UPPER(h.employment_status) = 'ACTIVE'
  AND h.start_date <= DATE(pa.prepared_at)
  AND (h.end_date IS NULL OR h.end_date >= DATE(pa.prepared_at))
JOIN job_role r ON r.role_id = h.role_id
GROUP BY e.employee_id, e.first_name, e.last_name, r.role_name;

-- Latest stage per order (kitchen tracking board / 3D floor-plan feed).
-- ROW_NUMBER with a deterministic tiebreak (status_update_id DESC) returns
-- exactly one row per order even when two updates share a timestamp.
CREATE OR REPLACE VIEW v_latest_order_stage AS
SELECT order_id, order_timestamp, stage_code, update_timestamp
FROM (
    SELECT o.order_id, o.order_timestamp, u.stage_code, u.update_timestamp,
           ROW_NUMBER() OVER (
               PARTITION BY u.order_id
               ORDER BY u.update_timestamp DESC, u.status_update_id DESC
           ) AS rn
    FROM customer_order o
    JOIN order_status_update u ON u.order_id = o.order_id
) ranked
WHERE rn = 1;
