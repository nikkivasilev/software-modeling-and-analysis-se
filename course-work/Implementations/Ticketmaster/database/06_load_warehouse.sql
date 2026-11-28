-- Ticketmaster: ETL from TicketmasterDB to TicketmasterDW.
-- Dimensions are updated in place so their keys stay stable, and facts are rebuilt on every load.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE TicketmasterDW;
GO

-- Every ticket with the warehouse keys of everything it relates to.
CREATE OR ALTER VIEW dbo.vw_TicketKeys
AS
SELECT
    t.ticket_id,
    t.order_id,
    t.status AS ticket_status,
    t.price_paid,
    c.price AS list_price,
    o.order_date,
    e.start_datetime,
    dc.customer_key,
    de.event_key,
    dv.venue_key,
    da.artist_key,
    dp.promoter_key,
    dtc.category_key
FROM TicketmasterDB.dbo.Ticket AS t
JOIN TicketmasterDB.dbo.[Order] AS o ON o.order_id = t.order_id
JOIN TicketmasterDB.dbo.TicketCategory AS c ON c.category_id = t.category_id
JOIN TicketmasterDB.dbo.Event AS e ON e.event_id = c.event_id
JOIN TicketmasterDB.dbo.EventArtist AS ea ON ea.event_id = e.event_id AND ea.billing_order = 1
JOIN dbo.DimCustomer AS dc ON dc.customer_id = o.customer_id
JOIN dbo.DimEvent AS de ON de.event_id = e.event_id
JOIN dbo.DimVenue AS dv ON dv.venue_id = e.venue_id
JOIN dbo.DimArtist AS da ON da.artist_id = ea.artist_id
JOIN dbo.DimPromoter AS dp ON dp.promoter_id = e.promoter_id
JOIN dbo.DimTicketCategory AS dtc ON dtc.category_id = c.category_id;
GO

CREATE OR ALTER PROCEDURE dbo.sp_LoadWarehouse
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Dimensions -------------------------------------------------------------------------------

        WITH days AS (
            SELECT CAST('2023-01-01' AS DATE) AS d
            UNION ALL
            SELECT DATEADD(DAY, 1, d) FROM days WHERE d < '2027-12-31'
        )
        INSERT INTO dbo.DimDate (date_key, full_date, day_of_month, month_number, month_name,
                                 quarter_number, year_number, day_name, is_weekend)
        SELECT CONVERT(INT, CONVERT(CHAR(8), d, 112)), d, DAY(d), MONTH(d), DATENAME(MONTH, d),
               DATEPART(QUARTER, d), YEAR(d), DATENAME(WEEKDAY, d),
               CASE WHEN DATENAME(WEEKDAY, d) IN ('Saturday', 'Sunday') THEN 1 ELSE 0 END
        FROM days
        WHERE NOT EXISTS (SELECT 1 FROM dbo.DimDate AS x WHERE x.full_date = days.d)
        OPTION (MAXRECURSION 0);

        MERGE dbo.DimCustomer AS target
        USING (SELECT customer_id, first_name + N' ' + last_name AS full_name, email, country,
                      CAST(registered_at AS DATE) AS registered_date
               FROM TicketmasterDB.dbo.Customer) AS source
        ON target.customer_id = source.customer_id
        WHEN MATCHED THEN UPDATE SET full_name = source.full_name, email = source.email,
                                     country = source.country, registered_date = source.registered_date
        WHEN NOT MATCHED THEN INSERT (customer_id, full_name, email, country, registered_date)
                              VALUES (source.customer_id, source.full_name, source.email, source.country, source.registered_date);

        MERGE dbo.DimEvent AS target
        USING TicketmasterDB.dbo.Event AS source
        ON target.event_id = source.event_id
        WHEN MATCHED THEN UPDATE SET name = source.name, start_datetime = source.start_datetime, status = source.status
        WHEN NOT MATCHED THEN INSERT (event_id, name, start_datetime, status)
                              VALUES (source.event_id, source.name, source.start_datetime, source.status);

        MERGE dbo.DimVenue AS target
        USING TicketmasterDB.dbo.Venue AS source
        ON target.venue_id = source.venue_id
        WHEN MATCHED THEN UPDATE SET name = source.name, city = source.city, country = source.country, capacity = source.capacity
        WHEN NOT MATCHED THEN INSERT (venue_id, name, city, country, capacity)
                              VALUES (source.venue_id, source.name, source.city, source.country, source.capacity);

        MERGE dbo.DimArtist AS target
        USING TicketmasterDB.dbo.Artist AS source
        ON target.artist_id = source.artist_id
        WHEN MATCHED THEN UPDATE SET name = source.name, genre = source.genre, country = source.country
        WHEN NOT MATCHED THEN INSERT (artist_id, name, genre, country)
                              VALUES (source.artist_id, source.name, source.genre, source.country);

        MERGE dbo.DimPromoter AS target
        USING TicketmasterDB.dbo.Promoter AS source
        ON target.promoter_id = source.promoter_id
        WHEN MATCHED THEN UPDATE SET name = source.name, contact_email = source.contact_email
        WHEN NOT MATCHED THEN INSERT (promoter_id, name, contact_email)
                              VALUES (source.promoter_id, source.name, source.contact_email);

        MERGE dbo.DimTicketCategory AS target
        USING TicketmasterDB.dbo.TicketCategory AS source
        ON target.category_id = source.category_id
        WHEN MATCHED THEN UPDATE SET name = source.name, list_price = source.price, quantity_available = source.quantity_available
        WHEN NOT MATCHED THEN INSERT (category_id, name, list_price, quantity_available)
                              VALUES (source.category_id, source.name, source.price, source.quantity_available);

        INSERT INTO dbo.DimPaymentMethod (method)
        SELECT DISTINCT p.method
        FROM TicketmasterDB.dbo.Payment AS p
        WHERE NOT EXISTS (SELECT 1 FROM dbo.DimPaymentMethod AS x WHERE x.method = p.method);

        INSERT INTO dbo.DimRefundReason (reason)
        SELECT DISTINCT ISNULL(r.reason, N'Not specified')
        FROM TicketmasterDB.dbo.Refund AS r
        WHERE NOT EXISTS (SELECT 1 FROM dbo.DimRefundReason AS x WHERE x.reason = ISNULL(r.reason, N'Not specified'));

        -- Facts ------------------------------------------------------------------------------------

        TRUNCATE TABLE dbo.FactTicketSales;
        TRUNCATE TABLE dbo.FactRefund;
        TRUNCATE TABLE dbo.FactCheckIn;

        -- A ticket counts as sold once its order is paid, even if it was refunded later.
        INSERT INTO dbo.FactTicketSales (date_key, customer_key, event_key, venue_key, artist_key, promoter_key,
                                         category_key, payment_method_key, ticket_id, order_id,
                                         price_paid, list_price, discount_amount, ticket_count)
        SELECT CONVERT(INT, CONVERT(CHAR(8), k.order_date, 112)), k.customer_key, k.event_key, k.venue_key, k.artist_key,
               k.promoter_key, k.category_key, pm.payment_method_key, k.ticket_id, k.order_id,
               k.price_paid, k.list_price, k.list_price - k.price_paid, 1
        FROM dbo.vw_TicketKeys AS k
        JOIN TicketmasterDB.dbo.Payment AS p ON p.order_id = k.order_id AND p.status = 'Succeeded'
        JOIN dbo.DimPaymentMethod AS pm ON pm.method = p.method
        WHERE k.ticket_status IN ('Paid', 'Used', 'Refunded');

        INSERT INTO dbo.FactRefund (date_key, customer_key, event_key, venue_key, artist_key, promoter_key,
                                    category_key, refund_reason_key, ticket_id, refund_amount, price_paid, days_before_event)
        SELECT CONVERT(INT, CONVERT(CHAR(8), r.refunded_at, 112)), k.customer_key, k.event_key, k.venue_key, k.artist_key,
               k.promoter_key, k.category_key, rr.refund_reason_key, k.ticket_id, r.amount, k.price_paid,
               DATEDIFF(DAY, r.refunded_at, k.start_datetime)
        FROM TicketmasterDB.dbo.Refund AS r
        JOIN dbo.vw_TicketKeys AS k ON k.ticket_id = r.ticket_id
        JOIN dbo.DimRefundReason AS rr ON rr.reason = ISNULL(r.reason, N'Not specified');

        INSERT INTO dbo.FactCheckIn (date_key, customer_key, event_key, venue_key, artist_key, category_key,
                                     ticket_id, gate, minutes_from_start, checkin_count)
        SELECT CONVERT(INT, CONVERT(CHAR(8), ci.checked_in_at, 112)), k.customer_key, k.event_key, k.venue_key, k.artist_key,
               k.category_key, k.ticket_id, ci.gate, DATEDIFF(MINUTE, k.start_datetime, ci.checked_in_at), 1
        FROM TicketmasterDB.dbo.CheckIn AS ci
        JOIN dbo.vw_TicketKeys AS k ON k.ticket_id = ci.ticket_id;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

EXEC dbo.sp_LoadWarehouse;
GO
