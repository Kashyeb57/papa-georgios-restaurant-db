"""Real dashboard smoke tests via Streamlit AppTest.

Executes dashboard/app.py itself (not a re-implementation), so a bad
Plotly kwarg or metric-key typo inside app.py fails CI. Fallback mode
(no DB_HOST) must render the labelled synthetic preview with the exact
seed KPIs ($148.37 / 5 orders / $29.67 avg / 2 alerts).
"""
import os

import pytest
from streamlit.testing.v1 import AppTest


@pytest.fixture(scope="module")
def fallback_app():
    os.environ.pop("DB_HOST", None)  # force fallback: no MySQL in this job
    at = AppTest.from_file("dashboard/app.py", default_timeout=60).run()
    assert not at.exception, f"app.py crashed: {at.exception}"
    return at


def test_app_runs_without_exception(fallback_app):
    assert not fallback_app.exception


def test_fallback_mode_is_labelled(fallback_app):
    infos = [i.value for i in fallback_app.info]
    assert any("Fallback" in v for v in infos), infos


def test_fallback_kpis_match_seed(fallback_app):
    metrics = {m.label: m.value for m in fallback_app.metric}
    assert metrics["Total paid revenue"] == "$148.37"
    assert metrics["Orders"] == "5"
    assert metrics["Avg ticket"] == "$29.67"
    assert metrics["Open low-stock alerts"] == "2"


def test_charts_and_tables_render(fallback_app):
    # plotly_chart elements + at least the alerts/stages dataframes render.
    assert len(fallback_app.get("plotly_chart")) >= 4
    assert len(fallback_app.dataframe) >= 2
