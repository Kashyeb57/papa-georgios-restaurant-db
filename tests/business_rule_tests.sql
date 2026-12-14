-- Business rule tests for the Papa Georgios database
-- Run Papa_Georgios.sql first, on a test server, then run this file.
-- It adds sample data to pg_restaurant, tries each rule with a row that
-- should be accepted or rejected, and prints a PASS/FAIL table.
-- Every row in the last result should say PASS.
-- Drop pg_restaurant afterwards if you want a clean database again.

USE pg_restaurant;

-- Sample data
INSERT INTO job_role VALUES (1,'Chef','SALARIED'),(2,'Cook','HOURLY'),(3,'Manager','SALARIED');
INSERT INTO employee VALUES (1,'Antonio','Russo','1 A St','1980-01-01'),(2,'Dave','Miller','2 B St','1999-01-01'),(3,'Kenji','Sato','3 C St','1988-01-01'),(4,'Maria','G','4 D St','1975-01-01');
INSERT INTO employment_history VALUES (1,1,1,'ACTIVE','2020-01-01',NULL),(2,2,2,'ACTIVE','2022-01-01',NULL),(3,3,1,'ACTIVE','2021-01-01',NULL),(4,4,3,'ACTIVE','2010-01-01',NULL);
INSERT INTO certification VALUES (1,'Sushi'),(2,'ServSafe');
INSERT INTO employee_certification VALUES (1,1,1,'2020-01-01','2024-01-01'),(2,3,1,'2025-01-01','2027-01-01');
INSERT INTO menu_item VALUES (1,'Pepperoni Pizza',NULL),(2,'California Roll',NULL),(3,'Wings',NULL);
INSERT INTO serving_size VALUES (1,'Large'),(2,'Regular');
INSERT INTO menu_item_size VALUES (1,1),(2,2),(3,2);
INSERT INTO dish_certification VALUES (2,1);
INSERT INTO customer VALUES (1,'John'),(2,'Amy');
INSERT INTO customer_order VALUES (1,1,'2026-10-14 18:00:00'),(2,2,'2026-10-14 19:00:00');
INSERT INTO order_line VALUES (1,1,1,1,1,16.99),(2,1,3,2,1,13.99),(3,1,2,2,1,8.99),(4,2,1,1,1,16.99);
INSERT INTO promotion VALUES (1,'10% off order','WHOLE_ORDER','WHOLE_ORDER_DISCOUNT','2026-10-01','2026-10-31','PERCENT',10),
 (2,'$2 off wings','ITEM','ITEM_COUPON','2026-10-01','2026-10-31','FIXED',2),(3,'Summer','WHOLE_ORDER','WHOLE_ORDER_DISCOUNT','2026-06-01','2026-08-31','PERCENT',20);
INSERT INTO promotion_item VALUES (2,3);

INSERT INTO loyalty_membership VALUES (1,1,95),(2,2,10);
CREATE TABLE test_result (n INT AUTO_INCREMENT PRIMARY KEY, test VARCHAR(80), expected VARCHAR(16), actual VARCHAR(16), result VARCHAR(4), detail VARCHAR(500));
DELIMITER $$
CREATE PROCEDURE try_case(IN p_test VARCHAR(80), IN p_sql TEXT, IN p_should_pass BOOLEAN)
BEGIN
  DECLARE v_msg VARCHAR(480) DEFAULT '';
  DECLARE v_state VARCHAR(5) DEFAULT '';
  DECLARE v_ok BOOLEAN DEFAULT TRUE;
  BEGIN
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    BEGIN
      -- Record SQLSTATE + message: a reject must fail for the RIGHT reason,
      -- not just any exception. Detail column keeps both for the report.
      GET DIAGNOSTICS CONDITION 1 v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
      SET v_ok = FALSE;
    END;
    SET @case_sql = p_sql; PREPARE case_stmt FROM @case_sql; EXECUTE case_stmt; DEALLOCATE PREPARE case_stmt;
  END;
  INSERT INTO test_result (test, expected, actual, result, detail)
  VALUES (p_test, IF(p_should_pass,'accept','reject'), IF(v_ok,'accept','reject'),
          IF(v_ok = p_should_pass,'PASS','FAIL'),
          IF(v_ok, '', CONCAT('[', v_state, '] ', v_msg)));
END$$
DELIMITER ;
-- verify_case: like try_case but ALSO requires the rejection's SQLSTATE to
-- match -- proves the intended constraint fired, not an incidental error
-- (duplicate PK 23000, FK 1452, ...). CHECK violations surface as HY000
-- (errno 4025) on MySQL 8.4 -- confirmed by run 49200415002's K1 row --
-- trigger SIGNALs are 45000. p_sqlstate may list several accepted codes.
DELIMITER $$
CREATE PROCEDURE verify_case(IN p_test VARCHAR(80), IN p_sql TEXT, IN p_sqlstate VARCHAR(32))
BEGIN
  DECLARE v_msg VARCHAR(480) DEFAULT '';
  DECLARE v_state VARCHAR(5) DEFAULT '';
  DECLARE v_ok BOOLEAN DEFAULT FALSE;
  BEGIN
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    BEGIN GET DIAGNOSTICS CONDITION 1 v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT; SET v_ok = TRUE; END;
    SET @case_sql = p_sql; PREPARE case_stmt FROM @case_sql; EXECUTE case_stmt; DEALLOCATE PREPARE case_stmt;
  END;
  -- PASS only when the statement failed with EXACTLY the expected SQLSTATE.
  -- If it unexpectedly succeeded, v_ok stays FALSE and this records FAIL.
  INSERT INTO test_result (test, expected, actual, result, detail)
  VALUES (p_test, CONCAT('reject ', p_sqlstate), IF(v_ok, CONCAT('rejected ', v_state), 'accept'),
          -- p_sqlstate may be a comma list: MySQL reports CHECK violations as
          -- HY000 (errno 4025), not 3819, so K1 passes '3819,HY000'.
          IF(v_ok AND FIND_IN_SET(v_state, p_sqlstate) > 0,'PASS','FAIL'),
          IF(v_ok AND FIND_IN_SET(v_state, p_sqlstate) > 0, '', CONCAT('got [', v_state, '] ', v_msg)));
END$$
DELIMITER ;
CALL try_case('P1 whole-order promo in dates', "INSERT INTO order_promotion VALUES (1,1,3.00)", TRUE);
CALL try_case('P2 promo outside dates', "INSERT INTO order_promotion VALUES (2,3,1.00)", FALSE);
CALL try_case('P3 ITEM promo used as whole-order', "INSERT INTO order_promotion VALUES (2,2,1.00)", FALSE);
CALL try_case('P4 eligible item promo', "INSERT INTO order_line_promotion VALUES (2,2,2.00)", TRUE);
CALL try_case('P5 ineligible item promo', "INSERT INTO order_line_promotion VALUES (1,2,2.00)", FALSE);
CALL try_case('P6 seasonal category accepted', "INSERT INTO promotion VALUES (10,'Fall wings','ITEM','SEASONAL','2026-10-01','2026-10-31','FIXED',1)", TRUE);
CALL try_case('P7 manager special accepted', "INSERT INTO promotion VALUES (11,'Mgr special','WHOLE_ORDER','MANAGER_SPECIAL','2026-10-01','2026-10-31','PERCENT',5)", TRUE);
CALL try_case('P8 unknown category rejected', "INSERT INTO promotion VALUES (12,'x','ITEM','HOLIDAY','2026-10-01','2026-10-31','FIXED',1)", FALSE);
CALL try_case('P9 item coupon with order scope rejected', "INSERT INTO promotion VALUES (13,'x','WHOLE_ORDER','ITEM_COUPON','2026-10-01','2026-10-31','FIXED',1)", FALSE);
CALL try_case('C1 chef with current cert makes sushi', "INSERT INTO preparation_assignment VALUES (1,3,3,'2026-10-14 18:10:00')", TRUE);
CALL try_case('C2 chef with expired cert makes sushi', "INSERT INTO preparation_assignment VALUES (2,3,1,'2026-10-14 18:10:00')", FALSE);
CALL try_case('C3 cook makes plain pizza', "INSERT INTO preparation_assignment VALUES (3,4,2,'2026-10-14 19:10:00')", TRUE);
CALL try_case('C4 cook makes sushi', "INSERT INTO preparation_assignment VALUES (4,3,2,'2026-10-14 19:10:00')", FALSE);
CALL try_case('C5 manager makes pizza', "INSERT INTO preparation_assignment VALUES (5,4,4,'2026-10-14 19:10:00')", FALSE);
-- K0-K2/K5 use FRESH orders (7 and 8; 1-3 are taken above) with fresh
-- rating ids. K1 gets its OWN unrated order (8): order_rating.order_id is
-- UNIQUE, so rating order 7 a second time would ALSO reject K1 -- the
-- score CHECK must be the only thing that can reject it.
INSERT INTO customer_order VALUES (7,1,'2026-10-16 18:00:00'),(8,1,'2026-10-16 18:05:00');
CALL try_case('K0 first rating accepted', "INSERT INTO order_rating VALUES (10,7,5,4)", TRUE);
CALL verify_case('K1 rating 6 rejected by score CHECK', "INSERT INTO order_rating VALUES (11,8,6,5)", '3819,HY000');
CALL try_case('K2 BITCOIN payment rejected', "INSERT INTO payment VALUES (9,1,'BITCOIN',1.00,'2026-10-14 18:30:00')", FALSE);
CALL try_case('K3 self-supervision rejected', "INSERT INTO employee_supervisor VALUES (1,1)", FALSE);
CALL try_case('K4 size not offered for item rejected', "INSERT INTO order_line VALUES (9,1,1,2,1,9.99)", FALSE);
CALL try_case('F1 delete order with lines blocked', "DELETE FROM customer_order WHERE order_id=1", FALSE);
CALL try_case('S1 low stock opens alert', "INSERT INTO supply_category VALUES (1,'Dough (food)')", TRUE);
CALL try_case('S1b', "INSERT INTO supply VALUES (1,1,'Dough ball',30,40)", TRUE);
CALL try_case('K5 second rating for same order rejected', "INSERT INTO order_rating VALUES (12,7,4,4)", FALSE);
CALL try_case('K6 supply without category rejected', "INSERT INTO supply VALUES (5,NULL,'Napkins',10,5)", FALSE);
CALL try_case('J1 hourly assistant manager rejected', "INSERT INTO job_role VALUES (9,'Assistant Manager','HOURLY')", FALSE);
CALL try_case('J2 duplicate role name rejected', "INSERT INTO job_role VALUES (10,'Chef','SALARIED')", FALSE);
CALL try_case('J3 hourly waiter accepted', "INSERT INTO job_role VALUES (11,'Waiter','HOURLY')", TRUE);
CALL try_case('PR1 first current price accepted', "INSERT INTO menu_price_history VALUES (1,1,1,16.99,'2026-01-01 00:00:00',NULL)", TRUE);
CALL try_case('PR2 second overlapping current price rejected', "INSERT INTO menu_price_history VALUES (2,1,1,17.99,'2026-06-01 00:00:00',NULL)", FALSE);
CALL try_case('PR3 close old price', "UPDATE menu_price_history SET effective_end='2026-06-01 00:00:00' WHERE price_id=1", TRUE);
CALL try_case('PR4 new price after old one ends accepted', "INSERT INTO menu_price_history VALUES (3,1,1,17.99,'2026-06-01 00:00:00',NULL)", TRUE);
CALL try_case('D1 discount kind BANANA rejected', "INSERT INTO promotion VALUES (20,'x','ITEM','SEASONAL','2026-10-01','2026-10-31','BANANA',1)", FALSE);
CALL try_case('D2 120 percent discount rejected', "INSERT INTO promotion VALUES (21,'x','WHOLE_ORDER','SEASONAL','2026-10-01','2026-10-31','PERCENT',120)", FALSE);
CALL try_case('SH1 3-4 AM shift rejected', "INSERT INTO employee_schedule VALUES (1,2,'2026-10-14 03:00:00','2026-10-14 04:00:00')", FALSE);
CALL try_case('SH2 10 AM to midnight shift accepted', "INSERT INTO employee_schedule VALUES (2,2,'2026-10-14 10:00:00','2026-10-15 00:00:00')", TRUE);
CALL try_case('SH3 shift past midnight rejected', "INSERT INTO employee_schedule VALUES (3,2,'2026-10-14 18:00:00','2026-10-15 01:00:00')", FALSE);
CALL try_case('TE1 hourly cook clocks in', "INSERT INTO time_entry VALUES (1,2,'2026-10-14 10:00:00','2026-10-14 18:00:00')", TRUE);
CALL try_case('TE2 salaried manager clock-in rejected', "INSERT INTO time_entry VALUES (2,4,'2026-10-14 10:00:00','2026-10-14 18:00:00')", FALSE);
CALL try_case('H1 deactivating cook history used by a preparation rejected', "UPDATE employment_history SET employment_status='INACTIVE' WHERE history_id=2", FALSE);
CALL try_case('H2 renaming Cook role used by a preparation rejected', "UPDATE job_role SET role_name='Line Cook' WHERE role_id=2", FALSE);
CALL try_case('O1 order created before its lines accepted', "INSERT INTO customer_order VALUES (3,1,'2026-10-15 12:00:00')", TRUE);
CALL try_case('E0 add an assistant manager', "INSERT INTO job_role VALUES (12,'Assistant Manager','SALARIED')", TRUE);
CALL try_case('E0b', "INSERT INTO employee VALUES (5,'Sara','Lee','5 E St','1985-01-01')", TRUE);
CALL try_case('E0c', "INSERT INTO employment_history VALUES (5,5,12,'ACTIVE','2019-01-01',NULL)", TRUE);
CALL try_case('E1 assistant manager reports to manager', "INSERT INTO employee_supervisor VALUES (5,4)", TRUE);
CALL try_case('E2 cook reports to assistant manager', "INSERT INTO employee_supervisor VALUES (2,5)", TRUE);
CALL try_case('E3 chef reports to assistant manager', "INSERT INTO employee_supervisor VALUES (1,5)", TRUE);
CALL try_case('E7 chef reporting straight to manager rejected', "INSERT INTO employee_supervisor VALUES (3,4)", FALSE);
CALL try_case('E4 chef reporting to a cook rejected', "INSERT INTO employee_supervisor VALUES (3,2)", FALSE);
CALL try_case('E5 assistant manager reporting to a chef rejected', "INSERT INTO employee_supervisor VALUES (5,1)", FALSE);
CALL try_case('E6 cook reporting to manager too (two supervisors) accepted', "INSERT INTO employee_supervisor VALUES (2,4)", TRUE);
CALL try_case('R1 future-dated assistant manager', "INSERT INTO employee VALUES (20,'Fut','Ure','9 St','1990-01-01')", TRUE);
CALL try_case('R1b', "INSERT INTO employment_history VALUES (20,20,12,'ACTIVE','2099-01-01',NULL)", TRUE);
CALL try_case('R2 cook reporting to not-yet-hired supervisor rejected', "INSERT INTO employee_supervisor VALUES (2,20)", FALSE);
CALL try_case('R3 assistant manager turned cook while supervising rejected', "UPDATE employment_history SET role_id=2 WHERE history_id=5", FALSE);
CALL try_case('R4 assistant manager leaving while supervising rejected', "UPDATE employment_history SET end_date='2020-01-01' WHERE history_id=5", FALSE);
CALL try_case('R5 renaming in-use Assistant Manager role rejected', "UPDATE job_role SET role_name='Shift Lead' WHERE role_id=12", FALSE);
CALL try_case('L1 unpaid order gets no points', "CALL award_loyalty_points(1,1,1,1)", FALSE);
CALL try_case('L2 pay order 1', "INSERT INTO payment VALUES (1,1,'CREDIT_CARD',34.97,'2026-10-14 18:30:00')", TRUE);
CALL try_case('L3 settled order awards points + coupon', "CALL award_loyalty_points(1,1,1,1)", TRUE);
CALL try_case('L4 duplicate award rejected', "CALL award_loyalty_points(1,1,2,2)", FALSE);

SELECT * FROM test_result ORDER BY n;
SELECT (SELECT COUNT(*) FROM test_result WHERE result='PASS') AS passed,
       (SELECT COUNT(*) FROM test_result) AS total,
       (SELECT point_balance FROM loyalty_membership WHERE membership_id=1) AS balance_after_award,
       (SELECT COUNT(*) FROM loyalty_reward) AS coupons_issued,
       (SELECT COUNT(*) FROM stock_alert WHERE alert_status='OPEN') AS open_alerts;
