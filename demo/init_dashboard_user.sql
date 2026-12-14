-- Read-only dashboard user (portfolio extension; NOT part of the graded core).
-- Applied by docker-entrypoint-initdb.d AFTER the schema+views+seed (04_*).
-- The Streamlit dashboard connects as pg_dashboard (SELECT only on
-- pg_restaurant.*) instead of root. Password comes from the DB_PASS env var
-- via MYSQL_PWD-style init: compose passes it as a build-time literal only
-- for the local demo; for any real deployment, generate it outside git.
-- NOTE: this file contains a DEFAULT local-only password matching .env.example
-- (demo_only). Override by editing the line below before any non-local use.
USE pg_restaurant;
CREATE USER IF NOT EXISTS 'pg_dashboard'@'%' IDENTIFIED BY 'demo_only';
GRANT SELECT ON pg_restaurant.* TO 'pg_dashboard'@'%';
FLUSH PRIVILEGES;
