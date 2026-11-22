-- CS 488 Final Project: Papa Georgios restaurant database
-- Run this once on a server that doesn't have a pg_restaurant schema yet.
-- The user running it needs permission to create tables, triggers and routines.
-- The 36 tables match our Workbench ERD. The triggers at the bottom enforce
-- the business rules that keys and CHECKs can't handle on their own.
--
-- Our assumptions:
-- - There is one restaurant. Shifts can end at midnight.
-- - Staff enter the history rows and clock times themselves.
-- - Every order has a customer, and the PG Card is the loyalty membership.
-- - An order can be split across payments. Each payment row is money received (USD).
-- - Refunds and using the $10 coupon at checkout are left out of scope.
-- - promotion_category is the kind of deal (item coupon, whole-order discount,
--   seasonal deal, manager's special). promotion_type says if it applies to one
--   item or the whole order. Seasonal deals and specials can be either.
-- - The discount actually given is saved at checkout.
-- - Cooks and chefs can make regular dishes. A dish that needs a certification
--   can only be made by a chef whose certificates are current that day.
-- - If a dish's certification needs change after it has been made, add it as a new
--   menu item so old records still make sense.
-- - Foreign keys block deletes (no cascades) so order and payment history stays.
-- - An order is created first and its lines are added after.


CREATE SCHEMA pg_restaurant;

USE pg_restaurant;

-- ============================================================
-- Employees, roles, schedules and pay
-- ============================================================
CREATE TABLE employee (
    employee_id INT PRIMARY KEY,
    first_name VARCHAR(60) NOT NULL,
    last_name VARCHAR(60) NOT NULL,
    address VARCHAR(200) NOT NULL,
    date_of_birth DATE NOT NULL
) ENGINE=InnoDB;

CREATE TABLE job_role (
    role_id INT PRIMARY KEY,
    role_name VARCHAR(60) NOT NULL UNIQUE,
    pay_type VARCHAR(20) NOT NULL,
    CHECK (UPPER(pay_type) IN ('SALARIED', 'HOURLY')),
    -- pay type follows the role in the assignment
    CHECK (UPPER(role_name) NOT IN ('MANAGER', 'ASSISTANT MANAGER', 'CHEF') OR UPPER(pay_type) = 'SALARIED'),
    CHECK (UPPER(role_name) NOT IN ('COOK', 'WAITER', 'DELIVERY DRIVER') OR UPPER(pay_type) = 'HOURLY')
) ENGINE=InnoDB;

CREATE TABLE certification (
    certification_id INT PRIMARY KEY,
    certification_name VARCHAR(100)
) ENGINE=InnoDB;

CREATE TABLE degree (
    degree_id INT PRIMARY KEY,
    degree_name VARCHAR(100)
) ENGINE=InnoDB;

CREATE TABLE employment_history (
    history_id INT PRIMARY KEY,
    employee_id INT NOT NULL,
    role_id INT NOT NULL,
    employment_status VARCHAR(30) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE,
    FOREIGN KEY (employee_id) REFERENCES employee(employee_id),
    FOREIGN KEY (role_id) REFERENCES job_role(role_id),
    CHECK (end_date IS NULL OR end_date >= start_date)
) ENGINE=InnoDB;

CREATE TABLE employee_supervisor (
    employee_id INT NOT NULL,
    supervisor_id INT NOT NULL,
    PRIMARY KEY(employee_id,supervisor_id),
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    FOREIGN KEY(supervisor_id) REFERENCES employee(employee_id),
    CHECK (employee_id <> supervisor_id)
) ENGINE=InnoDB;

CREATE TABLE employee_certification (
    emp_cert_id INT PRIMARY KEY,
    employee_id INT NOT NULL,
    certification_id INT NOT NULL,
    issue_date DATE NOT NULL,
    expiration_date DATE NOT NULL,
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    FOREIGN KEY(certification_id) REFERENCES certification(certification_id),
    CHECK (expiration_date >= issue_date)
) ENGINE=InnoDB;

CREATE TABLE employee_degree (
    employee_id INT NOT NULL,
    degree_id INT NOT NULL,
    PRIMARY KEY(employee_id,degree_id),
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    FOREIGN KEY(degree_id) REFERENCES degree(degree_id)
) ENGINE=InnoDB;

CREATE TABLE employee_schedule (
    schedule_id INT PRIMARY KEY,
    employee_id INT NOT NULL,
    schedule_start DATETIME NOT NULL,
    schedule_end DATETIME NOT NULL,
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    CHECK (schedule_end > schedule_start),
    -- shifts run between 10 AM and midnight
    CHECK (TIME(schedule_start) >= '10:00:00'),
    CHECK (schedule_end <= DATE(schedule_start) + INTERVAL 1 DAY)
) ENGINE=InnoDB;

CREATE TABLE pay_rate_history (
    pay_rate_id INT PRIMARY KEY,
    employee_id INT NOT NULL,
    rate_amount DECIMAL(10,2) NOT NULL,
    effective_start DATE NOT NULL,
    effective_end DATE,
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    CHECK (rate_amount >= 0),
    CHECK (effective_end IS NULL OR effective_end >= effective_start)
) ENGINE=InnoDB;

CREATE TABLE time_entry (
    time_entry_id INT PRIMARY KEY,
    employee_id INT NOT NULL,
    clock_in DATETIME,
    clock_out DATETIME,
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id),
    CHECK (clock_in IS NOT NULL AND (clock_out IS NULL OR clock_out > clock_in))
) ENGINE=InnoDB;

-- ============================================================
-- Menu, sizes and prices
-- ============================================================
CREATE TABLE menu_item (
    menu_item_id INT PRIMARY KEY,
    item_name VARCHAR(100) NOT NULL,
    item_description VARCHAR(255)
) ENGINE=InnoDB;

CREATE TABLE serving_size (
    size_id INT PRIMARY KEY,
    size_name VARCHAR(50) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE menu_item_size (
    menu_item_id INT NOT NULL,
    size_id INT NOT NULL,
    PRIMARY KEY(menu_item_id,size_id),
    FOREIGN KEY(menu_item_id) REFERENCES menu_item(menu_item_id),
    FOREIGN KEY(size_id) REFERENCES serving_size(size_id)
) ENGINE=InnoDB;

CREATE TABLE menu_price_history (
    price_id INT PRIMARY KEY,
    menu_item_id INT NOT NULL,
    size_id INT NOT NULL,
    price DECIMAL(10,2) NOT NULL,
    effective_start DATETIME NOT NULL,
    effective_end DATETIME,
    FOREIGN KEY(menu_item_id,size_id) REFERENCES menu_item_size(menu_item_id,size_id),
    CHECK (price >= 0),
    CHECK (effective_end IS NULL OR effective_end > effective_start)
) ENGINE=InnoDB;

CREATE TABLE dish_certification (
    menu_item_id INT NOT NULL,
    certification_id INT NOT NULL,
    PRIMARY KEY(menu_item_id,certification_id),
    FOREIGN KEY(menu_item_id) REFERENCES menu_item(menu_item_id),
    FOREIGN KEY(certification_id) REFERENCES certification(certification_id)
) ENGINE=InnoDB;

-- ============================================================
-- Customers, orders and payments
-- ============================================================
CREATE TABLE customer (
    customer_id INT PRIMARY KEY,
    customer_name VARCHAR(120)
) ENGINE=InnoDB;

CREATE TABLE customer_order (
    order_id INT PRIMARY KEY,
    customer_id INT NOT NULL,
    order_timestamp DATETIME NOT NULL,
    FOREIGN KEY(customer_id) REFERENCES customer(customer_id)
) ENGINE=InnoDB;

CREATE TABLE order_line (
    order_line_id INT PRIMARY KEY,
    order_id INT NOT NULL,
    menu_item_id INT NOT NULL,
    size_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_price_at_order DECIMAL(10,2) NOT NULL,
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id),
    FOREIGN KEY(menu_item_id,size_id) REFERENCES menu_item_size(menu_item_id,size_id),
    CHECK (quantity > 0),
    CHECK (unit_price_at_order >= 0)
) ENGINE=InnoDB;

CREATE TABLE payment (
    payment_id INT PRIMARY KEY,
    order_id INT NOT NULL,
    payment_method VARCHAR(30) NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    payment_timestamp DATETIME NOT NULL,
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id),
    CHECK (amount >= 0),
    CHECK (UPPER(payment_method) IN ('CASH', 'CHECK', 'CREDIT_CARD'))
) ENGINE=InnoDB;

-- ============================================================
-- Promotions
-- ============================================================
CREATE TABLE promotion (
    promotion_id INT PRIMARY KEY,
    promotion_name VARCHAR(100) NOT NULL,
    promotion_type VARCHAR(40) NOT NULL,
    promotion_category VARCHAR(30) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    discount_kind VARCHAR(30) NOT NULL,
    discount_value DECIMAL(10,2) NOT NULL,
    CHECK (end_date >= start_date),
    CHECK (discount_value >= 0),
    CHECK (UPPER(discount_kind) IN ('FIXED', 'PERCENT')),
    CHECK (UPPER(discount_kind) <> 'PERCENT' OR discount_value <= 100),
    CHECK (UPPER(promotion_type) IN ('ITEM', 'WHOLE_ORDER')),
    CHECK (UPPER(promotion_category) IN ('ITEM_COUPON', 'WHOLE_ORDER_DISCOUNT', 'SEASONAL', 'MANAGER_SPECIAL')),
    -- an item coupon is per item, a whole-order discount is per order
    CHECK (UPPER(promotion_category) <> 'ITEM_COUPON' OR UPPER(promotion_type) = 'ITEM'),
    CHECK (UPPER(promotion_category) <> 'WHOLE_ORDER_DISCOUNT' OR UPPER(promotion_type) = 'WHOLE_ORDER')
) ENGINE=InnoDB;

CREATE TABLE promotion_item (
    promotion_id INT NOT NULL,
    menu_item_id INT NOT NULL,
    PRIMARY KEY(promotion_id,menu_item_id),
    FOREIGN KEY(promotion_id) REFERENCES promotion(promotion_id),
    FOREIGN KEY(menu_item_id) REFERENCES menu_item(menu_item_id)
) ENGINE=InnoDB;

CREATE TABLE order_promotion (
    order_id INT NOT NULL,
    promotion_id INT NOT NULL,
    discount_applied DECIMAL(10,2) NOT NULL,
    PRIMARY KEY(order_id,promotion_id),
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id),
    FOREIGN KEY(promotion_id) REFERENCES promotion(promotion_id),
    CHECK (discount_applied >= 0)
) ENGINE=InnoDB;

-- ============================================================
-- PG Card loyalty and ratings
-- ============================================================
CREATE TABLE loyalty_membership (
    membership_id INT PRIMARY KEY,
    customer_id INT NOT NULL UNIQUE,
    point_balance INT NOT NULL,
    FOREIGN KEY(customer_id) REFERENCES customer(customer_id),
    CHECK (point_balance >= 0)
) ENGINE=InnoDB;

CREATE TABLE loyalty_reward (
    reward_id INT PRIMARY KEY,
    membership_id INT NOT NULL,
    issue_date DATE NOT NULL,
    reward_value DECIMAL(10,2) NOT NULL,
    redemption_date DATE,
    FOREIGN KEY(membership_id) REFERENCES loyalty_membership(membership_id),
    CHECK (reward_value >= 0)
) ENGINE=InnoDB;

CREATE TABLE order_rating (
    rating_id INT PRIMARY KEY,
    order_id INT NOT NULL UNIQUE,
    food_score INT,
    service_score INT,
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id),
    CHECK (food_score IS NULL OR food_score BETWEEN 1 AND 5),
    CHECK (service_score IS NULL OR service_score BETWEEN 1 AND 5),
    CHECK (food_score IS NOT NULL OR service_score IS NOT NULL)
) ENGINE=InnoDB;

-- ============================================================
-- Order tracking
-- ============================================================
CREATE TABLE order_stage (
    stage_code VARCHAR(30) PRIMARY KEY,
    stage_name VARCHAR(60) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE order_status_update (
    status_update_id INT PRIMARY KEY,
    order_id INT NOT NULL,
    stage_code VARCHAR(30) NOT NULL,
    update_timestamp DATETIME NOT NULL,
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id),
    FOREIGN KEY(stage_code) REFERENCES order_stage(stage_code)
) ENGINE=InnoDB;

-- ============================================================
-- Inventory and vendors
-- ============================================================
CREATE TABLE supply_category (
    category_id INT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE supply (
    supply_id INT PRIMARY KEY,
    category_id INT NOT NULL,
    supply_name VARCHAR(100) NOT NULL,
    stock_quantity DECIMAL(10,2) NOT NULL,
    reorder_threshold DECIMAL(10,2) NOT NULL,
    FOREIGN KEY(category_id) REFERENCES supply_category(category_id),
    CHECK (stock_quantity >= 0),
    CHECK (reorder_threshold >= 0)
) ENGINE=InnoDB;

CREATE TABLE stock_alert (
    alert_id INT PRIMARY KEY,
    supply_id INT NOT NULL,
    alert_timestamp DATETIME,
    alert_status VARCHAR(30),
    FOREIGN KEY(supply_id) REFERENCES supply(supply_id)
) ENGINE=InnoDB;

CREATE TABLE vendor (
    vendor_id INT PRIMARY KEY,
    vendor_name VARCHAR(100) NOT NULL,
    contact_details VARCHAR(255) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE vendor_supply (
    vendor_id INT NOT NULL,
    supply_id INT NOT NULL,
    PRIMARY KEY(vendor_id,supply_id),
    FOREIGN KEY(vendor_id) REFERENCES vendor(vendor_id),
    FOREIGN KEY(supply_id) REFERENCES supply(supply_id)
) ENGINE=InnoDB;

-- ============================================================
-- Tables that link the areas above
-- ============================================================
CREATE TABLE preparation_assignment (
    preparation_id INT PRIMARY KEY,
    order_line_id INT NOT NULL,
    employee_id INT NOT NULL,
    prepared_at DATETIME NOT NULL,
    FOREIGN KEY(order_line_id) REFERENCES order_line(order_line_id),
    FOREIGN KEY(employee_id) REFERENCES employee(employee_id)
) ENGINE=InnoDB;

CREATE TABLE order_line_promotion (
    order_line_id INT NOT NULL,
    promotion_id INT NOT NULL,
    discount_applied DECIMAL(10,2) NOT NULL,
    PRIMARY KEY(order_line_id,promotion_id),
    FOREIGN KEY(order_line_id) REFERENCES order_line(order_line_id),
    FOREIGN KEY(promotion_id) REFERENCES promotion(promotion_id),
    CHECK (discount_applied >= 0)
) ENGINE=InnoDB;

CREATE TABLE loyalty_event (
    event_id INT PRIMARY KEY,
    membership_id INT NOT NULL,
    order_id INT,
    event_type VARCHAR(30) NOT NULL,
    points_change INT NOT NULL,
    event_timestamp DATETIME NOT NULL,
    FOREIGN KEY(membership_id) REFERENCES loyalty_membership(membership_id),
    FOREIGN KEY(order_id) REFERENCES customer_order(order_id)
) ENGINE=InnoDB;

-- ============================================================
-- Business rules (triggers)
-- ============================================================

-- A promotion only applies if the order date is inside its dates, and an item
-- coupon only applies to the items it covers.
DELIMITER $$
CREATE TRIGGER validate_order_promotion_insert BEFORE INSERT ON order_promotion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM customer_order o JOIN promotion p ON p.promotion_id = NEW.promotion_id
                 WHERE o.order_id = NEW.order_id AND DATE(o.order_timestamp) BETWEEN p.start_date AND p.end_date
                   AND p.promotion_type = 'WHOLE_ORDER') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order promotion is invalid or outside its active dates';
  END IF;
END$$
CREATE TRIGGER validate_order_promotion_update BEFORE UPDATE ON order_promotion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM customer_order o JOIN promotion p ON p.promotion_id = NEW.promotion_id
                 WHERE o.order_id = NEW.order_id AND DATE(o.order_timestamp) BETWEEN p.start_date AND p.end_date
                   AND p.promotion_type = 'WHOLE_ORDER') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order promotion is invalid or outside its active dates';
  END IF;
END$$
CREATE TRIGGER validate_line_promotion_insert BEFORE INSERT ON order_line_promotion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM order_line l JOIN customer_order o ON o.order_id=l.order_id
                 JOIN promotion p ON p.promotion_id=NEW.promotion_id
                 JOIN promotion_item pi ON pi.promotion_id=p.promotion_id AND pi.menu_item_id=l.menu_item_id
                 WHERE l.order_line_id=NEW.order_line_id AND p.promotion_type='ITEM'
                   AND DATE(o.order_timestamp) BETWEEN p.start_date AND p.end_date) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Item promotion is invalid or outside its active dates';
  END IF;
END$$
CREATE TRIGGER validate_line_promotion_update BEFORE UPDATE ON order_line_promotion
FOR EACH ROW
BEGIN
  IF NOT EXISTS (SELECT 1 FROM order_line l JOIN customer_order o ON o.order_id=l.order_id
                 JOIN promotion p ON p.promotion_id=NEW.promotion_id
                 JOIN promotion_item pi ON pi.promotion_id=p.promotion_id AND pi.menu_item_id=l.menu_item_id
                 WHERE l.order_line_id=NEW.order_line_id AND p.promotion_type='ITEM'
                   AND DATE(o.order_timestamp) BETWEEN p.start_date AND p.end_date) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Item promotion is invalid or outside its active dates';
  END IF;
END$$
DELIMITER ;


-- Stop later edits from breaking a promotion that was already applied.
DELIMITER $$
CREATE TRIGGER guard_promotion_update BEFORE UPDATE ON promotion FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM order_promotion op JOIN customer_order o ON o.order_id=op.order_id
            WHERE op.promotion_id=OLD.promotion_id AND (NEW.promotion_type <> 'WHOLE_ORDER' OR DATE(o.order_timestamp) NOT BETWEEN NEW.start_date AND NEW.end_date))
 OR EXISTS (SELECT 1 FROM order_line_promotion lp JOIN order_line l ON l.order_line_id=lp.order_line_id JOIN customer_order o ON o.order_id=l.order_id
            WHERE lp.promotion_id=OLD.promotion_id AND (NEW.promotion_type <> 'ITEM' OR DATE(o.order_timestamp) NOT BETWEEN NEW.start_date AND NEW.end_date)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Change would invalidate an applied promotion';
 END IF;
END$$
CREATE TRIGGER guard_order_date_update BEFORE UPDATE ON customer_order FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM order_promotion op JOIN promotion p ON p.promotion_id=op.promotion_id WHERE op.order_id=OLD.order_id AND DATE(NEW.order_timestamp) NOT BETWEEN p.start_date AND p.end_date)
 OR EXISTS (SELECT 1 FROM order_line l JOIN order_line_promotion lp ON lp.order_line_id=l.order_line_id JOIN promotion p ON p.promotion_id=lp.promotion_id WHERE l.order_id=OLD.order_id AND DATE(NEW.order_timestamp) NOT BETWEEN p.start_date AND p.end_date) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Order date would invalidate an applied promotion';
 END IF;
END$$
CREATE TRIGGER guard_line_update BEFORE UPDATE ON order_line FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM order_line_promotion lp JOIN promotion p ON p.promotion_id=lp.promotion_id JOIN customer_order o ON o.order_id=NEW.order_id
            WHERE lp.order_line_id=OLD.order_line_id AND (DATE(o.order_timestamp) NOT BETWEEN p.start_date AND p.end_date OR NOT EXISTS (SELECT 1 FROM promotion_item pi WHERE pi.promotion_id=p.promotion_id AND pi.menu_item_id=NEW.menu_item_id))) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Order line change would invalidate an applied promotion';
 END IF;
END$$
CREATE TRIGGER guard_promotion_item_delete BEFORE DELETE ON promotion_item FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM order_line_promotion lp JOIN order_line l ON l.order_line_id=lp.order_line_id WHERE lp.promotion_id=OLD.promotion_id AND l.menu_item_id=OLD.menu_item_id) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Eligibility is used by an applied promotion';
 END IF;
END$$
CREATE TRIGGER guard_promotion_item_update BEFORE UPDATE ON promotion_item FOR EACH ROW
BEGIN
 IF (OLD.promotion_id <> NEW.promotion_id OR OLD.menu_item_id <> NEW.menu_item_id) AND EXISTS (SELECT 1 FROM order_line_promotion lp JOIN order_line l ON l.order_line_id=lp.order_line_id WHERE lp.promotion_id=OLD.promotion_id AND l.menu_item_id=OLD.menu_item_id) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Eligibility is used by an applied promotion';
 END IF;
END$$
DELIMITER ;


-- Who is allowed to make a dish.
DELIMITER $$
CREATE TRIGGER check_preparation_insert BEFORE INSERT ON preparation_assignment FOR EACH ROW
BEGIN
 -- cooks and chefs can make regular dishes; certified dishes need a chef
 -- whose certificates are current on the prep date
 IF NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id=h.role_id
                WHERE h.employee_id=NEW.employee_id AND UPPER(r.role_name) IN ('CHEF','COOK') AND UPPER(h.employment_status)='ACTIVE'
                AND DATE(NEW.prepared_at)>=h.start_date AND (h.end_date IS NULL OR DATE(NEW.prepared_at)<=h.end_date))
 OR (EXISTS (SELECT 1 FROM order_line l JOIN dish_certification d ON d.menu_item_id=l.menu_item_id
             WHERE l.order_line_id=NEW.order_line_id)
     AND NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id=h.role_id
                WHERE h.employee_id=NEW.employee_id AND UPPER(r.role_name)='CHEF' AND UPPER(h.employment_status)='ACTIVE'
                AND DATE(NEW.prepared_at)>=h.start_date AND (h.end_date IS NULL OR DATE(NEW.prepared_at)<=h.end_date)))
 OR EXISTS (SELECT 1 FROM order_line l JOIN dish_certification d ON d.menu_item_id=l.menu_item_id
            WHERE l.order_line_id=NEW.order_line_id AND NOT EXISTS
             (SELECT 1 FROM employee_certification c WHERE c.employee_id=NEW.employee_id AND c.certification_id=d.certification_id
              AND DATE(NEW.prepared_at) BETWEEN c.issue_date AND c.expiration_date)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Only an active cook or chef can make this, and certified dishes need a chef with current certificates';
 END IF;
END$$
CREATE TRIGGER check_preparation_update BEFORE UPDATE ON preparation_assignment FOR EACH ROW
BEGIN
 -- cooks and chefs can make regular dishes; certified dishes need a chef
 -- whose certificates are current on the prep date
 IF NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id=h.role_id
                WHERE h.employee_id=NEW.employee_id AND UPPER(r.role_name) IN ('CHEF','COOK') AND UPPER(h.employment_status)='ACTIVE'
                AND DATE(NEW.prepared_at)>=h.start_date AND (h.end_date IS NULL OR DATE(NEW.prepared_at)<=h.end_date))
 OR (EXISTS (SELECT 1 FROM order_line l JOIN dish_certification d ON d.menu_item_id=l.menu_item_id
             WHERE l.order_line_id=NEW.order_line_id)
     AND NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id=h.role_id
                WHERE h.employee_id=NEW.employee_id AND UPPER(r.role_name)='CHEF' AND UPPER(h.employment_status)='ACTIVE'
                AND DATE(NEW.prepared_at)>=h.start_date AND (h.end_date IS NULL OR DATE(NEW.prepared_at)<=h.end_date)))
 OR EXISTS (SELECT 1 FROM order_line l JOIN dish_certification d ON d.menu_item_id=l.menu_item_id
            WHERE l.order_line_id=NEW.order_line_id AND NOT EXISTS
             (SELECT 1 FROM employee_certification c WHERE c.employee_id=NEW.employee_id AND c.certification_id=d.certification_id
              AND DATE(NEW.prepared_at) BETWEEN c.issue_date AND c.expiration_date)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Only an active cook or chef can make this, and certified dishes need a chef with current certificates';
 END IF;
END$$
DELIMITER ;


-- Reporting structure (page 1): assistant managers report to the manager,
-- and chefs, waiters and drivers report to assistant managers. Cooks aren't
-- mentioned, so we let them report to an assistant manager or the manager.
-- Someone's role is taken from their active employment row for today's date.
-- The links get checked when added, and again if anyone's role changes.
DELIMITER $$
CREATE FUNCTION current_role_name(p_employee INT) RETURNS VARCHAR(60)
READS SQL DATA
BEGIN
 RETURN (SELECT UPPER(r.role_name) FROM employment_history h JOIN job_role r ON r.role_id = h.role_id
         WHERE h.employee_id = p_employee AND UPPER(h.employment_status) = 'ACTIVE'
         AND h.start_date <= CURRENT_DATE AND (h.end_date IS NULL OR h.end_date >= CURRENT_DATE)
         ORDER BY h.start_date DESC LIMIT 1);
END$$
CREATE FUNCTION reporting_link_ok(p_employee INT, p_supervisor INT) RETURNS BOOLEAN
READS SQL DATA
BEGIN
 DECLARE v_emp VARCHAR(60) DEFAULT current_role_name(p_employee);
 DECLARE v_sup VARCHAR(60) DEFAULT current_role_name(p_supervisor);
 IF v_emp = 'ASSISTANT MANAGER' THEN RETURN v_sup <=> 'MANAGER'; END IF;
 IF v_emp IN ('CHEF', 'WAITER', 'DELIVERY DRIVER') THEN RETURN v_sup <=> 'ASSISTANT MANAGER'; END IF;
 IF v_emp = 'COOK' THEN RETURN COALESCE(v_sup IN ('ASSISTANT MANAGER', 'MANAGER'), FALSE); END IF;
 RETURN v_sup IS NOT NULL;
END$$
CREATE TRIGGER check_supervisor_insert BEFORE INSERT ON employee_supervisor FOR EACH ROW
BEGIN
 IF NOT reporting_link_ok(NEW.employee_id, NEW.supervisor_id) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supervisor does not fit the reporting structure';
 END IF;
END$$
CREATE TRIGGER check_supervisor_update BEFORE UPDATE ON employee_supervisor FOR EACH ROW
BEGIN
 IF NOT reporting_link_ok(NEW.employee_id, NEW.supervisor_id) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Supervisor does not fit the reporting structure';
 END IF;
END$$
CREATE TRIGGER recheck_links_history_insert AFTER INSERT ON employment_history FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM employee_supervisor s
            WHERE NEW.employee_id IN (s.employee_id, s.supervisor_id)
            AND NOT reporting_link_ok(s.employee_id, s.supervisor_id)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Change breaks an existing reporting link; update the link first';
 END IF;
END$$
CREATE TRIGGER recheck_links_history_update AFTER UPDATE ON employment_history FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM employee_supervisor s
            WHERE (NEW.employee_id IN (s.employee_id, s.supervisor_id) OR OLD.employee_id IN (s.employee_id, s.supervisor_id))
            AND NOT reporting_link_ok(s.employee_id, s.supervisor_id)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Change breaks an existing reporting link; update the link first';
 END IF;
END$$
CREATE TRIGGER recheck_links_history_delete AFTER DELETE ON employment_history FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM employee_supervisor s
            WHERE OLD.employee_id IN (s.employee_id, s.supervisor_id)
            AND NOT reporting_link_ok(s.employee_id, s.supervisor_id)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Change breaks an existing reporting link; update the link first';
 END IF;
END$$
CREATE TRIGGER recheck_links_role_update AFTER UPDATE ON job_role FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM employee_supervisor s WHERE NOT reporting_link_ok(s.employee_id, s.supervisor_id)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Change breaks an existing reporting link; update the link first';
 END IF;
END$$
DELIMITER ;

-- Only hourly staff clock in.
DELIMITER $$
CREATE TRIGGER check_time_entry_insert BEFORE INSERT ON time_entry FOR EACH ROW
BEGIN
 IF NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id = h.role_id
                WHERE h.employee_id = NEW.employee_id AND UPPER(r.pay_type) = 'HOURLY'
                AND DATE(NEW.clock_in) >= h.start_date AND (h.end_date IS NULL OR DATE(NEW.clock_in) <= h.end_date)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only hourly staff record time entries';
 END IF;
END$$
CREATE TRIGGER check_time_entry_update BEFORE UPDATE ON time_entry FOR EACH ROW
BEGIN
 IF NOT EXISTS (SELECT 1 FROM employment_history h JOIN job_role r ON r.role_id = h.role_id
                WHERE h.employee_id = NEW.employee_id AND UPPER(r.pay_type) = 'HOURLY'
                AND DATE(NEW.clock_in) >= h.start_date AND (h.end_date IS NULL OR DATE(NEW.clock_in) <= h.end_date)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only hourly staff record time entries';
 END IF;
END$$

-- Each item size has one price at a time, so price periods can't overlap.
CREATE TRIGGER check_price_period_insert BEFORE INSERT ON menu_price_history FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM menu_price_history p
            WHERE p.menu_item_id = NEW.menu_item_id AND p.size_id = NEW.size_id
            AND (p.effective_end IS NULL OR p.effective_end > NEW.effective_start)
            AND (NEW.effective_end IS NULL OR NEW.effective_end > p.effective_start)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Price period overlaps another price for this item and size';
 END IF;
END$$
CREATE TRIGGER check_price_period_update BEFORE UPDATE ON menu_price_history FOR EACH ROW
BEGIN
 IF EXISTS (SELECT 1 FROM menu_price_history p
            WHERE p.price_id <> OLD.price_id
            AND p.menu_item_id = NEW.menu_item_id AND p.size_id = NEW.size_id
            AND (p.effective_end IS NULL OR p.effective_end > NEW.effective_start)
            AND (NEW.effective_end IS NULL OR NEW.effective_end > p.effective_start)) THEN
   SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Price period overlaps another price for this item and size';
 END IF;
END$$
DELIMITER ;

-- Keep the certificates and roles behind past preparations from being changed.
DELIMITER $$
CREATE TRIGGER protect_cert_award_update BEFORE UPDATE ON employee_certification
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM preparation_assignment pa
        JOIN order_line ol ON ol.order_line_id = pa.order_line_id
        JOIN dish_certification dc ON dc.menu_item_id = ol.menu_item_id
        WHERE pa.employee_id = OLD.employee_id AND dc.certification_id = OLD.certification_id
          AND DATE(pa.prepared_at) BETWEEN OLD.issue_date AND OLD.expiration_date
          AND (NEW.employee_id <> OLD.employee_id OR NEW.certification_id <> OLD.certification_id
               OR DATE(pa.prepared_at) NOT BETWEEN NEW.issue_date AND NEW.expiration_date)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Certification award is used by recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_cert_award_delete BEFORE DELETE ON employee_certification
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM preparation_assignment pa
        JOIN order_line ol ON ol.order_line_id = pa.order_line_id
        JOIN dish_certification dc ON dc.menu_item_id = ol.menu_item_id
        WHERE pa.employee_id = OLD.employee_id AND dc.certification_id = OLD.certification_id
          AND DATE(pa.prepared_at) BETWEEN OLD.issue_date AND OLD.expiration_date
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Certification award is used by recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_chef_history_update BEFORE UPDATE ON employment_history
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM preparation_assignment pa
        JOIN job_role jr ON jr.role_id = OLD.role_id
        WHERE pa.employee_id = OLD.employee_id AND UPPER(jr.role_name) IN ('CHEF', 'COOK')
          AND UPPER(OLD.employment_status) = 'ACTIVE'
          AND DATE(pa.prepared_at) >= OLD.start_date
          AND (OLD.end_date IS NULL OR DATE(pa.prepared_at) <= OLD.end_date)
          AND (NEW.employee_id <> OLD.employee_id OR NEW.role_id <> OLD.role_id
               OR UPPER(NEW.employment_status) <> 'ACTIVE' OR DATE(pa.prepared_at) < NEW.start_date
               OR (NEW.end_date IS NOT NULL AND DATE(pa.prepared_at) > NEW.end_date))
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employment period is used by recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_chef_history_delete BEFORE DELETE ON employment_history
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM preparation_assignment pa
        JOIN job_role jr ON jr.role_id = OLD.role_id
        WHERE pa.employee_id = OLD.employee_id AND UPPER(jr.role_name) IN ('CHEF', 'COOK')
          AND UPPER(OLD.employment_status) = 'ACTIVE'
          AND DATE(pa.prepared_at) >= OLD.start_date
          AND (OLD.end_date IS NULL OR DATE(pa.prepared_at) <= OLD.end_date)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Employment period is used by recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_chef_role_name BEFORE UPDATE ON job_role
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM employment_history h
        JOIN preparation_assignment pa ON pa.employee_id = h.employee_id
        WHERE h.role_id = OLD.role_id AND UPPER(OLD.role_name) IN ('CHEF', 'COOK')
          AND UPPER(NEW.role_name) <> UPPER(OLD.role_name) AND UPPER(h.employment_status) = 'ACTIVE'
          AND DATE(pa.prepared_at) >= h.start_date
          AND (h.end_date IS NULL OR DATE(pa.prepared_at) <= h.end_date)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cook or chef role is used by recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_prepared_order_line BEFORE UPDATE ON order_line
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM preparation_assignment pa WHERE pa.order_line_id = OLD.order_line_id
          AND (NEW.menu_item_id <> OLD.menu_item_id OR NEW.order_id <> OLD.order_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Recorded preparation requires the original order and dish';
    END IF;
END$$

CREATE TRIGGER protect_dish_requirements_insert BEFORE INSERT ON dish_certification
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM order_line ol
        JOIN preparation_assignment pa ON pa.order_line_id = ol.order_line_id
        WHERE ol.menu_item_id = NEW.menu_item_id
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Keep requirements for dishes with recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_dish_requirements_delete BEFORE DELETE ON dish_certification
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM order_line ol
        JOIN preparation_assignment pa ON pa.order_line_id = ol.order_line_id
        WHERE ol.menu_item_id = OLD.menu_item_id
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Keep requirements for dishes with recorded preparation';
    END IF;
END$$

CREATE TRIGGER protect_dish_requirements_update BEFORE UPDATE ON dish_certification
FOR EACH ROW
BEGIN
    IF EXISTS (
        SELECT 1 FROM order_line ol
        JOIN preparation_assignment pa ON pa.order_line_id = ol.order_line_id
        WHERE ol.menu_item_id = OLD.menu_item_id OR ol.menu_item_id = NEW.menu_item_id
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Keep requirements for dishes with recorded preparation';
    END IF;
END$$
DELIMITER ;


-- The four order stages from the assignment.
INSERT INTO order_stage (stage_code, stage_name) VALUES
    ('MAKING', 'Making'), ('BAKING', 'Baking'),
    ('PREPARING', 'Preparing'), ('ON_THE_WAY', 'On the way');

DELIMITER $$

-- Low-stock alerts: one alert row per supply. It opens when stock drops below
-- the reorder threshold and resolves after restocking. Stock equal to the
-- threshold counts as enough.
CREATE TRIGGER open_stock_alert_on_insert AFTER INSERT ON supply
FOR EACH ROW
BEGIN
    IF NEW.stock_quantity < NEW.reorder_threshold THEN
        INSERT INTO stock_alert (alert_id, supply_id, alert_timestamp, alert_status)
        VALUES (NEW.supply_id, NEW.supply_id, CURRENT_TIMESTAMP, 'OPEN');
    END IF;
END$$

CREATE TRIGGER refresh_stock_alert_on_update AFTER UPDATE ON supply
FOR EACH ROW
BEGIN
    IF OLD.stock_quantity >= OLD.reorder_threshold
       AND NEW.stock_quantity < NEW.reorder_threshold THEN
        INSERT INTO stock_alert (alert_id, supply_id, alert_timestamp, alert_status)
        VALUES (NEW.supply_id, NEW.supply_id, CURRENT_TIMESTAMP, 'OPEN')
        ON DUPLICATE KEY UPDATE alert_timestamp = CURRENT_TIMESTAMP, alert_status = 'OPEN';
    ELSEIF OLD.stock_quantity < OLD.reorder_threshold
       AND NEW.stock_quantity >= NEW.reorder_threshold THEN
        UPDATE stock_alert SET alert_status = 'RESOLVED' WHERE alert_id = NEW.supply_id;
    END IF;
END$$

-- PG Card points. Call this at checkout after the order is fully paid.
-- 1 point per whole dollar, once per order. At 100 points the member gets a
-- $10 coupon, the balance goes back to 0 and any extra points are dropped.
-- It runs as its own transaction, so either everything saves or nothing does.
-- (Starting the transaction also commits anything the caller left open, so
-- call it by itself.) points_change holds the net change, including a reset.
CREATE PROCEDURE award_loyalty_points(
    IN p_membership INT, IN p_order INT, IN p_event INT, IN p_reward INT
)
BEGIN
    DECLARE v_customer INT DEFAULT NULL;
    DECLARE v_order_customer INT DEFAULT NULL;
    DECLARE v_existing_event INT DEFAULT NULL;
    DECLARE v_balance INT;
    DECLARE v_new_balance INT;
    DECLARE v_line_count INT;
    DECLARE v_payment_count INT;
    DECLARE v_paid DECIMAL(32,2);
    DECLARE v_due DECIMAL(32,2);
    DECLARE v_reward_earned BOOLEAN;

    START TRANSACTION;
    BEGIN
        DECLARE EXIT HANDLER FOR SQLEXCEPTION
        BEGIN
            ROLLBACK;
            RESIGNAL;
        END;

        SELECT customer_id INTO v_order_customer
        FROM customer_order WHERE order_id = p_order FOR UPDATE;
        SELECT customer_id, point_balance INTO v_customer, v_balance
        FROM loyalty_membership WHERE membership_id = p_membership FOR UPDATE;
        IF v_customer IS NULL OR v_order_customer IS NULL OR v_customer <> v_order_customer THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order and membership must belong to the same customer';
        END IF;

        SELECT event_id INTO v_existing_event FROM loyalty_event
        WHERE membership_id = p_membership AND order_id = p_order
          AND event_type IN ('EARN', 'EARN_RESET')
        LIMIT 1 FOR UPDATE;
        IF v_existing_event IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Points already awarded for this order';
        END IF;

        SELECT COUNT(*), COALESCE(SUM(quantity * unit_price_at_order), 0)
        INTO v_line_count, v_due FROM order_line WHERE order_id = p_order;
        SET v_due = v_due
            - (SELECT COALESCE(SUM(discount_applied), 0)
               FROM order_promotion WHERE order_id = p_order)
            - (SELECT COALESCE(SUM(lp.discount_applied), 0)
               FROM order_line_promotion lp JOIN order_line ol USING (order_line_id)
               WHERE ol.order_id = p_order);
        SELECT COUNT(*), COALESCE(SUM(amount), 0) INTO v_payment_count, v_paid
        FROM payment WHERE order_id = p_order;
        IF v_line_count = 0 OR v_payment_count = 0 OR v_due < 0 OR v_paid <> v_due THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Settle the order total before awarding points';
        END IF;

        SET v_reward_earned = v_balance + FLOOR(v_paid) >= 100;
        SET v_new_balance = IF(v_reward_earned, 0, v_balance + FLOOR(v_paid));
        IF v_reward_earned THEN
            INSERT INTO loyalty_reward (reward_id, membership_id, issue_date, reward_value)
            VALUES (p_reward, p_membership, CURRENT_DATE, 10.00);
        END IF;
        INSERT INTO loyalty_event (event_id, membership_id, order_id, event_type, points_change, event_timestamp)
        VALUES (p_event, p_membership, p_order, IF(v_reward_earned, 'EARN_RESET', 'EARN'),
                v_new_balance - v_balance, CURRENT_TIMESTAMP);
        UPDATE loyalty_membership SET point_balance = v_new_balance WHERE membership_id = p_membership;
        COMMIT;
    END;
END$$
DELIMITER ;
