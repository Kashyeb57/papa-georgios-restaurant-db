-- Papa Georgios demo analytics views (portfolio extension, read-only).
-- Run after sql/Papa_Georgios.sql + demo/seed_demo.sql. All figures are
-- fictional demo data; views never write to the base tables.
USE pg_restaurant;

-- Order economics: gross, promo discounts, amount due, amount paid.
CREATE OR REPLACE VIEW v_order_totals AS
SELECT o.order_id,
       o.customer_id,
       o.order_timestamp,
       COALESCE(SUM(l.quantity * l.unit_price_at_order), 0) AS gross_amount,
       COALESCE((SELECT SUM(op.discount_applied) FROM order_promotion op WHERE op.order_id = o.order_id), 0)
         + COALESCE((SELECT SUM(lp.discount_applied)
                     FROM order_line_promotion lp JOIN order_line l2 USING (order_line_id)
                     WHERE l2.order_id = o.order_id), 0) AS discount_amount,
       COALESCE(SUM(l.quantity * l.unit_price_at_order), 0)
         - COALESCE((SELECT SUM(op.discount_applied) FROM order_promotion op WHERE op.order_id = o.order_id), 0)
         - COALESCE((SELECT SUM(lp.discount_applied)
                     FROM order_line_promotion lp JOIN order_line l2 USING (order_line_id)
                     WHERE l2.order_id = o.order_id), 0) AS amount_due,
       COALESCE((SELECT SUM(p.amount) FROM payment p WHERE p.order_id = o.order_id), 0) AS amount_paid
FROM customer_order o
LEFT JOIN order_line l ON l.order_id = o.order_id
GROUP BY o.order_id, o.customer_id, o.order_timestamp;

-- Revenue and units by menu item.
CREATE OR REPLACE VIEW v_revenue_by_item AS
SELECT m.menu_item_id, m.item_name,
       SUM(l.quantity) AS units_sold,
       SUM(l.quantity * l.unit_price_at_order) AS gross_revenue
FROM order_line l JOIN menu_item m ON m.menu_item_id = l.menu_item_id
GROUP BY m.menu_item_id, m.item_name;

-- Revenue by day (paid basis).
CREATE OR REPLACE VIEW v_revenue_by_day AS
SELECT DATE(o.order_timestamp) AS order_day,
       COUNT(DISTINCT o.order_id) AS orders,
       SUM(p.amount) AS amount_paid
FROM customer_order o JOIN payment p ON p.order_id = o.order_id
GROUP BY DATE(o.order_timestamp);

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

-- Preparation workload by employee.
CREATE OR REPLACE VIEW v_prep_by_employee AS
SELECT e.employee_id, CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
       r.role_name, COUNT(*) AS preparations
FROM preparation_assignment pa
JOIN employee e ON e.employee_id = pa.employee_id
JOIN employment_history h ON h.employee_id = e.employee_id
  AND UPPER(h.employment_status) = 'ACTIVE'
  AND h.start_date <= CURRENT_DATE AND (h.end_date IS NULL OR h.end_date >= CURRENT_DATE)
JOIN job_role r ON r.role_id = h.role_id
GROUP BY e.employee_id, e.first_name, e.last_name, r.role_name;

-- Latest stage per order (kitchen tracking board / 3D floor-plan feed).
CREATE OR REPLACE VIEW v_latest_order_stage AS
SELECT o.order_id, o.order_timestamp, u.stage_code, u.update_timestamp
FROM customer_order o
JOIN order_status_update u ON u.order_id = o.order_id
WHERE u.update_timestamp = (SELECT MAX(u2.update_timestamp)
                            FROM order_status_update u2 WHERE u2.order_id = o.order_id);
