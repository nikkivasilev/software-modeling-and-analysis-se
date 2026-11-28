#!/usr/bin/env python3
"""Exports every TicketmasterDW table from the local Docker container to report/data as CSV."""
import csv
import subprocess
from pathlib import Path

TABLES = ["DimDate", "DimCustomer", "DimEvent", "DimVenue", "DimArtist", "DimPromoter", "DimTicketCategory",
          "DimPaymentMethod", "DimRefundReason", "FactTicketSales", "FactRefund", "FactCheckIn"]
OUT = Path(__file__).resolve().parent.parent / "report" / "data"


def query(sql):
    result = subprocess.run(
        ["docker", "exec", "ticketmaster-mssql", "/opt/mssql-tools18/bin/sqlcmd", "-C", "-S", "localhost", "-U", "sa",
         "-P", "Ticketmaster#Dev2026", "-d", "TicketmasterDW", "-b", "-I", "-W", "-h", "-1", "-s", "\t",
         "-Q", f"SET NOCOUNT ON; {sql}"],
        capture_output=True, text=True, check=True)
    return [line.split("\t") for line in result.stdout.splitlines() if line]


OUT.mkdir(parents=True, exist_ok=True)
for table in TABLES:
    columns = [row[0] for row in query(f"SELECT name FROM sys.columns WHERE object_id = OBJECT_ID('dbo.{table}') ORDER BY column_id")]
    rows = query(f"SELECT * FROM dbo.{table} ORDER BY 1")
    expected = int(query(f"SELECT COUNT(*) FROM dbo.{table}")[0][0])
    assert len(rows) == expected, (table, len(rows), expected)
    assert all(len(row) == len(columns) for row in rows), table
    # The byte order mark lets Power BI and Excel detect UTF-8.
    with open(OUT / f"{table}.csv", "w", newline="", encoding="utf-8-sig") as f:
        writer = csv.writer(f)
        writer.writerow(columns)
        writer.writerows(rows)
    print(f"{table}: {len(rows)} rows")
