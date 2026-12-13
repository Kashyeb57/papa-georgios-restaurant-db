-- Papa Georgios DEMO seed (course-project extension; fictional data).
-- IDs start at 101. Run AFTER sql/Papa_Georgios.sql on a demo/test server.
-- Payments/loyalty amounts are computed to satisfy award_loyalty_points exactly.
USE pg_restaurant;
SET FOREIGN_KEY_CHECKS=0;

-- Roles / certs / staff
INSERT INTO job_role VALUES (101,'Manager','SALARIED');
INSERT INTO job_role VALUES (102,'Assistant Manager','SALARIED');
INSERT INTO job_role VALUES (103,'Chef','SALARIED');
INSERT INTO job_role VALUES (104,'Cook','HOURLY');
INSERT INTO job_role VALUES (105,'Waiter','HOURLY');
INSERT INTO job_role VALUES (106,'Delivery Driver','HOURLY');
INSERT INTO certification VALUES (101,'Sushi'),(102,'ServSafe'),(103,'Pizza');
INSERT INTO employee VALUES (101,'Maria','Giordano','Demo address 101','1990-01-01');
INSERT INTO employment_history VALUES (101,101,101,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (102,'Sara','Lee','Demo address 102','1990-01-01');
INSERT INTO employment_history VALUES (102,102,102,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (103,'Kenji','Sato','Demo address 103','1990-01-01');
INSERT INTO employment_history VALUES (103,103,103,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (104,'Antonio','Russo','Demo address 104','1990-01-01');
INSERT INTO employment_history VALUES (104,104,103,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (105,'Dave','Miller','Demo address 105','1990-01-01');
INSERT INTO employment_history VALUES (105,105,104,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (106,'Priya','Nair','Demo address 106','1990-01-01');
INSERT INTO employment_history VALUES (106,106,104,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (107,'Tom','Baker','Demo address 107','1990-01-01');
INSERT INTO employment_history VALUES (107,107,105,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (108,'Amy','Chen','Demo address 108','1990-01-01');
INSERT INTO employment_history VALUES (108,108,105,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee VALUES (109,'Leo','Park','Demo address 109','1990-01-01');
INSERT INTO employment_history VALUES (109,109,106,'ACTIVE','2020-01-01',NULL);
INSERT INTO employee_certification VALUES (101,103,101,'2025-01-01','2027-12-31');
INSERT INTO employee_certification VALUES (102,104,101,'2020-01-01','2024-12-31');
INSERT INTO employee_certification VALUES (103,105,103,'2025-01-01','2027-12-31');
INSERT INTO employee_certification VALUES (104,103,102,'2025-01-01','2027-12-31');
INSERT INTO employee_supervisor VALUES (102,101);
INSERT INTO employee_supervisor VALUES (103,102);
INSERT INTO employee_supervisor VALUES (104,102);
INSERT INTO employee_supervisor VALUES (105,102);
INSERT INTO employee_supervisor VALUES (106,102);
INSERT INTO employee_supervisor VALUES (107,102);
INSERT INTO employee_supervisor VALUES (108,102);
INSERT INTO employee_supervisor VALUES (109,102);
INSERT INTO employee_supervisor VALUES (105,101);
INSERT INTO pay_rate_history VALUES (101,101,28.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (102,102,28.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (103,103,62.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (104,104,62.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (105,105,19.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (106,106,19.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (107,107,16.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (108,108,16.00,'2026-01-01',NULL);
INSERT INTO pay_rate_history VALUES (109,109,16.00,'2026-01-01',NULL);
INSERT INTO employee_schedule VALUES (101,105,'2026-10-14 10:00:00','2026-10-14 18:00:00');
INSERT INTO time_entry VALUES (101,105,'2026-10-14 10:02:00','2026-10-14 18:05:00');

-- Menu / sizes / prices (single open price period each)
INSERT INTO serving_size VALUES (1,'Large'),(2,'Regular');
INSERT INTO menu_item VALUES (101,'Pepperoni Pizza','Classic pepperoni, mozzarella');
INSERT INTO menu_item_size VALUES (101,1);
INSERT INTO menu_price_history VALUES (101,101,1,16.99,'2026-01-01 00:00:00',NULL);
INSERT INTO menu_item VALUES (102,'Margherita Pizza','San Marzano tomato, basil');
INSERT INTO menu_item_size VALUES (102,1);
INSERT INTO menu_price_history VALUES (102,102,1,14.99,'2026-01-01 00:00:00',NULL);
INSERT INTO menu_item VALUES (103,'California Roll','Crab, avocado, cucumber, tobiko');
INSERT INTO menu_item_size VALUES (103,2);
INSERT INTO menu_price_history VALUES (103,103,2,11.99,'2026-01-01 00:00:00',NULL);
INSERT INTO dish_certification VALUES (103,101);
INSERT INTO menu_item VALUES (104,'Spicy Tuna Roll','Tuna, spicy mayo, scallion');
INSERT INTO menu_item_size VALUES (104,2);
INSERT INTO menu_price_history VALUES (104,104,2,12.99,'2026-01-01 00:00:00',NULL);
INSERT INTO dish_certification VALUES (104,101);
INSERT INTO menu_item VALUES (105,'Chicken Wings','Six wings, choice of sauce');
INSERT INTO menu_item_size VALUES (105,2);
INSERT INTO menu_price_history VALUES (105,105,2,9.99,'2026-01-01 00:00:00',NULL);
INSERT INTO menu_item VALUES (106,'Caesar Salad','Romaine, parmesan, house dressing');
INSERT INTO menu_item_size VALUES (106,2);
INSERT INTO menu_price_history VALUES (106,106,2,8.99,'2026-01-01 00:00:00',NULL);
INSERT INTO menu_item VALUES (107,'Garlic Breadsticks','Four sticks, garlic butter');
INSERT INTO menu_item_size VALUES (107,2);
INSERT INTO menu_price_history VALUES (107,107,2,6.99,'2026-01-01 00:00:00',NULL);
INSERT INTO menu_item VALUES (108,'Tiramisu','Espresso-soaked ladyfingers, mascarpone');
INSERT INTO menu_item_size VALUES (108,2);
INSERT INTO menu_price_history VALUES (108,108,2,7.99,'2026-01-01 00:00:00',NULL);

-- Customers + loyalty (balances set directly; events below mirror awards)
INSERT INTO customer VALUES (101,'John Demo');
INSERT INTO customer VALUES (102,'Amy Demo');
INSERT INTO customer VALUES (103,'Sam Rivera');
INSERT INTO customer VALUES (104,'Nina Patel');
INSERT INTO customer VALUES (105,'Chris Novak');
INSERT INTO loyalty_membership VALUES (101,101,0),(102,102,63),(103,103,51),(104,104,67),(105,105,16);

-- Promotions (Oct 2026 window used by demo orders)
INSERT INTO promotion VALUES (101,'10% off whole order','WHOLE_ORDER','WHOLE_ORDER_DISCOUNT','2026-10-01','2026-10-31','PERCENT',10);
INSERT INTO promotion VALUES (102,'$2 off wings','ITEM','ITEM_COUPON','2026-10-01','2026-10-31','FIXED',2);
INSERT INTO promotion VALUES (103,'Fall manager special 5%','WHOLE_ORDER','MANAGER_SPECIAL','2026-10-01','2026-10-31','PERCENT',5);
INSERT INTO promotion_item VALUES (102,105);

-- Inventory (104 below threshold -> OPEN alert via trigger logic)
INSERT INTO supply_category VALUES (101,'Dough'),(102,'Seafood'),(103,'Produce'),(104,'Dry goods');
INSERT INTO supply VALUES (101,101,'Pizza dough ball',120,40);
INSERT INTO supply VALUES (102,102,'Sushi rice',15,20);
INSERT INTO supply VALUES (103,103,'Avocado',30,10);
INSERT INTO supply VALUES (104,104,'Chicken wings (frozen)',8,25);
INSERT INTO supply VALUES (105,101,'Mozzarella',60,20);
INSERT INTO vendor VALUES (101,'Demo Foods Co','demo@example.com');
INSERT INTO vendor_supply VALUES (101,101);
INSERT INTO vendor_supply VALUES (101,102);
INSERT INTO vendor_supply VALUES (101,103);
INSERT INTO vendor_supply VALUES (101,104);
INSERT INTO vendor_supply VALUES (101,105);

-- Orders / lines / promos / payments (amounts computed exactly)
INSERT INTO customer_order VALUES (101,101,'2026-10-14 18:00:00');
INSERT INTO order_line VALUES (101,101,101,1,1,16.99);
INSERT INTO order_line VALUES (102,101,105,2,1,9.99);
INSERT INTO order_line VALUES (103,101,103,2,1,11.99);
INSERT INTO order_line_promotion VALUES (102,102,2.00);
INSERT INTO payment VALUES (101,101,'CREDIT_CARD',36.97,'2026-10-14 18:30:00');
INSERT INTO order_status_update VALUES (1010,101,'MAKING','2026-10-14 18:30:00');
INSERT INTO order_status_update VALUES (1011,101,'BAKING','2026-10-14 18:35:00');
INSERT INTO order_status_update VALUES (1012,101,'PREPARING','2026-10-14 18:40:00');
INSERT INTO order_status_update VALUES (1013,101,'ON_THE_WAY','2026-10-14 18:45:00');
INSERT INTO preparation_assignment VALUES (101,101,105,'2026-10-14 18:10:00');
INSERT INTO preparation_assignment VALUES (102,102,106,'2026-10-14 18:10:00');
INSERT INTO preparation_assignment VALUES (103,103,103,'2026-10-14 18:10:00');
INSERT INTO order_rating VALUES (101,101,5,4);
INSERT INTO customer_order VALUES (102,102,'2026-10-14 18:20:00');
INSERT INTO order_line VALUES (104,102,102,1,1,14.99);
INSERT INTO order_line VALUES (105,102,106,2,1,8.99);
INSERT INTO order_promotion VALUES (102,101,2.40);
INSERT INTO payment VALUES (102,102,'CASH',21.58,'2026-10-14 18:30:00');
INSERT INTO order_status_update VALUES (1020,102,'MAKING','2026-10-14 18:30:00');
INSERT INTO order_status_update VALUES (1021,102,'BAKING','2026-10-14 18:35:00');
INSERT INTO order_status_update VALUES (1022,102,'PREPARING','2026-10-14 18:40:00');
INSERT INTO order_status_update VALUES (1023,102,'ON_THE_WAY','2026-10-14 18:45:00');
INSERT INTO preparation_assignment VALUES (104,104,106,'2026-10-14 18:10:00');
INSERT INTO preparation_assignment VALUES (105,105,105,'2026-10-14 18:10:00');
INSERT INTO order_rating VALUES (102,102,5,4);
INSERT INTO customer_order VALUES (103,103,'2026-10-15 12:05:00');
INSERT INTO order_line VALUES (106,103,104,2,2,12.99);
INSERT INTO order_line VALUES (107,103,107,2,1,6.99);
INSERT INTO payment VALUES (103,103,'CREDIT_CARD',32.97,'2026-10-15 18:30:00');
INSERT INTO order_status_update VALUES (1030,103,'MAKING','2026-10-15 18:30:00');
INSERT INTO order_status_update VALUES (1031,103,'BAKING','2026-10-15 18:35:00');
INSERT INTO order_status_update VALUES (1032,103,'PREPARING','2026-10-15 18:40:00');
INSERT INTO order_status_update VALUES (1033,103,'ON_THE_WAY','2026-10-15 18:45:00');
INSERT INTO preparation_assignment VALUES (106,106,103,'2026-10-15 18:10:00');
INSERT INTO preparation_assignment VALUES (107,107,105,'2026-10-15 18:10:00');
INSERT INTO order_rating VALUES (103,103,5,4);
INSERT INTO customer_order VALUES (104,104,'2026-10-15 19:40:00');
INSERT INTO order_line VALUES (108,104,101,1,2,16.99);
INSERT INTO order_line VALUES (109,104,108,2,1,7.99);
INSERT INTO order_promotion VALUES (104,103,2.10);
INSERT INTO payment VALUES (104,104,'CREDIT_CARD',39.87,'2026-10-15 18:30:00');
INSERT INTO order_status_update VALUES (1040,104,'MAKING','2026-10-15 18:30:00');
INSERT INTO order_status_update VALUES (1041,104,'BAKING','2026-10-15 18:35:00');
INSERT INTO order_status_update VALUES (1042,104,'PREPARING','2026-10-15 18:40:00');
INSERT INTO order_status_update VALUES (1043,104,'ON_THE_WAY','2026-10-15 18:45:00');
INSERT INTO preparation_assignment VALUES (108,108,106,'2026-10-15 18:10:00');
INSERT INTO preparation_assignment VALUES (109,109,105,'2026-10-15 18:10:00');
INSERT INTO order_rating VALUES (104,104,5,4);
INSERT INTO customer_order VALUES (105,105,'2026-10-16 13:15:00');
INSERT INTO order_line VALUES (110,105,105,2,1,9.99);
INSERT INTO order_line VALUES (111,105,106,2,1,8.99);
INSERT INTO order_line_promotion VALUES (110,102,2.00);
INSERT INTO payment VALUES (105,105,'CASH',16.98,'2026-10-16 18:30:00');
INSERT INTO order_status_update VALUES (1050,105,'MAKING','2026-10-16 18:30:00');
INSERT INTO order_status_update VALUES (1051,105,'BAKING','2026-10-16 18:35:00');
INSERT INTO order_status_update VALUES (1052,105,'PREPARING','2026-10-16 18:40:00');
INSERT INTO order_status_update VALUES (1053,105,'ON_THE_WAY','2026-10-16 18:45:00');
INSERT INTO preparation_assignment VALUES (110,110,106,'2026-10-16 18:10:00');
INSERT INTO preparation_assignment VALUES (111,111,105,'2026-10-16 18:10:00');
INSERT INTO order_rating VALUES (105,105,5,4);

-- Loyalty awards: order 101 (95 + 36 = 131 -> $10 coupon, reset to 0);
-- order 102 (42 + floor(21.58)=63); balances above are post-award finals.
INSERT INTO loyalty_reward VALUES (101,101,CURRENT_DATE,10.00,NULL);
INSERT INTO loyalty_event VALUES (101,101,101,'EARN_RESET',-95,CURRENT_TIMESTAMP);
INSERT INTO loyalty_event VALUES (102,102,102,'EARN',21,CURRENT_TIMESTAMP);
INSERT INTO loyalty_event VALUES (103,103,103,'EARN',33,CURRENT_TIMESTAMP);
INSERT INTO loyalty_event VALUES (104,104,104,'EARN',39,CURRENT_TIMESTAMP);
INSERT INTO loyalty_event VALUES (105,105,105,'EARN',16,CURRENT_TIMESTAMP);
SET FOREIGN_KEY_CHECKS=1;
-- NOTE: membership balances above are post-award finals (101 reset to 0 + $10 coupon).

