-- Ticketmaster: Data Warehouse (star schema with shared dimensions).
-- Running this script recreates TicketmasterDW. It can be reloaded from TicketmasterDB at any time.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE master;
GO

IF DB_ID(N'TicketmasterDW') IS NOT NULL
BEGIN
    ALTER DATABASE TicketmasterDW SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE TicketmasterDW;
END;
GO

CREATE DATABASE TicketmasterDW;
GO

USE TicketmasterDW;
GO

---------------------------------------------------------------------------------------------------
-- Dimensions
---------------------------------------------------------------------------------------------------

CREATE TABLE dbo.DimDate (
    date_key       INT         NOT NULL,  -- YYYYMMDD
    full_date      DATE        NOT NULL,
    day_of_month   TINYINT     NOT NULL,
    month_number   TINYINT     NOT NULL,
    month_name     VARCHAR(10) NOT NULL,
    quarter_number TINYINT     NOT NULL,
    year_number    SMALLINT    NOT NULL,
    day_name       VARCHAR(10) NOT NULL,
    is_weekend     BIT         NOT NULL,
    CONSTRAINT PK_DimDate PRIMARY KEY (date_key),
    CONSTRAINT UQ_DimDate_full_date UNIQUE (full_date)
);

CREATE TABLE dbo.DimCustomer (
    customer_key    INT IDENTITY(1,1) NOT NULL,
    customer_id     INT           NOT NULL,
    full_name       NVARCHAR(101) NOT NULL,
    email           NVARCHAR(255) NOT NULL,
    country         NVARCHAR(50)  NOT NULL,
    registered_date DATE          NOT NULL,
    CONSTRAINT PK_DimCustomer PRIMARY KEY (customer_key),
    CONSTRAINT UQ_DimCustomer_customer_id UNIQUE (customer_id)
);

CREATE TABLE dbo.DimEvent (
    event_key      INT IDENTITY(1,1) NOT NULL,
    event_id       INT           NOT NULL,
    name           NVARCHAR(100) NOT NULL,
    start_datetime DATETIME2(0)  NOT NULL,
    status         VARCHAR(20)   NOT NULL,
    CONSTRAINT PK_DimEvent PRIMARY KEY (event_key),
    CONSTRAINT UQ_DimEvent_event_id UNIQUE (event_id)
);

CREATE TABLE dbo.DimVenue (
    venue_key INT IDENTITY(1,1) NOT NULL,
    venue_id  INT           NOT NULL,
    name      NVARCHAR(100) NOT NULL,
    city      NVARCHAR(50)  NOT NULL,
    country   NVARCHAR(50)  NOT NULL,
    capacity  INT           NOT NULL,
    CONSTRAINT PK_DimVenue PRIMARY KEY (venue_key),
    CONSTRAINT UQ_DimVenue_venue_id UNIQUE (venue_id)
);

CREATE TABLE dbo.DimArtist (
    artist_key INT IDENTITY(1,1) NOT NULL,
    artist_id  INT           NOT NULL,
    name       NVARCHAR(100) NOT NULL,
    genre      NVARCHAR(50)  NOT NULL,
    country    NVARCHAR(50)  NOT NULL,
    CONSTRAINT PK_DimArtist PRIMARY KEY (artist_key),
    CONSTRAINT UQ_DimArtist_artist_id UNIQUE (artist_id)
);

CREATE TABLE dbo.DimPromoter (
    promoter_key  INT IDENTITY(1,1) NOT NULL,
    promoter_id   INT           NOT NULL,
    name          NVARCHAR(100) NOT NULL,
    contact_email NVARCHAR(255) NOT NULL,
    CONSTRAINT PK_DimPromoter PRIMARY KEY (promoter_key),
    CONSTRAINT UQ_DimPromoter_promoter_id UNIQUE (promoter_id)
);

CREATE TABLE dbo.DimTicketCategory (
    category_key       INT IDENTITY(1,1) NOT NULL,
    category_id        INT           NOT NULL,
    name               NVARCHAR(50)  NOT NULL,
    list_price         DECIMAL(10,2) NOT NULL,
    quantity_available INT           NOT NULL,
    CONSTRAINT PK_DimTicketCategory PRIMARY KEY (category_key),
    CONSTRAINT UQ_DimTicketCategory_category_id UNIQUE (category_id)
);

CREATE TABLE dbo.DimPaymentMethod (
    payment_method_key INT IDENTITY(1,1) NOT NULL,
    method             VARCHAR(20) NOT NULL,
    CONSTRAINT PK_DimPaymentMethod PRIMARY KEY (payment_method_key),
    CONSTRAINT UQ_DimPaymentMethod_method UNIQUE (method)
);

CREATE TABLE dbo.DimRefundReason (
    refund_reason_key INT IDENTITY(1,1) NOT NULL,
    reason            NVARCHAR(255) NOT NULL,
    CONSTRAINT PK_DimRefundReason PRIMARY KEY (refund_reason_key),
    CONSTRAINT UQ_DimRefundReason_reason UNIQUE (reason)
);
GO

---------------------------------------------------------------------------------------------------
-- Facts. artist_key is always the headliner (billing order 1), so that a festival with several
-- artists does not count its tickets more than once.
---------------------------------------------------------------------------------------------------

-- Grain: one row per ticket sold.
CREATE TABLE dbo.FactTicketSales (
    sales_key          INT IDENTITY(1,1) NOT NULL,
    date_key           INT NOT NULL,
    customer_key       INT NOT NULL,
    event_key          INT NOT NULL,
    venue_key          INT NOT NULL,
    artist_key         INT NOT NULL,
    promoter_key       INT NOT NULL,
    category_key       INT NOT NULL,
    payment_method_key INT NOT NULL,
    ticket_id          INT NOT NULL,
    order_id           INT NOT NULL,
    price_paid         DECIMAL(10,2) NOT NULL,
    list_price         DECIMAL(10,2) NOT NULL,
    discount_amount    DECIMAL(10,2) NOT NULL,
    ticket_count       INT NOT NULL,
    CONSTRAINT PK_FactTicketSales PRIMARY KEY (sales_key),
    CONSTRAINT FK_FactTicketSales_Date FOREIGN KEY (date_key) REFERENCES dbo.DimDate (date_key),
    CONSTRAINT FK_FactTicketSales_Customer FOREIGN KEY (customer_key) REFERENCES dbo.DimCustomer (customer_key),
    CONSTRAINT FK_FactTicketSales_Event FOREIGN KEY (event_key) REFERENCES dbo.DimEvent (event_key),
    CONSTRAINT FK_FactTicketSales_Venue FOREIGN KEY (venue_key) REFERENCES dbo.DimVenue (venue_key),
    CONSTRAINT FK_FactTicketSales_Artist FOREIGN KEY (artist_key) REFERENCES dbo.DimArtist (artist_key),
    CONSTRAINT FK_FactTicketSales_Promoter FOREIGN KEY (promoter_key) REFERENCES dbo.DimPromoter (promoter_key),
    CONSTRAINT FK_FactTicketSales_Category FOREIGN KEY (category_key) REFERENCES dbo.DimTicketCategory (category_key),
    CONSTRAINT FK_FactTicketSales_PaymentMethod FOREIGN KEY (payment_method_key) REFERENCES dbo.DimPaymentMethod (payment_method_key)
);

-- Grain: one row per refunded ticket.
CREATE TABLE dbo.FactRefund (
    refund_key        INT IDENTITY(1,1) NOT NULL,
    date_key          INT NOT NULL,
    customer_key      INT NOT NULL,
    event_key         INT NOT NULL,
    venue_key         INT NOT NULL,
    artist_key        INT NOT NULL,
    promoter_key      INT NOT NULL,
    category_key      INT NOT NULL,
    refund_reason_key INT NOT NULL,
    ticket_id         INT NOT NULL,
    refund_amount     DECIMAL(10,2) NOT NULL,
    price_paid        DECIMAL(10,2) NOT NULL,
    days_before_event INT NOT NULL,
    CONSTRAINT PK_FactRefund PRIMARY KEY (refund_key),
    CONSTRAINT FK_FactRefund_Date FOREIGN KEY (date_key) REFERENCES dbo.DimDate (date_key),
    CONSTRAINT FK_FactRefund_Customer FOREIGN KEY (customer_key) REFERENCES dbo.DimCustomer (customer_key),
    CONSTRAINT FK_FactRefund_Event FOREIGN KEY (event_key) REFERENCES dbo.DimEvent (event_key),
    CONSTRAINT FK_FactRefund_Venue FOREIGN KEY (venue_key) REFERENCES dbo.DimVenue (venue_key),
    CONSTRAINT FK_FactRefund_Artist FOREIGN KEY (artist_key) REFERENCES dbo.DimArtist (artist_key),
    CONSTRAINT FK_FactRefund_Promoter FOREIGN KEY (promoter_key) REFERENCES dbo.DimPromoter (promoter_key),
    CONSTRAINT FK_FactRefund_Category FOREIGN KEY (category_key) REFERENCES dbo.DimTicketCategory (category_key),
    CONSTRAINT FK_FactRefund_Reason FOREIGN KEY (refund_reason_key) REFERENCES dbo.DimRefundReason (refund_reason_key)
);

-- Grain: one row per entry at a gate.
CREATE TABLE dbo.FactCheckIn (
    checkin_key        INT IDENTITY(1,1) NOT NULL,
    date_key           INT NOT NULL,
    customer_key       INT NOT NULL,
    event_key          INT NOT NULL,
    venue_key          INT NOT NULL,
    artist_key         INT NOT NULL,
    category_key       INT NOT NULL,
    ticket_id          INT NOT NULL,
    gate               VARCHAR(20) NOT NULL,
    minutes_from_start INT NOT NULL,  -- negative means before the event started
    checkin_count      INT NOT NULL,
    CONSTRAINT PK_FactCheckIn PRIMARY KEY (checkin_key),
    CONSTRAINT FK_FactCheckIn_Date FOREIGN KEY (date_key) REFERENCES dbo.DimDate (date_key),
    CONSTRAINT FK_FactCheckIn_Customer FOREIGN KEY (customer_key) REFERENCES dbo.DimCustomer (customer_key),
    CONSTRAINT FK_FactCheckIn_Event FOREIGN KEY (event_key) REFERENCES dbo.DimEvent (event_key),
    CONSTRAINT FK_FactCheckIn_Venue FOREIGN KEY (venue_key) REFERENCES dbo.DimVenue (venue_key),
    CONSTRAINT FK_FactCheckIn_Artist FOREIGN KEY (artist_key) REFERENCES dbo.DimArtist (artist_key),
    CONSTRAINT FK_FactCheckIn_Category FOREIGN KEY (category_key) REFERENCES dbo.DimTicketCategory (category_key)
);
GO
