"""Papa Georgios demo dashboard (Streamlit, read-only).

Portfolio extension for the CS 488 MySQL project. Connects to MySQL when
DB_* env vars are set; otherwise shows clearly-labelled synthetic fallback
data that mirrors demo/seed_demo.sql so recruiters can preview instantly.

Run locally:  streamlit run dashboard/app.py
Run in Docker: docker compose up --build  (see ../docker-compose.yml)
"""
import os

import pandas as pd
import plotly.express as px
import streamlit as st

st.set_page_config(page_title="Papa Georgios — Demo Dashboard", layout="wide")
st.title("Papa Georgios — Restaurant Database Demo")
st.caption(
    "Portfolio extension of a CS 488 database project (36 tables, 32 triggers, "
    "61 business-rule tests). All figures below are fictional demo data."
)

# ---------------------------------------------------------------- fallback ---
# Mirrors demo/seed_demo.sql exactly (payments: 36.97 / 21.58 / 32.97 / 39.87 / 16.98).
FALLBACK = {
    "by_item": pd.DataFrame([
        ("Pepperoni Pizza", 3, 50.97), ("Margherita Pizza", 1, 14.99),
        ("California Roll", 1, 11.99), ("Spicy Tuna Roll", 2, 25.98),
        ("Chicken Wings", 2, 19.98), ("Caesar Salad", 2, 17.98),
        ("Garlic Breadsticks", 1, 6.99), ("Tiramisu", 1, 7.99),
    ], columns=["item_name", "units_sold", "gross_revenue"]),
    "by_day": pd.DataFrame([
        ("2026-10-14", 2, 58.55), ("2026-10-15", 2, 72.84), ("2026-10-16", 1, 16.98),
    ], columns=["order_day", "orders", "amount_paid"]),
    "promo": pd.DataFrame([
        ("WHOLE_ORDER_DISCOUNT", 1, 2.40), ("ITEM_COUPON", 2, 4.00),
        ("MANAGER_SPECIAL", 1, 2.10),
    ], columns=["promotion_category", "applications", "total_discount"]),
    "prep": pd.DataFrame([
        ("Kenji Sato", "Chef", 2), ("Dave Miller", "Cook", 5), ("Priya Nair", "Cook", 4),
    ], columns=["employee_name", "role_name", "preparations"]),
    "alerts": pd.DataFrame([
        ("Sushi rice", 15, 20), ("Chicken wings (frozen)", 8, 25),
    ], columns=["supply_name", "stock_quantity", "reorder_threshold"]),
    "kpi": {"revenue": 148.37, "orders": 5, "avg_ticket": 29.67, "open_alerts": 2},
    "stages": pd.DataFrame([
        (101, "ON_THE_WAY"), (102, "ON_THE_WAY"), (103, "ON_THE_WAY"),
        (104, "ON_THE_WAY"), (105, "ON_THE_WAY"),
    ], columns=["order_id", "stage_code"]),
}

QUERIES = {
    "by_item": """SELECT m.item_name, SUM(l.quantity) units_sold,
                         SUM(l.quantity*l.unit_price_at_order) gross_revenue
                  FROM order_line l JOIN menu_item m USING(menu_item_id)
                  GROUP BY m.item_name ORDER BY gross_revenue DESC""",
    "by_day": "SELECT * FROM v_revenue_by_day ORDER BY order_day",
    "promo": "SELECT * FROM v_promo_usage",
    "prep": "SELECT * FROM v_prep_by_employee ORDER BY preparations DESC",
    "alerts": "SELECT * FROM v_open_stock_alerts",
    "stages": "SELECT order_id, stage_code FROM v_latest_order_stage ORDER BY order_id",
    "kpi": """SELECT COALESCE(SUM(amount),0) revenue, COUNT(DISTINCT order_id) orders,
                     COALESCE(SUM(amount),0)/NULLIF(COUNT(DISTINCT order_id),0) avg_ticket
              FROM payment""",
}


def load_data():
    host = os.getenv("DB_HOST", "")
    if not host:
        return FALLBACK, False
    conn = None
    try:
        import pymysql
        conn = pymysql.connect(
            host=host, port=int(os.getenv("DB_PORT", "3306")),
            user=os.getenv("DB_USER", "root"),
            password=os.getenv("DB_PASS", "demo_only"),
            database=os.getenv("DB_NAME", "pg_restaurant"),
        )
        with conn.cursor() as cur:
            data = {}
            for key, q in QUERIES.items():
                cur.execute(q)
                cols = [d[0] for d in cur.description]
                data[key] = pd.DataFrame(cur.fetchall(), columns=cols)
        k = data["kpi"].iloc[0]
        data["kpi"] = {"revenue": float(k["revenue"]), "orders": int(k["orders"]),
                       "avg_ticket": float(k["avg_ticket"] or 0),
                       "open_alerts": len(data["alerts"])}
        return data, True
    except Exception as exc:  # never crash the preview
        st.warning(f"MySQL not reachable ({exc.__class__.__name__}); showing labelled fallback data.")
        return FALLBACK, False
    finally:
        if conn is not None:
            conn.close()


data, live = load_data()
mode = "Live from MySQL (pg_restaurant)" if live else "Fallback synthetic preview (mirrors demo/seed_demo.sql — MySQL not connected)"
st.info(mode)

kpi = data["kpi"]
c1, c2, c3, c4 = st.columns(4)
c1.metric("Total paid revenue", f"${kpi['revenue']:,.2f}")
c2.metric("Orders", kpi["orders"])
c3.metric("Avg ticket", f"${kpi['avg_ticket']:,.2f}")
c4.metric("Open low-stock alerts", kpi["open_alerts"])

left, right = st.columns(2)
with left:
    st.subheader("Gross revenue by menu item")
    fig_items = px.bar(data["by_item"], x="item_name", y="gross_revenue",
                       color="item_name",
                       labels={"gross_revenue": "$", "item_name": ""})
    fig_items.update_layout(showlegend=False)
    st.plotly_chart(fig_items, use_container_width=True)
    st.subheader("Paid revenue by day")
    st.plotly_chart(px.line(data["by_day"], x="order_day", y="amount_paid", markers=True), use_container_width=True)
with right:
    st.subheader("Promotion usage")
    st.plotly_chart(px.bar(data["promo"], x="promotion_category", y="total_discount",
                           labels={"total_discount": "discount $"}), use_container_width=True)
    st.subheader("Preparations by employee (certified-dish rules in triggers)")
    st.plotly_chart(px.bar(data["prep"], x="employee_name", y="preparations",
                           color="role_name"), use_container_width=True)

st.subheader("Open low-stock alerts (fired by supply triggers)")
st.dataframe(data["alerts"], use_container_width=True)
st.subheader("Latest kitchen stage per order (feeds the 3D floor plan)")
st.dataframe(data["stages"], use_container_width=True)
st.caption("Read-only demo. Base schema: sql/Papa_Georgios.sql · tests: tests/business_rule_tests.sql (61 cases) · seed: demo/seed_demo.sql")
