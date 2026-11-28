-- Ticketmaster: database and tables.
-- Running this script recreates TicketmasterDB, so any existing data in it is lost.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

USE master;
GO

IF DB_ID(N'TicketmasterDB') IS NOT NULL
BEGIN
    ALTER DATABASE TicketmasterDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE TicketmasterDB;
END;
GO

CREATE DATABASE TicketmasterDB;
GO

USE TicketmasterDB;
GO

CREATE TABLE dbo.Customer (
    customer_id   INT IDENTITY(1,1) NOT NULL,
    first_name    NVARCHAR(50)  NOT NULL,
    last_name     NVARCHAR(50)  NOT NULL,
    email         NVARCHAR(255) NOT NULL,
    phone         VARCHAR(20)   NULL,
    country       NVARCHAR(50)  NOT NULL,
    registered_at DATETIME2(0)  NOT NULL CONSTRAINT DF_Customer_registered_at DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_Customer PRIMARY KEY (customer_id),
    CONSTRAINT UQ_Customer_email UNIQUE (email),
    CONSTRAINT CK_Customer_email CHECK (email LIKE '%_@_%._%')
);

CREATE TABLE dbo.Promoter (
    promoter_id   INT IDENTITY(1,1) NOT NULL,
    name          NVARCHAR(100) NOT NULL,
    contact_email NVARCHAR(255) NOT NULL,
    phone         VARCHAR(20)   NULL,
    CONSTRAINT PK_Promoter PRIMARY KEY (promoter_id),
    CONSTRAINT CK_Promoter_contact_email CHECK (contact_email LIKE '%_@_%._%')
);

CREATE TABLE dbo.Venue (
    venue_id INT IDENTITY(1,1) NOT NULL,
    name     NVARCHAR(100) NOT NULL,
    address  NVARCHAR(255) NOT NULL,
    city     NVARCHAR(50)  NOT NULL,
    country  NVARCHAR(50)  NOT NULL,
    capacity INT           NOT NULL,
    CONSTRAINT PK_Venue PRIMARY KEY (venue_id),
    CONSTRAINT CK_Venue_capacity CHECK (capacity > 0)
);

CREATE TABLE dbo.Artist (
    artist_id INT IDENTITY(1,1) NOT NULL,
    name      NVARCHAR(100) NOT NULL,
    genre     NVARCHAR(50)  NOT NULL,
    country   NVARCHAR(50)  NOT NULL,
    CONSTRAINT PK_Artist PRIMARY KEY (artist_id)
);

CREATE TABLE dbo.Event (
    event_id       INT IDENTITY(1,1) NOT NULL,
    venue_id       INT           NOT NULL,
    promoter_id    INT           NOT NULL,
    name           NVARCHAR(100) NOT NULL,
    start_datetime DATETIME2(0)  NOT NULL,
    status         VARCHAR(20)   NOT NULL CONSTRAINT DF_Event_status DEFAULT 'Draft',
    CONSTRAINT PK_Event PRIMARY KEY (event_id),
    CONSTRAINT FK_Event_Venue FOREIGN KEY (venue_id) REFERENCES dbo.Venue (venue_id),
    CONSTRAINT FK_Event_Promoter FOREIGN KEY (promoter_id) REFERENCES dbo.Promoter (promoter_id),
    CONSTRAINT CK_Event_status CHECK (status IN ('Draft', 'OnSale', 'Completed', 'Cancelled'))
);

CREATE TABLE dbo.EventArtist (
    event_id      INT NOT NULL,
    artist_id     INT NOT NULL,
    billing_order INT NOT NULL,
    CONSTRAINT PK_EventArtist PRIMARY KEY (event_id, artist_id),
    CONSTRAINT FK_EventArtist_Event FOREIGN KEY (event_id) REFERENCES dbo.Event (event_id),
    CONSTRAINT FK_EventArtist_Artist FOREIGN KEY (artist_id) REFERENCES dbo.Artist (artist_id),
    CONSTRAINT UQ_EventArtist_billing UNIQUE (event_id, billing_order),
    CONSTRAINT CK_EventArtist_billing_order CHECK (billing_order >= 1)
);

CREATE TABLE dbo.TicketCategory (
    category_id        INT IDENTITY(1,1) NOT NULL,
    event_id           INT           NOT NULL,
    name               NVARCHAR(50)  NOT NULL,
    price              DECIMAL(10,2) NOT NULL,
    quantity_available INT           NOT NULL,
    CONSTRAINT PK_TicketCategory PRIMARY KEY (category_id),
    CONSTRAINT FK_TicketCategory_Event FOREIGN KEY (event_id) REFERENCES dbo.Event (event_id),
    CONSTRAINT UQ_TicketCategory_event_name UNIQUE (event_id, name),
    CONSTRAINT CK_TicketCategory_price CHECK (price >= 0),
    CONSTRAINT CK_TicketCategory_quantity CHECK (quantity_available > 0)
);

-- ORDER is a reserved word, so this table is always written as [Order].
CREATE TABLE dbo.[Order] (
    order_id     INT IDENTITY(1,1) NOT NULL,
    customer_id  INT           NOT NULL,
    order_date   DATETIME2(0)  NOT NULL CONSTRAINT DF_Order_order_date DEFAULT SYSUTCDATETIME(),
    status       VARCHAR(20)   NOT NULL CONSTRAINT DF_Order_status DEFAULT 'Pending',
    total_amount DECIMAL(10,2) NOT NULL CONSTRAINT DF_Order_total_amount DEFAULT 0,
    CONSTRAINT PK_Order PRIMARY KEY (order_id),
    CONSTRAINT FK_Order_Customer FOREIGN KEY (customer_id) REFERENCES dbo.Customer (customer_id),
    CONSTRAINT CK_Order_status CHECK (status IN ('Pending', 'Confirmed', 'Cancelled')),
    CONSTRAINT CK_Order_total_amount CHECK (total_amount >= 0)
);

CREATE TABLE dbo.Ticket (
    ticket_id   INT IDENTITY(1,1) NOT NULL,
    order_id    INT           NOT NULL,
    category_id INT           NOT NULL,
    barcode     VARCHAR(40)   NOT NULL,
    price_paid  DECIMAL(10,2) NOT NULL,
    status      VARCHAR(20)   NOT NULL CONSTRAINT DF_Ticket_status DEFAULT 'Reserved',
    CONSTRAINT PK_Ticket PRIMARY KEY (ticket_id),
    CONSTRAINT FK_Ticket_Order FOREIGN KEY (order_id) REFERENCES dbo.[Order] (order_id),
    CONSTRAINT FK_Ticket_TicketCategory FOREIGN KEY (category_id) REFERENCES dbo.TicketCategory (category_id),
    CONSTRAINT UQ_Ticket_barcode UNIQUE (barcode),
    CONSTRAINT CK_Ticket_price_paid CHECK (price_paid >= 0),
    CONSTRAINT CK_Ticket_status CHECK (status IN ('Reserved', 'Paid', 'Used', 'Refunded', 'Cancelled'))
);

-- paid_at stays NULL for attempts that did not succeed.
CREATE TABLE dbo.Payment (
    payment_id INT IDENTITY(1,1) NOT NULL,
    order_id   INT           NOT NULL,
    amount     DECIMAL(10,2) NOT NULL,
    method     VARCHAR(20)   NOT NULL,
    status     VARCHAR(20)   NOT NULL,
    paid_at    DATETIME2(0)  NULL,
    CONSTRAINT PK_Payment PRIMARY KEY (payment_id),
    CONSTRAINT FK_Payment_Order FOREIGN KEY (order_id) REFERENCES dbo.[Order] (order_id),
    CONSTRAINT CK_Payment_amount CHECK (amount > 0),
    CONSTRAINT CK_Payment_method CHECK (method IN ('Card', 'PayPal', 'ApplePay', 'GooglePay')),
    CONSTRAINT CK_Payment_status CHECK (status IN ('Succeeded', 'Failed')),
    CONSTRAINT CK_Payment_paid_at CHECK ((status = 'Succeeded' AND paid_at IS NOT NULL) OR (status = 'Failed' AND paid_at IS NULL))
);

CREATE TABLE dbo.Refund (
    refund_id   INT IDENTITY(1,1) NOT NULL,
    ticket_id   INT           NOT NULL,
    amount      DECIMAL(10,2) NOT NULL,
    reason      NVARCHAR(255) NULL,
    refunded_at DATETIME2(0)  NOT NULL CONSTRAINT DF_Refund_refunded_at DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_Refund PRIMARY KEY (refund_id),
    CONSTRAINT FK_Refund_Ticket FOREIGN KEY (ticket_id) REFERENCES dbo.Ticket (ticket_id),
    CONSTRAINT UQ_Refund_ticket UNIQUE (ticket_id),
    CONSTRAINT CK_Refund_amount CHECK (amount > 0)
);

CREATE TABLE dbo.CheckIn (
    checkin_id    INT IDENTITY(1,1) NOT NULL,
    ticket_id     INT          NOT NULL,
    checked_in_at DATETIME2(0) NOT NULL CONSTRAINT DF_CheckIn_checked_in_at DEFAULT SYSUTCDATETIME(),
    gate          VARCHAR(20)  NOT NULL,
    CONSTRAINT PK_CheckIn PRIMARY KEY (checkin_id),
    CONSTRAINT FK_CheckIn_Ticket FOREIGN KEY (ticket_id) REFERENCES dbo.Ticket (ticket_id),
    CONSTRAINT UQ_CheckIn_ticket UNIQUE (ticket_id)
);
GO

CREATE INDEX IX_Event_venue_id ON dbo.Event (venue_id);
CREATE INDEX IX_Event_promoter_id ON dbo.Event (promoter_id);
CREATE INDEX IX_EventArtist_artist_id ON dbo.EventArtist (artist_id);
CREATE INDEX IX_TicketCategory_event_id ON dbo.TicketCategory (event_id);
CREATE INDEX IX_Order_customer_id ON dbo.[Order] (customer_id);
CREATE INDEX IX_Ticket_order_id ON dbo.Ticket (order_id);
CREATE INDEX IX_Ticket_category_id ON dbo.Ticket (category_id);
CREATE INDEX IX_Payment_order_id ON dbo.Payment (order_id);

-- An order can have many failed attempts but only one successful payment.
CREATE UNIQUE INDEX UX_Payment_one_success ON dbo.Payment (order_id) WHERE status = 'Succeeded';
GO
