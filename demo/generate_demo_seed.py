"""Generate demo/seed_demo.sql for Papa Georgios (CS 488 extension).

Design rules learned from sql/Papa_Georgios.sql triggers:
- orders/lines/payments must satisfy award_loyalty_points exactly:
  paid == SUM(qty*price) - whole-order discounts - item discounts
- the seed CALLs the real award_loyalty_points procedure (initial balances
  below); it never hand-inserts loyalty events/rewards. Event timestamps are
  relative to each order (prep +10m, pay +30m, stages +35/+40/+45/+50m) and
  money uses Decimal, so no stage can precede its order.
- foreign_key_checks stays ON: rows are inserted in dependency order.
- item promo: promotion_type=ITEM + promotion_item covers the line's item,
  order date inside promo dates
- whole-order promo: promotion_type=WHOLE_ORDER, date inside promo dates
- certified dish (sushi) prep: active CHEF with current cert on prep date
- plain dish prep: active CHEF or COOK
- supervisor links: AsstMgr->Manager; Chef/Waiter/Driver->AsstMgr;
  Cook->AsstMgr or Manager; roles from CURRENT-date active history
  (so employment start dates must be <= today, no end_date)
- time_entry: HOURLY roles only
- one OPEN price period per item+size at a time
- supply alert: alert_id == supply_id; OPEN when stock < threshold
  (trigger inserts with CURRENT_TIMESTAMP - we mirror that shape)

All data is FICTIONAL demo data for this course project. IDs start at 101
so seed_demo.sql can run alongside the test file's sample data (IDs 1..)
on a demo database without colliding.
"""
import sqlite3
from datetime import datetime, timedelta
from decimal import Decimal, ROUND_HALF_UP

OUT = "demo/seed_demo.sql"

MENU = [
    # item_id, name, desc, size_id, price, needs_cert_id(0=none; demo cert ids are 101=Sushi,102=ServSafe,103=Pizza)
    (101, "Pepperoni Pizza", "Classic pepperoni, mozzarella", 1, 16.99, 0),
    (102, "Margherita Pizza", "San Marzano tomato, basil", 1, 14.99, 0),
    (103, "California Roll", "Crab, avocado, cucumber, tobiko", 2, 11.99, 101),
    (104, "Spicy Tuna Roll", "Tuna, spicy mayo, scallion", 2, 12.99, 101),
    (105, "Chicken Wings", "Six wings, choice of sauce", 2, 9.99, 0),
    (106, "Caesar Salad", "Romaine, parmesan, house dressing", 2, 8.99, 0),
    (107, "Garlic Breadsticks", "Four sticks, garlic butter", 2, 6.99, 0),
    (108, "Tiramisu", "Espresso-soaked ladyfingers, mascarpone", 2, 7.99, 0),
]

ROLES = [
    (101, "Manager", "SALARIED"),
    (102, "Assistant Manager", "SALARIED"),
    (103, "Chef", "SALARIED"),
    (104, "Cook", "HOURLY"),
    (105, "Waiter", "HOURLY"),
    (106, "Delivery Driver", "HOURLY"),
]

EMPLOYEES = [
    # id, first, last, role_id
    (101, "Maria", "Giordano", 101),   # Manager
    (102, "Sara", "Lee", 102),         # Assistant Manager
    (103, "Kenji", "Sato", 103),       # Chef (sushi cert current)
    (104, "Antonio", "Russo", 103),    # Chef (sushi cert EXPIRED 2024)
    (105, "Dave", "Miller", 104),      # Cook
    (106, "Priya", "Nair", 104),       # Cook
    (107, "Tom", "Baker", 105),        # Waiter
    (108, "Amy", "Chen", 105),         # Waiter
    (109, "Leo", "Park", 106),         # Driver
]

CUSTOMERS = [(101, "John Demo"), (102, "Amy Demo"), (103, "Sam Rivera"),
             (104, "Nina Patel"), (105, "Chris Novak")]


def money(x) -> str:
    return str(Decimal(str(x)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def main():
    L = []
    L.append("-- Papa Georgios DEMO seed (course-project extension; fictional data).")
    L.append("-- IDs start at 101. Run AFTER sql/Papa_Georgios.sql on a demo/test server.")
    L.append("-- Payments/loyalty amounts are computed to satisfy award_loyalty_points exactly.")
    L.append("USE pg_restaurant;")
    L.append("-- FK checks stay ON: inserts below follow dependency order.")
    L.append("")

    L.append("-- Roles / certs / staff")
    for rid, name, pay in ROLES:
        L.append(f"INSERT INTO job_role VALUES ({rid},'{name}','{pay}');")
    L.append("INSERT INTO certification VALUES (101,'Sushi'),(102,'ServSafe'),(103,'Pizza');")
    for i, (f, l, role) in enumerate([(e[1], e[2], e[3]) for e in EMPLOYEES], start=101):
        L.append(f"INSERT INTO employee VALUES ({i},'{f}','{l}','Demo address {i}','1990-01-01');")
        L.append(f"INSERT INTO employment_history VALUES ({i},{i},{role},'ACTIVE','2020-01-01',NULL);")
    # certs: Kenji(103) current sushi; Antonio(104) expired sushi; Dave pizza current
    L.append("INSERT INTO employee_certification VALUES (101,103,101,'2025-01-01','2027-12-31');")
    L.append("INSERT INTO employee_certification VALUES (102,104,101,'2020-01-01','2024-12-31');")
    L.append("INSERT INTO employee_certification VALUES (103,105,103,'2025-01-01','2027-12-31');")
    L.append("INSERT INTO employee_certification VALUES (104,103,102,'2025-01-01','2027-12-31');")
    # reporting links (valid TODAY: starts 2020, still active)
    links = [(102, 101), (103, 102), (104, 102), (105, 102), (106, 102),
             (107, 102), (108, 102), (109, 102), (105, 101)]
    for a, b in links:
        L.append(f"INSERT INTO employee_supervisor VALUES ({a},{b});")
    # pay rates + a schedule + one time entry (hourly cook clocks in)
    for i in (101, 102, 103, 104, 105, 106, 107, 108, 109):
        rate = "28.00" if i <= 102 else ("62.00" if i <= 104 else ("19.00" if i <= 106 else "16.00"))
        L.append(f"INSERT INTO pay_rate_history VALUES ({i},{i},{rate},'2026-01-01',NULL);")
    L.append("INSERT INTO employee_schedule VALUES (101,105,'2026-10-14 10:00:00','2026-10-14 18:00:00');")
    L.append("INSERT INTO time_entry VALUES (101,105,'2026-10-14 10:02:00','2026-10-14 18:05:00');")
    L.append("")

    L.append("-- Menu / sizes / prices (single open price period each)")
    L.append("INSERT INTO serving_size VALUES (1,'Large'),(2,'Regular');")
    for item_id, name, desc, size_id, price, cert in MENU:
        L.append(f"INSERT INTO menu_item VALUES ({item_id},'{name}','{desc}');")
        L.append(f"INSERT INTO menu_item_size VALUES ({item_id},{size_id});")
        L.append(f"INSERT INTO menu_price_history VALUES ({item_id},{item_id},{size_id},{money(price)},'2026-01-01 00:00:00',NULL);")
        if cert:
            L.append(f"INSERT INTO dish_certification VALUES ({item_id},{cert});")
    L.append("")

    L.append("-- Customers + loyalty STARTING balances (final balances come from the")
    L.append("-- real award_loyalty_points calls after each payment below).")
    for cid, name in CUSTOMERS:
        L.append(f"INSERT INTO customer VALUES ({cid},'{name}');")
    # starting: 101:95 (+36 -> 131 -> coupon, reset 0) 102:42 (+21=63) 103:18 (+32=50) 104:28 (+39=67) 105:0 (+16=16)
    L.append("INSERT INTO loyalty_membership VALUES (101,101,95),(102,102,42),(103,103,18),(104,104,28),(105,105,0);")
    L.append("")

    L.append("-- Promotions (Oct 2026 window used by demo orders)")
    L.append("INSERT INTO promotion VALUES (101,'10% off whole order','WHOLE_ORDER','WHOLE_ORDER_DISCOUNT','2026-10-01','2026-10-31','PERCENT',10);")
    L.append("INSERT INTO promotion VALUES (102,'$2 off wings','ITEM','ITEM_COUPON','2026-10-01','2026-10-31','FIXED',2);")
    L.append("INSERT INTO promotion VALUES (103,'Fall manager special 5%','WHOLE_ORDER','MANAGER_SPECIAL','2026-10-01','2026-10-31','PERCENT',5);")
    L.append("INSERT INTO promotion_item VALUES (102,105);")
    L.append("")

    L.append("-- Inventory (104 below threshold -> OPEN alert via trigger logic)")
    L.append("INSERT INTO supply_category VALUES (101,'Dough'),(102,'Seafood'),(103,'Produce'),(104,'Dry goods');")
    supplies = [
        (101, 101, "Pizza dough ball", 120, 40),
        (102, 102, "Sushi rice", 15, 20),      # low -> alert
        (103, 103, "Avocado", 30, 10),
        (104, 104, "Chicken wings (frozen)", 8, 25),  # low -> alert
        (105, 101, "Mozzarella", 60, 20),
    ]
    for sid, cat, name, qty, thr in supplies:
        L.append(f"INSERT INTO supply VALUES ({sid},{cat},'{name}',{qty},{thr});")
    L.append("INSERT INTO vendor VALUES (101,'Demo Foods Co','demo@example.com');")
    for sid, *_ in supplies:
        L.append(f"INSERT INTO vendor_supply VALUES (101,{sid});")
    L.append("")

    # Orders: (order_id, customer, timestamp, lines[(item,size,qty,price)], whole_promo, item_promos{line_idx:(promo,disc)}, pay_method, pay_parts)
    price = {m[0]: (m[3], m[4]) for m in MENU}
    def line(item, qty):
        sz, pr = price[item]
        return (item, sz, qty, pr)
    orders = [
        (101, 101, "2026-10-14 18:00:00", [line(101, 1), line(105, 1), line(103, 1)], None, True, "CREDIT_CARD"),
        (102, 102, "2026-10-14 18:20:00", [line(102, 1), line(106, 1)], 101, False, "CASH"),
        (103, 103, "2026-10-15 12:05:00", [line(104, 2), line(107, 1)], None, False, "CREDIT_CARD"),
        (104, 104, "2026-10-15 19:40:00", [line(101, 2), line(108, 1)], 103, False, "CREDIT_CARD"),
        (105, 105, "2026-10-16 13:15:00", [line(105, 1), line(106, 1)], None, True, "CASH"),
    ]
    line_id = 101
    pay_id = 101
    prep_id = 101
    L.append("-- Orders / lines / promos / payments (amounts computed exactly,")
    L.append("-- event times relative to each order; loyalty via the real procedure)")
    for oid, cid, ts, lines, whole, wings_item_promo, method in orders:
        base = datetime.strptime(ts, "%Y-%m-%d %H:%M:%S")
        def at(minutes: int) -> str:
            return (base + timedelta(minutes=minutes)).strftime("%Y-%m-%d %H:%M:%S")
        L.append(f"INSERT INTO customer_order VALUES ({oid},{cid},'{ts}');")
        subtotal = Decimal("0")
        this_lines = []
        for idx, (item, sz, qty, pr) in enumerate(lines):
            L.append(f"INSERT INTO order_line VALUES ({line_id},{oid},{item},{sz},{qty},{money(pr)});")
            subtotal += Decimal(str(pr)) * qty
            this_lines.append(line_id)
            line_id += 1
        discount = Decimal("0")
        if whole:
            pct = 10 if whole == 101 else 5
            discount = (subtotal * pct / 100).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
            L.append(f"INSERT INTO order_promotion VALUES ({oid},{whole},{money(discount)});")
        if wings_item_promo:
            # promo 102 is valid only for item 105 (Chicken Wings) per promotion_item
            wl = next(lid for lid, (it, *_r) in zip(this_lines, lines) if it == 105)
            L.append(f"INSERT INTO order_line_promotion VALUES ({wl},102,2.00);")
            discount += Decimal("2.00")
        due = subtotal - discount
        L.append(f"INSERT INTO payment VALUES ({pay_id},{oid},'{method}',{money(due)},'{at(30)}');")
        pay_id += 1
        # status trail MAKING(+35)->BAKING(+40)->PREPARING(+45)->ON_THE_WAY(+50),
        # all after this order's creation and payment times.
        for j, stage in enumerate(["MAKING", "BAKING", "PREPARING", "ON_THE_WAY"]):
            L.append(f"INSERT INTO order_status_update VALUES ({oid*10+j},{oid},'{stage}','{at(35 + j * 5)}');")
        # prep assignments (+10m): sushi lines by Kenji(103), others Dave(105)/Priya(106)
        for lid, (item, sz, qty, pr) in zip(this_lines, lines):
            who = 103 if item in (103, 104) else (105 if prep_id % 2 else 106)
            L.append(f"INSERT INTO preparation_assignment VALUES ({prep_id},{lid},{who},'{at(10)}');")
            prep_id += 1
        L.append(f"INSERT INTO order_rating VALUES ({oid},{oid},5,4);")
        # Real procedure: membership == customer for these demo rows (101..105).
        # Event ids 101..105 in order; reward id 101 is used only by order 101's
        # call (its balance crosses 100), the rest pass NULL (never inserted).
        reward_arg = "101" if oid == 101 else "NULL"
        L.append(f"CALL award_loyalty_points({cid},{oid},{oid},{reward_arg});")
    L.append("")
    L.append("-- Expected finals after the calls above: balances 101:0 (+$10 coupon reward),")
    L.append("-- 102:63, 103:50, 104:67, 105:16; events EARN_RESET(-95), EARN 21/32/39/16.")

    sql = "\n".join(L) + "\n"
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(sql)
    # also export fallback orders json for dashboard demo mode
    import json, os
    os.makedirs("demo", exist_ok=True)
    with open("demo/fallback_orders.json", "w", encoding="utf-8") as f:
        json.dump({"menu": MENU, "note": "Fictional demo data (CS488 extension). Mirrors seed_demo.sql."}, f, indent=1)
    print(f"wrote {OUT} ({len(sql)} chars, {sql.count(chr(10))} lines)")
    # sanity: recompute order 101 due
    sub = 16.99 + 9.99 + 11.99
    print("order101 due =", round(sub - 2.00, 2), "points=floor ->", int(sub - 2.00))


if __name__ == "__main__":
    main()
