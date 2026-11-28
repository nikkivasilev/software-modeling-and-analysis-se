# Ticketmaster

**Факултетен номер:** `[ВЪВЕДЕТЕ ФАКУЛТЕТЕН НОМЕР]`

## Описание на проекта

**Ticketmaster** е онлайн платформа за продажба на билети за концерти, спортни събития, театрални постановки и други събития на живо. Проектът моделира основните ѝ процеси: управление на събития, изпълнители и места за провеждане, продажба на билети, обработка на възстановявания и регистриране на посетителите при вход. Проектът включва релационна база данни с бизнес логика, модел на Data Warehouse и Power BI доклад за продажбите, посещаемостта и представянето на събитията.

Обхватът и бизнес правилата са описани в [project-description.md](project-description.md). Всички данни са измислени.

## Изпълнение на изискванията

| Изискване | Минимум | Реализация |
| :--- | :--- | :--- |
| Концептуален модел (Chen) | – | [диаграма](diagrams/ticketmaster-conceptual-chen.png) с 11 обекта и 10 връзки |
| Логически модел (Crow's Foot): обекти | 6 | [диаграма](diagrams/ticketmaster-logical-crows-foot.png) с 12 таблици |
| Логически модел: атрибути | 30 | 61 |
| Логически модел: връзка много към много | 1 | `Event` и `Artist` чрез `EventArtist` |
| Съхранени процедури | 1 | 4 |
| Функции | 1 | 2 |
| Тригери | 1 | 7 |
| Данни в базата | – | 500 клиенти, 90 събития, 3 375 поръчки, 8 081 билета |
| Data Warehouse (UML): таблици факти | 3 | [диаграма](diagrams/ticketmaster-data-warehouse-uml.png) с 3 таблици факти |
| Data Warehouse (UML): таблици измерения | 6 | 9 |
| Доклад: визуализации | 3 | 6 визуализации в `report/ticketmaster-report.pbix` |

### Допълнения извън изискванията

- Реално изградена база данни на Data Warehouse (`TicketmasterDW`) и ETL процедура за зареждането ѝ от `TicketmasterDB`.
- 20 автоматични теста на процедурите, функциите и тригерите.
- 10 проверки, които сравняват Data Warehouse с изходната база данни.
- Скрипт за възпроизводимо генериране на реалистични данни.
- Docker конфигурация за стартиране на SQL Server, включително на macOS.

## Структура на проекта

```text
.
├── README.md
├── project-description.md          Описание на проекта и бизнес правила
├── diagrams/                       Диаграми (.drawio и .png)
├── database/
│   ├── 01_create_database.sql      Таблици и ограничения
│   ├── 02_programmability.sql      Функции, тригери и съхранени процедури
│   ├── 03_seed_data.sql            Данни (генерирани от generate_seed.py)
│   ├── 04_tests.sql                Тестове
│   ├── 05_create_warehouse.sql     Таблици на Data Warehouse
│   ├── 06_load_warehouse.sql       ETL процедура и зареждане
│   ├── 07_warehouse_checks.sql     Проверки на Data Warehouse
│   ├── generate_seed.py            Генератор на данните
│   ├── export_warehouse.py         Експорт на Data Warehouse в CSV
│   ├── run-all.sh                  Изпълнява всички скриптове
│   └── docker-compose.yml          Локален SQL Server
└── report/
    ├── data/                       Таблиците на Data Warehouse като CSV
    ├── POWER-BI-GUIDE.md           Стъпки за изграждане на доклада
    ├── ticketmaster-report.pbix    Power BI доклад
    └── ticketmaster-report.png     Изображение на доклада
```

## Инсталация и стартиране

**Важно:** скриптовете `01` и `05` изтриват и създават наново съответно `TicketmasterDB` и `TicketmasterDW`.

### Вариант 1: Docker (Windows, macOS, Linux)

Необходим е [Docker Desktop](https://www.docker.com/products/docker-desktop/). На компютър с Apple Silicon в настройките на Docker трябва да е включена поддръжката на Rosetta.

Стартирайте SQL Server от папката `database`:

```bash
docker compose up -d
```

Изчакайте около 30 секунди, докато сървърът стане готов, и изпълнете всички скриптове (на Windows използвайте Git Bash или WSL):

```bash
./run-all.sh
```

Накрая трябва да се изпише `Passed: 20, failed: 0`, а всички проверки на Data Warehouse трябва да са `PASS`.

За връзка с клиент (например SSMS или Azure Data Studio) използвайте сървър `localhost,1433` и потребител `sa`. Паролата е в [docker-compose.yml](database/docker-compose.yml) и е предназначена само за този локален контейнер.

### Вариант 2: Съществуващ SQL Server

Необходим е SQL Server 2019 или по-нов. Изпълнете скриптовете в SQL Server Management Studio в следния ред:

1. `01_create_database.sql`
2. `02_programmability.sql`
3. `03_seed_data.sql`
4. `04_tests.sql` (по избор)
5. `05_create_warehouse.sql`
6. `06_load_warehouse.sql`
7. `07_warehouse_checks.sql` (по избор)

### Преглед на доклада

Отворете `report/ticketmaster-report.pbix` с Power BI Desktop на Windows. Докладът използва CSV файловете от `report/data`, така че не е необходим работещ SQL Server. Ако Power BI не намери файловете, обновете пътя от **Transform data > Data source settings**.

### Основни обекти в базата данни

```sql
-- Създаване и плащане на поръчка
DECLARE @order_id INT;
EXEC dbo.sp_CreateOrder @customer_id = 1, @category_id = 1, @quantity = 2, @order_id = @order_id OUTPUT;
EXEC dbo.sp_PayOrder @order_id = @order_id, @method = 'Card', @succeeded = 1;

-- Възстановяване на билет и отмяна на събитие
EXEC dbo.sp_RefundTicket @ticket_id = 1, @reason = N'Change of plans';
EXEC dbo.sp_CancelEvent @event_id = 1;

-- Функции
SELECT dbo.fn_GetAvailableTickets(1) AS tickets_left, dbo.fn_GetEventRevenue(1) AS net_revenue;

-- Презареждане на Data Warehouse (в базата TicketmasterDW)
EXEC dbo.sp_LoadWarehouse;
```

Примерните идентификатори трябва да сочат към съществуващи записи в подходящо състояние. Например поръчка може да се създаде само за събитие със статус `OnSale`.
