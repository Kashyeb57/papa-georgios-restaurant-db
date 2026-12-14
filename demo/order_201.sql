-- Fresh order 201 for the live loyalty demo (DEMO.md section).
-- Run AFTER sql/Papa_Georgios.sql + demo/seed_demo.sql on pg_restaurant.
-- Customer 105 pays in full, then the real procedure awards floor(21.98)=21
-- points (balance 16 -> 37, no coupon). Seeds 101-105 already have events,
-- so awarding them again would (correctly) be rejected by the procedure.
USE pg_restaurant;

INSERT INTO customer_order VALUES (201, 105, '2026-10-16 15:00:00');
INSERT INTO order_line VALUES (201, 201, 102, 1, 1, 14.99);
INSERT INTO order_line VALUES (202, 201, 107, 2, 1, 6.99);
INSERT INTO payment VALUES (201, 201, 'CREDIT_CARD', 21.98, '2026-10-16 15:30:00');

CALL award_loyalty_points(105, 201, 902, 902);

-- Verify: balance should now be 37 (16 + 21), event 902 = EARN +21.
SELECT membership_id, point_balance FROM loyalty_membership WHERE membership_id = 105;
SELECT event_id, event_type, points_change FROM loyalty_event WHERE event_id = 902;
