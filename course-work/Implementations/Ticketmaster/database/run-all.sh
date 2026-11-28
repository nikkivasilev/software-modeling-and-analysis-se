#!/bin/sh
# Runs every SQL script against the local Docker container. This recreates both databases.
set -e
cd "$(dirname "$0")"

for script in 01_create_database.sql 02_programmability.sql 03_seed_data.sql 04_tests.sql \
    05_create_warehouse.sql 06_load_warehouse.sql 07_warehouse_checks.sql; do
    echo "== $script"
    docker exec -i ticketmaster-mssql /opt/mssql-tools18/bin/sqlcmd -C -S localhost -U sa \
        -P 'Ticketmaster#Dev2026' -b -I < "$script"
done
