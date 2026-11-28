-- Ticketmaster: confirms that the warehouse matches the source database and that reloading it is safe.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
GO

USE TicketmasterDW;
GO

DECLARE @checks TABLE (name VARCHAR(60), warehouse DECIMAL(14,2), source DECIMAL(14,2));

-- Reloading must not duplicate anything or change the dimension keys.
DECLARE @customer_keys_before INT = (SELECT MAX(customer_key) FROM dbo.DimCustomer);
EXEC dbo.sp_LoadWarehouse;

INSERT INTO @checks VALUES
('tickets sold',
    (SELECT SUM(ticket_count) FROM dbo.FactTicketSales),
    (SELECT COUNT(*) FROM TicketmasterDB.dbo.Ticket WHERE status IN ('Paid', 'Used', 'Refunded'))),
('gross sales',
    (SELECT SUM(price_paid) FROM dbo.FactTicketSales),
    (SELECT SUM(price_paid) FROM TicketmasterDB.dbo.Ticket WHERE status IN ('Paid', 'Used', 'Refunded'))),
('gross sales against successful payments',
    (SELECT SUM(price_paid) FROM dbo.FactTicketSales),
    (SELECT SUM(amount) FROM TicketmasterDB.dbo.Payment WHERE status = 'Succeeded')),
('refund rows',
    (SELECT COUNT(*) FROM dbo.FactRefund),
    (SELECT COUNT(*) FROM TicketmasterDB.dbo.Refund)),
('refund amount',
    (SELECT SUM(refund_amount) FROM dbo.FactRefund),
    (SELECT SUM(amount) FROM TicketmasterDB.dbo.Refund)),
('check-ins',
    (SELECT SUM(checkin_count) FROM dbo.FactCheckIn),
    (SELECT COUNT(*) FROM TicketmasterDB.dbo.CheckIn)),
('net revenue against fn_GetEventRevenue',
    (SELECT SUM(price_paid) FROM dbo.FactTicketSales) - (SELECT SUM(refund_amount) FROM dbo.FactRefund),
    (SELECT SUM(TicketmasterDB.dbo.fn_GetEventRevenue(event_id)) FROM TicketmasterDB.dbo.Event)),
('customers',
    (SELECT COUNT(*) FROM dbo.DimCustomer),
    (SELECT COUNT(*) FROM TicketmasterDB.dbo.Customer)),
('events',
    (SELECT COUNT(*) FROM dbo.DimEvent),
    (SELECT COUNT(*) FROM TicketmasterDB.dbo.Event)),
('dimension keys unchanged by reload',
    (SELECT MAX(customer_key) FROM dbo.DimCustomer),
    @customer_keys_before);

SELECT name, warehouse, source, CASE WHEN warehouse = source THEN 'PASS' ELSE 'FAIL' END AS result
FROM @checks;

IF EXISTS (SELECT 1 FROM @checks WHERE warehouse <> source OR warehouse IS NULL OR source IS NULL)
    THROW 50999, 'The warehouse does not match the source database.', 1;
GO
