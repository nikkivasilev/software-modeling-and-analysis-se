-- Ticketmaster: functions, triggers and stored procedures.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE TicketmasterDB;
GO

---------------------------------------------------------------------------------------------------
-- Functions
---------------------------------------------------------------------------------------------------

-- Tickets left in a category. Refunded and cancelled tickets go back on sale.
CREATE OR ALTER FUNCTION dbo.fn_GetAvailableTickets (@category_id INT)
RETURNS INT
AS
BEGIN
    RETURN (
        SELECT c.quantity_available - COUNT(t.ticket_id)
        FROM dbo.TicketCategory AS c
        LEFT JOIN dbo.Ticket AS t
            ON t.category_id = c.category_id
           AND t.status IN ('Reserved', 'Paid', 'Used')
        WHERE c.category_id = @category_id
        GROUP BY c.quantity_available
    );
END;
GO

-- Money an event has earned: everything paid for its tickets, minus refunds.
CREATE OR ALTER FUNCTION dbo.fn_GetEventRevenue (@event_id INT)
RETURNS DECIMAL(12,2)
AS
BEGIN
    RETURN (
        SELECT ISNULL(SUM(t.price_paid), 0) - ISNULL(SUM(r.amount), 0)
        FROM dbo.TicketCategory AS c
        JOIN dbo.Ticket AS t ON t.category_id = c.category_id
        LEFT JOIN dbo.Refund AS r ON r.ticket_id = t.ticket_id
        WHERE c.event_id = @event_id
          AND t.status IN ('Paid', 'Used', 'Refunded')
    );
END;
GO

---------------------------------------------------------------------------------------------------
-- Triggers
---------------------------------------------------------------------------------------------------

-- An event needs at least one artist before it can go on sale.
CREATE OR ALTER TRIGGER dbo.trg_Event_RequireArtist
ON dbo.Event
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        WHERE i.status = 'OnSale'
          AND NOT EXISTS (SELECT 1 FROM dbo.EventArtist AS ea WHERE ea.event_id = i.event_id)
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50001, 'An event needs at least one artist before it can go on sale.', 1;
    END;
END;
GO

-- The tickets offered for an event cannot exceed the capacity of its venue.
CREATE OR ALTER TRIGGER dbo.trg_TicketCategory_CheckCapacity
ON dbo.TicketCategory
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM dbo.TicketCategory AS c
        JOIN dbo.Event AS e ON e.event_id = c.event_id
        JOIN dbo.Venue AS v ON v.venue_id = e.venue_id
        WHERE c.event_id IN (SELECT event_id FROM inserted)
        GROUP BY c.event_id, v.capacity
        HAVING SUM(c.quantity_available) > v.capacity
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, 'The tickets offered for an event cannot exceed the venue capacity.', 1;
    END;
END;
GO

-- Sale rules that hold however a ticket is created: the event is on sale, the category is not
-- oversold and the order stays within the limit of 8 tickets.
CREATE OR ALTER TRIGGER dbo.trg_Ticket_ValidateSale
ON dbo.Ticket
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.TicketCategory AS c ON c.category_id = i.category_id
        JOIN dbo.Event AS e ON e.event_id = c.event_id
        WHERE e.status <> 'OnSale'
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50003, 'Tickets can only be sold for events that are on sale.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM (SELECT DISTINCT category_id FROM inserted) AS i
        WHERE dbo.fn_GetAvailableTickets(i.category_id) < 0
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, 'There are not enough tickets left in this category.', 1;
    END;

    IF EXISTS (
        SELECT 1
        FROM dbo.Ticket AS t
        WHERE t.order_id IN (SELECT order_id FROM inserted)
        GROUP BY t.order_id
        HAVING COUNT(*) > 8
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50005, 'An order can contain at most 8 tickets.', 1;
    END;
END;
GO

-- Keeps the derived [Order].total_amount equal to the sum of the order's tickets.
CREATE OR ALTER TRIGGER dbo.trg_Ticket_UpdateOrderTotal
ON dbo.Ticket
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Status changes do not affect the total, so skip them.
    IF EXISTS (SELECT 1 FROM inserted) AND EXISTS (SELECT 1 FROM deleted)
       AND NOT UPDATE(price_paid) AND NOT UPDATE(order_id)
        RETURN;

    UPDATE o
    SET total_amount = ISNULL((SELECT SUM(t.price_paid) FROM dbo.Ticket AS t WHERE t.order_id = o.order_id), 0)
    FROM dbo.[Order] AS o
    WHERE o.order_id IN (SELECT order_id FROM inserted UNION SELECT order_id FROM deleted);
END;
GO

-- A successful payment must cover a pending order in full, and it confirms that order.
CREATE OR ALTER TRIGGER dbo.trg_Payment_ConfirmOrder
ON dbo.Payment
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.[Order] AS o ON o.order_id = i.order_id
        WHERE i.status = 'Succeeded'
          AND (o.status <> 'Pending' OR i.amount <> o.total_amount)
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50006, 'A successful payment must cover the full amount of a pending order.', 1;
    END;

    UPDATE o
    SET status = 'Confirmed'
    FROM dbo.[Order] AS o
    WHERE o.order_id IN (SELECT order_id FROM inserted WHERE status = 'Succeeded');

    UPDATE t
    SET status = 'Paid'
    FROM dbo.Ticket AS t
    WHERE t.status = 'Reserved'
      AND t.order_id IN (SELECT order_id FROM inserted WHERE status = 'Succeeded');
END;
GO

-- Only a paid, unused ticket can be refunded, for no more than its price.
CREATE OR ALTER TRIGGER dbo.trg_Refund_Validate
ON dbo.Refund
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Ticket AS t ON t.ticket_id = i.ticket_id
        WHERE t.status <> 'Paid' OR i.amount > t.price_paid
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50007, 'Only a paid, unused ticket can be refunded, for no more than its price.', 1;
    END;

    UPDATE t
    SET status = 'Refunded'
    FROM dbo.Ticket AS t
    WHERE t.ticket_id IN (SELECT ticket_id FROM inserted);
END;
GO

-- Only a paid ticket grants entry, and using it marks it as used.
CREATE OR ALTER TRIGGER dbo.trg_CheckIn_Validate
ON dbo.CheckIn
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.Ticket AS t ON t.ticket_id = i.ticket_id
        WHERE t.status <> 'Paid'
    )
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50008, 'Only a paid ticket can be used for entry.', 1;
    END;

    UPDATE t
    SET status = 'Used'
    FROM dbo.Ticket AS t
    WHERE t.ticket_id IN (SELECT ticket_id FROM inserted);
END;
GO

---------------------------------------------------------------------------------------------------
-- Stored procedures
---------------------------------------------------------------------------------------------------

-- Reserves tickets in one category under a new pending order.
CREATE OR ALTER PROCEDURE dbo.sp_CreateOrder
    @customer_id INT,
    @category_id INT,
    @quantity    INT,
    @order_id    INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @quantity NOT BETWEEN 1 AND 8
            THROW 50101, 'An order must contain between 1 and 8 tickets.', 1;

        DECLARE @price DECIMAL(10,2), @start DATETIME2(0), @event_status VARCHAR(20);

        -- The lock stops two simultaneous orders from taking the same last tickets.
        SELECT @price = c.price, @start = e.start_datetime, @event_status = e.status
        FROM dbo.TicketCategory AS c WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.Event AS e ON e.event_id = c.event_id
        WHERE c.category_id = @category_id;

        IF @price IS NULL
            THROW 50102, 'The ticket category does not exist.', 1;
        IF @event_status <> 'OnSale' OR @start <= SYSUTCDATETIME()
            THROW 50103, 'Tickets for this event are not on sale.', 1;
        IF dbo.fn_GetAvailableTickets(@category_id) < @quantity
            THROW 50104, 'There are not enough tickets left in this category.', 1;

        INSERT INTO dbo.[Order] (customer_id) VALUES (@customer_id);
        SET @order_id = SCOPE_IDENTITY();

        INSERT INTO dbo.Ticket (order_id, category_id, barcode, price_paid)
        SELECT TOP (@quantity) @order_id, @category_id, 'TM' + REPLACE(CONVERT(VARCHAR(36), NEWID()), '-', ''), @price
        FROM (VALUES (1), (2), (3), (4), (5), (6), (7), (8)) AS n (i);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Records a payment attempt. A successful attempt confirms the order through trg_Payment_ConfirmOrder.
CREATE OR ALTER PROCEDURE dbo.sp_PayOrder
    @order_id  INT,
    @method    VARCHAR(20),
    @succeeded BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @total DECIMAL(10,2), @order_status VARCHAR(20);

        SELECT @total = total_amount, @order_status = status
        FROM dbo.[Order] WITH (UPDLOCK, HOLDLOCK)
        WHERE order_id = @order_id;

        IF @order_status IS NULL
            THROW 50111, 'The order does not exist.', 1;
        IF @order_status <> 'Pending'
            THROW 50112, 'Only a pending order can be paid.', 1;

        INSERT INTO dbo.Payment (order_id, amount, method, status, paid_at)
        VALUES (@order_id, @total, @method,
                CASE WHEN @succeeded = 1 THEN 'Succeeded' ELSE 'Failed' END,
                CASE WHEN @succeeded = 1 THEN SYSUTCDATETIME() END);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Refunds one ticket in full. Allowed up to 7 days before the event, or any time if it was cancelled.
CREATE OR ALTER PROCEDURE dbo.sp_RefundTicket
    @ticket_id INT,
    @reason    NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @price_paid DECIMAL(10,2), @start DATETIME2(0), @event_status VARCHAR(20);

        SELECT @price_paid = t.price_paid, @start = e.start_datetime, @event_status = e.status
        FROM dbo.Ticket AS t WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.TicketCategory AS c ON c.category_id = t.category_id
        JOIN dbo.Event AS e ON e.event_id = c.event_id
        WHERE t.ticket_id = @ticket_id;

        IF @price_paid IS NULL
            THROW 50121, 'The ticket does not exist.', 1;
        IF @event_status <> 'Cancelled' AND SYSUTCDATETIME() > DATEADD(DAY, -7, @start)
            THROW 50122, 'Refunds close 7 days before the event.', 1;

        INSERT INTO dbo.Refund (ticket_id, amount, reason)
        VALUES (@ticket_id, @price_paid, @reason);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- Cancels an event: paid tickets are refunded in full and unpaid orders are cancelled.
CREATE OR ALTER PROCEDURE dbo.sp_CancelEvent
    @event_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @event_status VARCHAR(20);

        SELECT @event_status = status
        FROM dbo.Event WITH (UPDLOCK, HOLDLOCK)
        WHERE event_id = @event_id;

        IF @event_status IS NULL
            THROW 50131, 'The event does not exist.', 1;
        IF @event_status IN ('Completed', 'Cancelled')
            THROW 50132, 'A completed or cancelled event cannot be cancelled.', 1;

        UPDATE dbo.Event SET status = 'Cancelled' WHERE event_id = @event_id;

        INSERT INTO dbo.Refund (ticket_id, amount, reason)
        SELECT t.ticket_id, t.price_paid, N'Event cancelled'
        FROM dbo.Ticket AS t
        JOIN dbo.TicketCategory AS c ON c.category_id = t.category_id
        WHERE c.event_id = @event_id
          AND t.status = 'Paid';

        UPDATE o
        SET status = 'Cancelled'
        FROM dbo.[Order] AS o
        WHERE o.status = 'Pending'
          AND o.order_id IN (
              SELECT t.order_id
              FROM dbo.Ticket AS t
              JOIN dbo.TicketCategory AS c ON c.category_id = t.category_id
              WHERE c.event_id = @event_id
          );

        UPDATE t
        SET status = 'Cancelled'
        FROM dbo.Ticket AS t
        JOIN dbo.TicketCategory AS c ON c.category_id = t.category_id
        WHERE c.event_id = @event_id
          AND t.status = 'Reserved';

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
