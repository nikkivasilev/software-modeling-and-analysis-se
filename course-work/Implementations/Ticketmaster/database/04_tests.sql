-- Ticketmaster: checks for the functions, triggers and procedures.
-- Works on its own test event and removes everything it creates, so the seed data stays unchanged.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
SET NOCOUNT ON;
GO

USE TicketmasterDB;
GO

DECLARE @fails INT = 0, @passes INT = 0;
DECLARE @future DATETIME2(0) = DATEADD(DAY, 60, SYSUTCDATETIME());
DECLARE @soon DATETIME2(0) = DATEADD(DAY, 3, SYSUTCDATETIME());
DECLARE @promoter INT, @venue INT, @artist INT, @customer INT, @event INT, @soon_event INT, @draft_event INT, @cancel_event INT;
DECLARE @category INT, @soon_category INT, @draft_category INT, @cancel_category INT;
DECLARE @order INT, @order2 INT, @soon_order INT, @cancel_paid INT, @cancel_pending INT, @ticket INT, @ticket2 INT, @soon_ticket INT;
DECLARE @value DECIMAL(12,2), @text VARCHAR(50);

INSERT INTO dbo.Promoter (name, contact_email) VALUES (N'Test Promoter', N'test@example.com');
SET @promoter = SCOPE_IDENTITY();
INSERT INTO dbo.Venue (name, address, city, country, capacity) VALUES (N'Test Venue', N'1 Test St', N'Sofia', N'Bulgaria', 100);
SET @venue = SCOPE_IDENTITY();
INSERT INTO dbo.Artist (name, genre, country) VALUES (N'Test Artist', N'Rock', N'Bulgaria');
SET @artist = SCOPE_IDENTITY();
INSERT INTO dbo.Customer (first_name, last_name, email, country) VALUES (N'Test', N'Customer', N'test.customer@tests.example.com', N'Bulgaria');
SET @customer = SCOPE_IDENTITY();

INSERT INTO dbo.Event (venue_id, promoter_id, name, start_datetime) VALUES (@venue, @promoter, N'Test Event', @future);
SET @event = SCOPE_IDENTITY();
INSERT INTO dbo.Event (venue_id, promoter_id, name, start_datetime) VALUES (@venue, @promoter, N'Test Soon Event', @soon);
SET @soon_event = SCOPE_IDENTITY();
INSERT INTO dbo.Event (venue_id, promoter_id, name, start_datetime) VALUES (@venue, @promoter, N'Test Draft Event', @future);
SET @draft_event = SCOPE_IDENTITY();
INSERT INTO dbo.Event (venue_id, promoter_id, name, start_datetime) VALUES (@venue, @promoter, N'Test Cancelled Event', @future);
SET @cancel_event = SCOPE_IDENTITY();

-- 1. An event without artists cannot go on sale.
BEGIN TRY
    UPDATE dbo.Event SET status = 'OnSale' WHERE event_id = @event;
    PRINT 'FAIL  1. event without artist went on sale'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50001 BEGIN PRINT 'PASS  1. event without artist blocked'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  1. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

INSERT INTO dbo.EventArtist (event_id, artist_id, billing_order)
VALUES (@event, @artist, 1), (@soon_event, @artist, 1), (@cancel_event, @artist, 1);
UPDATE dbo.Event SET status = 'OnSale' WHERE event_id IN (@event, @soon_event, @cancel_event);

INSERT INTO dbo.TicketCategory (event_id, name, price, quantity_available) VALUES (@event, N'Standing', 50, 10);
SET @category = SCOPE_IDENTITY();
INSERT INTO dbo.TicketCategory (event_id, name, price, quantity_available) VALUES (@soon_event, N'Standing', 50, 10);
SET @soon_category = SCOPE_IDENTITY();
INSERT INTO dbo.TicketCategory (event_id, name, price, quantity_available) VALUES (@draft_event, N'Standing', 50, 10);
SET @draft_category = SCOPE_IDENTITY();
INSERT INTO dbo.TicketCategory (event_id, name, price, quantity_available) VALUES (@cancel_event, N'Standing', 50, 10);
SET @cancel_category = SCOPE_IDENTITY();

-- 2. Categories cannot exceed the venue capacity (100).
BEGIN TRY
    INSERT INTO dbo.TicketCategory (event_id, name, price, quantity_available) VALUES (@event, N'Too Many', 50, 91);
    PRINT 'FAIL  2. capacity exceeded'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50002 BEGIN PRINT 'PASS  2. venue capacity enforced'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  2. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 3. A new order reserves tickets, sets the total and reduces availability.
EXEC dbo.sp_CreateOrder @customer, @category, 2, @order OUTPUT;
SELECT @value = total_amount, @text = status FROM dbo.[Order] WHERE order_id = @order;
IF @value = 100 AND @text = 'Pending' AND dbo.fn_GetAvailableTickets(@category) = 8
    AND (SELECT COUNT(*) FROM dbo.Ticket WHERE order_id = @order AND status = 'Reserved') = 2
BEGIN PRINT 'PASS  3. order created, total 100.00, 8 tickets left'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL  3. order state is wrong'; SET @fails += 1; END

-- 4. More than 8 tickets are rejected by the procedure.
BEGIN TRY
    EXEC dbo.sp_CreateOrder @customer, @category, 9, @order2 OUTPUT;
    PRINT 'FAIL  4. 9 tickets accepted'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50101 BEGIN PRINT 'PASS  4. 9 tickets rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  4. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 5. The trigger also enforces the limit of 8 when rows skip the procedure.
BEGIN TRY
    INSERT INTO dbo.Ticket (order_id, category_id, barcode, price_paid)
    SELECT TOP (7) @order, @category, 'TEST-LIMIT-' + CONVERT(VARCHAR(2), i), 50
    FROM (VALUES (1), (2), (3), (4), (5), (6), (7)) AS n (i);
    PRINT 'FAIL  5. order grew past 8 tickets'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50005 AND (SELECT COUNT(*) FROM dbo.Ticket WHERE order_id = @order) = 2
    BEGIN PRINT 'PASS  5. ticket limit enforced by trigger, nothing saved'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  5. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 6. An order cannot take more tickets than are left.
EXEC dbo.sp_CreateOrder @customer, @category, 6, @order2 OUTPUT;
BEGIN TRY
    DECLARE @unused INT;
    EXEC dbo.sp_CreateOrder @customer, @category, 3, @unused OUTPUT;
    PRINT 'FAIL  6. category oversold'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50104 BEGIN PRINT 'PASS  6. overselling rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  6. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 7. Tickets cannot be sold for an event that is not on sale.
BEGIN TRY
    EXEC dbo.sp_CreateOrder @customer, @draft_category, 1, @unused OUTPUT;
    PRINT 'FAIL  7. sold a draft event ticket'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50103 BEGIN PRINT 'PASS  7. draft event not on sale'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  7. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 8. A failed payment leaves the order pending.
EXEC dbo.sp_PayOrder @order, 'Card', 0;
IF (SELECT status FROM dbo.[Order] WHERE order_id = @order) = 'Pending'
BEGIN PRINT 'PASS  8. failed payment keeps order pending'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL  8. order changed after failed payment'; SET @fails += 1; END

-- 9. A payment for the wrong amount is rejected.
BEGIN TRY
    INSERT INTO dbo.Payment (order_id, amount, method, status, paid_at) VALUES (@order, 99, 'Card', 'Succeeded', SYSUTCDATETIME());
    PRINT 'FAIL  9. wrong amount accepted'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50006 BEGIN PRINT 'PASS  9. wrong payment amount rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL  9. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 10. A reserved ticket cannot be used for entry.
SELECT TOP (1) @ticket = ticket_id FROM dbo.Ticket WHERE order_id = @order ORDER BY ticket_id;
SELECT TOP (1) @ticket2 = ticket_id FROM dbo.Ticket WHERE order_id = @order ORDER BY ticket_id DESC;
BEGIN TRY
    INSERT INTO dbo.CheckIn (ticket_id, gate) VALUES (@ticket, 'Gate 1');
    PRINT 'FAIL 10. unpaid ticket checked in'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50008 BEGIN PRINT 'PASS 10. unpaid ticket denied entry'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 10. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 11. A successful payment confirms the order and its tickets.
EXEC dbo.sp_PayOrder @order, 'Card', 1;
IF (SELECT status FROM dbo.[Order] WHERE order_id = @order) = 'Confirmed'
    AND (SELECT COUNT(*) FROM dbo.Ticket WHERE order_id = @order AND status = 'Paid') = 2
BEGIN PRINT 'PASS 11. payment confirmed order and tickets'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL 11. order not confirmed'; SET @fails += 1; END

-- 12. A confirmed order cannot be paid again.
BEGIN TRY
    EXEC dbo.sp_PayOrder @order, 'Card', 1;
    PRINT 'FAIL 12. order paid twice'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50112 BEGIN PRINT 'PASS 12. double payment rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 12. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 13. Check-in marks the ticket as used.
INSERT INTO dbo.CheckIn (ticket_id, gate) VALUES (@ticket, 'Gate 1');
IF (SELECT status FROM dbo.Ticket WHERE ticket_id = @ticket) = 'Used'
BEGIN PRINT 'PASS 13. check-in marks ticket used'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL 13. ticket not used'; SET @fails += 1; END

-- 14. A ticket cannot be checked in twice.
BEGIN TRY
    INSERT INTO dbo.CheckIn (ticket_id, gate) VALUES (@ticket, 'Gate 2');
    PRINT 'FAIL 14. second check-in accepted'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() IN (2627, 50008) BEGIN PRINT 'PASS 14. second check-in rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 14. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 15. A used ticket cannot be refunded.
BEGIN TRY
    EXEC dbo.sp_RefundTicket @ticket, N'Test';
    PRINT 'FAIL 15. used ticket refunded'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50007 BEGIN PRINT 'PASS 15. used ticket cannot be refunded'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 15. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 16. A refund returns the ticket to sale and reduces revenue.
EXEC dbo.sp_RefundTicket @ticket2, N'Test';
IF (SELECT status FROM dbo.Ticket WHERE ticket_id = @ticket2) = 'Refunded'
    AND dbo.fn_GetAvailableTickets(@category) = 3
    AND dbo.fn_GetEventRevenue(@event) = 50
BEGIN PRINT 'PASS 16. refund restored availability, revenue 50.00'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL 16. refund state is wrong'; SET @fails += 1; END

-- 17. A ticket cannot be refunded twice.
BEGIN TRY
    EXEC dbo.sp_RefundTicket @ticket2, N'Test';
    PRINT 'FAIL 17. refunded twice'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() IN (2627, 50007) BEGIN PRINT 'PASS 17. second refund rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 17. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 18. Refunds close 7 days before the event.
EXEC dbo.sp_CreateOrder @customer, @soon_category, 1, @soon_order OUTPUT;
EXEC dbo.sp_PayOrder @soon_order, 'Card', 1;
SELECT @soon_ticket = ticket_id FROM dbo.Ticket WHERE order_id = @soon_order;
BEGIN TRY
    EXEC dbo.sp_RefundTicket @soon_ticket, N'Test';
    PRINT 'FAIL 18. late refund accepted'; SET @fails += 1;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK;
    IF ERROR_NUMBER() = 50122 BEGIN PRINT 'PASS 18. refund within 7 days rejected'; SET @passes += 1; END
    ELSE BEGIN PRINT 'FAIL 18. ' + ERROR_MESSAGE(); SET @fails += 1; END
END CATCH;

-- 19. Cancelling an event refunds paid tickets and cancels unpaid orders.
EXEC dbo.sp_CreateOrder @customer, @cancel_category, 3, @cancel_paid OUTPUT;
EXEC dbo.sp_PayOrder @cancel_paid, 'PayPal', 1;
EXEC dbo.sp_CreateOrder @customer, @cancel_category, 2, @cancel_pending OUTPUT;
EXEC dbo.sp_CancelEvent @cancel_event;
IF (SELECT status FROM dbo.Event WHERE event_id = @cancel_event) = 'Cancelled'
    AND (SELECT COUNT(*) FROM dbo.Ticket WHERE order_id = @cancel_paid AND status = 'Refunded') = 3
    AND (SELECT COUNT(*) FROM dbo.Ticket WHERE order_id = @cancel_pending AND status = 'Cancelled') = 2
    AND (SELECT status FROM dbo.[Order] WHERE order_id = @cancel_pending) = 'Cancelled'
    AND dbo.fn_GetEventRevenue(@cancel_event) = 0
BEGIN PRINT 'PASS 19. cancelled event refunded in full'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL 19. cancellation state is wrong'; SET @fails += 1; END

-- 20. The order total follows its tickets, also when a ticket is removed.
DELETE FROM dbo.Ticket WHERE ticket_id = (SELECT TOP (1) ticket_id FROM dbo.Ticket WHERE order_id = @cancel_pending);
IF (SELECT total_amount FROM dbo.[Order] WHERE order_id = @cancel_pending) = 50
BEGIN PRINT 'PASS 20. order total updated after delete'; SET @passes += 1; END
ELSE BEGIN PRINT 'FAIL 20. order total not updated'; SET @fails += 1; END

-- Remove everything the tests created.
DECLARE @events TABLE (event_id INT PRIMARY KEY);
INSERT INTO @events VALUES (@event), (@soon_event), (@draft_event), (@cancel_event);
DECLARE @orders TABLE (order_id INT PRIMARY KEY);
INSERT INTO @orders SELECT order_id FROM dbo.[Order] WHERE customer_id = @customer;

DELETE r FROM dbo.Refund AS r JOIN dbo.Ticket AS t ON t.ticket_id = r.ticket_id WHERE t.order_id IN (SELECT order_id FROM @orders);
DELETE c FROM dbo.CheckIn AS c JOIN dbo.Ticket AS t ON t.ticket_id = c.ticket_id WHERE t.order_id IN (SELECT order_id FROM @orders);
DELETE FROM dbo.Payment WHERE order_id IN (SELECT order_id FROM @orders);
DELETE FROM dbo.Ticket WHERE order_id IN (SELECT order_id FROM @orders);
DELETE FROM dbo.[Order] WHERE order_id IN (SELECT order_id FROM @orders);
DELETE FROM dbo.TicketCategory WHERE event_id IN (SELECT event_id FROM @events);
DELETE FROM dbo.EventArtist WHERE event_id IN (SELECT event_id FROM @events);
DELETE FROM dbo.Event WHERE event_id IN (SELECT event_id FROM @events);
DELETE FROM dbo.Customer WHERE customer_id = @customer;
DELETE FROM dbo.Artist WHERE artist_id = @artist;
DELETE FROM dbo.Venue WHERE venue_id = @venue;
DELETE FROM dbo.Promoter WHERE promoter_id = @promoter;

PRINT CONCAT('Passed: ', @passes, ', failed: ', @fails);
IF @fails > 0
    THROW 50999, 'Some tests failed.', 1;
GO
