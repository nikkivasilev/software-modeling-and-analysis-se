# Building the Power BI report

Do this on the Windows PC with Power BI Desktop installed. You only need the `report/data` folder, so SQL Server and Docker aren't required. It should take about 30–45 minutes.

The brief requires at least 3 visualizations. This plan has 6, plus cards and slicers.

## 1. Copy the data

Copy the whole `report` folder to the Windows PC, using your GitHub fork, a USB stick or cloud storage.

## 2. Set the locale first

The CSV files use a dot for decimals (`49.30`). On a Windows PC with Bulgarian regional settings, Power BI may read that incorrectly.

1. Open Power BI Desktop and start a blank report.
2. Go to **File > Options and settings > Options**.
3. Under **Current File > Regional Settings**, set **Locale for import** to **English (United States)**.
4. Click **OK**.

## 3. Load the 12 files

For each CSV in `report/data`:

1. Go to **Home > Get data > Text/CSV** and pick the file.
2. Check that the delimiter is **Comma** and the preview looks right.
3. Click **Load**.

Then check the types in **Table view**:

| Columns | Type |
|---|---|
| `price_paid`, `list_price`, `discount_amount`, `refund_amount` | Decimal number |
| `full_date`, `registered_date` | Date |
| `start_datetime` | Date/time |
| Columns ending in `_key` or `_id` | Whole number |

## 4. Check the relationships

Open **Model view**. Power BI creates some relationships by itself, and it may get some wrong.

**Delete** any relationship that:
- connects two fact tables, for example on `ticket_id`
- uses a column other than a `_key` column, for example `name` or `country`

**Create** any that are missing. Every relationship is **one-to-many** from the dimension to the fact, with **single** cross-filter direction. There should be exactly 22:

| Dimension key | FactTicketSales | FactRefund | FactCheckIn |
|---|---|---|---|
| `DimDate[date_key]` | Yes | Yes | Yes |
| `DimCustomer[customer_key]` | Yes | Yes | Yes |
| `DimEvent[event_key]` | Yes | Yes | Yes |
| `DimVenue[venue_key]` | Yes | Yes | Yes |
| `DimArtist[artist_key]` | Yes | Yes | Yes |
| `DimTicketCategory[category_key]` | Yes | Yes | Yes |
| `DimPromoter[promoter_key]` | Yes | Yes | No |
| `DimPaymentMethod[payment_method_key]` | Yes | No | No |
| `DimRefundReason[refund_reason_key]` | No | Yes | No |

## 5. Prepare the date table

1. Select `DimDate`, then **Table tools > Mark as date table**, and choose `full_date`.
2. Select `month_name`, then **Column tools > Sort by column > month_number**.
3. Select `year_number`, then set **Summarization** to **Don't summarize**.

## 6. Add the measures

Select `FactTicketSales`, click **New measure** and add each one. The total is what each measure should show with no filters applied.

```dax
Gross Sales = SUM(FactTicketSales[price_paid])
```
Total: **507,426.50**

```dax
Tickets Sold = SUM(FactTicketSales[ticket_count])
```
Total: **7,982**

```dax
Refund Amount = SUM(FactRefund[refund_amount])
```
Total: **54,807.40**

```dax
Net Revenue = [Gross Sales] - [Refund Amount]
```
Total: **452,619.10**

```dax
Tickets Refunded = COUNTROWS(FactRefund)
```
Total: **801**

```dax
Refund Rate = DIVIDE([Tickets Refunded], [Tickets Sold])
```
Total: **10.04%** (format it as a percentage)

```dax
Check-ins = SUM(FactCheckIn[checkin_count])
```
Total: **5,777**

**If the totals don't match, stop and fix this first.** A wrong total usually means the locale in step 2 or a data type in step 3 is wrong. Numbers that are far too large are the typical sign of misread decimals.

## 7. Build the visuals

| # | Visual | Fields | What you should see |
|---|---|---|---|
| 1 | **Cards** | Gross Sales, Net Revenue, Tickets Sold, Refund Rate | The totals above |
| 2 | **Line chart:** sales over time | X-axis: `year_number` then `month_name`. Y-axis: Gross Sales | Highest month is August 2025, at 47,971.95 |
| 3 | **Bar chart:** top 10 headliners | Y-axis: `DimArtist[name]`. X-axis: Gross Sales. Add a Top N filter of 10 by Gross Sales | Mira Solane 65,390.35, Iron Meridian 56,708.55, Young Sable 37,413.90 |
| 4 | **Bar chart:** sales by genre | Y-axis: `DimArtist[genre]`. X-axis: Gross Sales | Pop 143,722.45, Rock 91,787.20, Hip-Hop 78,224.15 |
| 5 | **Donut chart:** payment methods | Legend: `DimPaymentMethod[method]`. Values: Gross Sales | Card 308,190.10, ApplePay 76,626.85, GooglePay 74,429.75, PayPal 48,179.80 |
| 6 | **Bar chart:** refunds by reason | Y-axis: `DimRefundReason[reason]`. X-axis: Refund Amount | Event cancelled 41,504.25 is by far the largest |

Also add two **slicers**: `DimDate[year_number]` and `DimVenue[country]`.

These values were calculated directly from the warehouse. The visuals themselves haven't been built or tested in Power BI yet.

## 8. Things to be ready to explain

- **Dates:** sales use the order date, and refunds use the refund date. A refund therefore reduces Net Revenue in the month it happened, not the month of the sale.
- **Year totals:** 2024 only has early sales for 2025 events (7,499.55), and 2026 runs up to the data's end date of 30 October 2026.
- **Artists:** each ticket counts toward the event's headliner only, so festival sales aren't double-counted.
- **Currency:** the data has no currency, so don't add a currency symbol unless you also document one.

## 9. Save your work

Save these in the `report` folder:

- `ticketmaster-report.pbix`: the report itself
- `ticketmaster-report.png` or `.pdf`: use **File > Export > Export to PDF**, or take a screenshot, so it can be seen without Power BI

## If the data changes

Run this on the Mac with the Docker container running, then use **Home > Refresh** in Power BI after copying the new files. Keep the same file path, or update it under **Transform data > Data source settings**.

```bash
python3 database/export_warehouse.py
```
