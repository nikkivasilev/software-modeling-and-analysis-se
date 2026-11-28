#!/usr/bin/env python3
"""Generates 03_seed_data.sql: fictional but realistic data, the same on every run."""
import random
from datetime import datetime, timedelta
from pathlib import Path

random.seed(42)
NOW = datetime(2026, 10, 30, 12, 0)
BATCH = 500

FIRST_NAMES = ["Ivan", "Georgi", "Dimitar", "Nikolay", "Petar", "Hristo", "Stefan", "Martin", "Aleksandar", "Viktor",
               "Maria", "Elena", "Desislava", "Ivana", "Teodora", "Gergana", "Kalina", "Silvia", "Radostina", "Yana",
               "Andrei", "Ioana", "Nikos", "Eleni", "Marko", "Jelena", "Lukas", "Anna", "James", "Emily", "Emre", "Zeynep"]
LAST_NAMES = ["Ivanov", "Georgiev", "Dimitrov", "Petrov", "Nikolov", "Stoyanov", "Todorov", "Kolev", "Angelov", "Marinov",
              "Popescu", "Ionescu", "Papadopoulos", "Jovanovic", "Muller", "Schmidt", "Smith", "Taylor", "Yilmaz", "Kaya"]
COUNTRIES = [("Bulgaria", 62), ("Romania", 12), ("Greece", 8), ("Serbia", 6), ("Germany", 5), ("United Kingdom", 4), ("Turkey", 3)]

PROMOTERS = [("Balkan Live Entertainment", "bookings@balkanlive.example.com", "+359 2 555 0101"),
             ("Black Sea Concerts", "office@blackseaconcerts.example.com", "+359 52 555 0102"),
             ("Stage One Productions", "hello@stageone.example.com", "+359 2 555 0103"),
             ("Danube Events", "contact@danubeevents.example.com", "+40 21 555 0104"),
             ("Aegean Sound", "info@aegeansound.example.com", "+30 231 555 0105"),
             ("Arena Sports Group", "tickets@arenasports.example.com", "+359 2 555 0106"),
             ("Curtain Call Theatre Co.", "boxoffice@curtaincall.example.com", "+359 32 555 0107")]

# name, address, city, country, capacity, gates
VENUES = [("Sofia Grand Arena", "1 Arena Boulevard", "Sofia", "Bulgaria", 12000, 6),
          ("Sofia National Stadium", "5 Stadium Street", "Sofia", "Bulgaria", 40000, 8),
          ("Hall of Culture Sofia", "12 Culture Square", "Sofia", "Bulgaria", 3400, 4),
          ("Sofia Downtown Club", "28 Liberty Street", "Sofia", "Bulgaria", 900, 2),
          ("Plovdiv Ancient Stage", "3 Old Town Lane", "Plovdiv", "Bulgaria", 3500, 3),
          ("Plovdiv Fair Hall", "37 Fair Boulevard", "Plovdiv", "Bulgaria", 6000, 4),
          ("Varna Palace Arena", "115 Sea Garden Road", "Varna", "Bulgaria", 6500, 4),
          ("Burgas Summer Stage", "2 Coastal Avenue", "Burgas", "Bulgaria", 5000, 3),
          ("Bucharest Dome", "44 Victory Avenue", "Bucharest", "Romania", 15000, 6),
          ("Bucharest Riverside Hall", "9 Dambovita Quay", "Bucharest", "Romania", 2800, 3),
          ("Thessaloniki Port Arena", "18 Harbour Road", "Thessaloniki", "Greece", 8000, 4),
          ("Belgrade Fortress Stage", "7 Fortress Walk", "Belgrade", "Serbia", 10000, 5),
          ("Istanbul Bosphorus Hall", "60 Strait Street", "Istanbul", "Turkey", 9000, 5)]

# name, genre, country, popularity (drives prices and demand)
ARTISTS = [("Iron Meridian", "Rock", "United Kingdom", 1.5), ("The Static Hearts", "Rock", "Germany", 1.1),
           ("Velvet Avalanche", "Rock", "Bulgaria", 0.9), ("Northwind Parade", "Rock", "Serbia", 0.8),
           ("Luna Vale", "Pop", "United Kingdom", 1.6), ("Mira Solane", "Pop", "Greece", 1.2),
           ("Neon Harbor", "Pop", "Germany", 1.0), ("Kalina Rae", "Pop", "Bulgaria", 1.0),
           ("Deya Sound", "Pop", "Romania", 0.9), ("MC Vector", "Hip-Hop", "Bulgaria", 1.1),
           ("Concrete Poets", "Hip-Hop", "Germany", 1.0), ("Young Sable", "Hip-Hop", "United Kingdom", 1.3),
           ("Pulse Theory", "Electronic", "Germany", 1.3), ("Solar Drift", "Electronic", "Romania", 1.0),
           ("Aria Nox", "Electronic", "Serbia", 0.9), ("Blackthorn Rite", "Metal", "Germany", 1.1),
           ("Ashen Crown", "Metal", "Greece", 0.8), ("Sofia Blue Quartet", "Jazz", "Bulgaria", 0.7),
           ("The Midnight Standards", "Jazz", "United Kingdom", 0.8), ("Balkan Philharmonic Orchestra", "Classical", "Bulgaria", 0.9),
           ("Elena Markova", "Classical", "Bulgaria", 0.7), ("Rhodope Voices", "Folk", "Bulgaria", 0.8),
           ("Thracian Strings", "Folk", "Bulgaria", 0.7), ("Dani Stoev", "Comedy", "Bulgaria", 0.9),
           ("Nick Harrow", "Comedy", "United Kingdom", 1.0), ("Sofia Drama Ensemble", "Theatre", "Bulgaria", 0.8),
           ("Plovdiv Stage Company", "Theatre", "Bulgaria", 0.7), ("Sofia Wolves", "Sport", "Bulgaria", 1.2),
           ("Plovdiv Rams", "Sport", "Bulgaria", 1.0), ("Varna Mariners", "Sport", "Bulgaria", 0.9),
           ("Bucharest Falcons", "Sport", "Romania", 1.1), ("Belgrade Titans", "Sport", "Serbia", 1.1)]

TOURS = ["World Tour", "Live", "Summer Tour", "Arena Tour", "Unplugged", "Anniversary Show", "European Tour"]
PLAYS = ["The Last Summer", "Letters from Varna", "A Quiet Storm", "The Inheritance"]
CATEGORIES = {
    "concert": [("Standing", 49, 0.55), ("Seating", 69, 0.35), ("VIP", 139, 0.10)],
    "festival": [("General Admission", 79, 0.75), ("Front Stage", 119, 0.18), ("VIP", 189, 0.07)],
    "sport": [("Fan Zone", 19, 0.50), ("Main Stand", 35, 0.40), ("VIP Box", 89, 0.10)],
    "theatre": [("Balcony", 22, 0.35), ("Stalls", 38, 0.55), ("Box", 65, 0.10)],
}
METHODS = [("Card", 62), ("ApplePay", 15), ("GooglePay", 13), ("PayPal", 10)]
REFUND_REASONS = ["Change of plans", "Illness", "Travel problems", "Bought by mistake", "Schedule conflict", None]


def pick(pairs):
    return random.choices([p[0] for p in pairs], [p[1] for p in pairs])[0]


def sql(value):
    if value is None:
        return "NULL"
    if isinstance(value, datetime):
        return f"'{value:%Y-%m-%dT%H:%M:%S}'"
    if isinstance(value, str):
        return "N'" + value.replace("'", "''") + "'"
    if isinstance(value, float):
        return f"{value:.2f}"
    return str(value)


def insert(lines, table, columns, rows, identity=True):
    """Appends batched INSERTs, keeping explicit ids so that foreign keys are easy to generate."""
    if identity:
        lines.append(f"SET IDENTITY_INSERT dbo.{table} ON;")
    for start in range(0, len(rows), BATCH):
        lines.append(f"INSERT INTO dbo.{table} ({', '.join(columns)}) VALUES")
        chunk = rows[start:start + BATCH]
        lines.append(",\n".join("(" + ", ".join(sql(v) for v in row) + ")" for row in chunk) + ";")
    if identity:
        lines.append(f"SET IDENTITY_INSERT dbo.{table} OFF;")
    lines.append("GO\n")


# Customers
customers = []
used_emails = set()
for customer_id in range(1, 501):
    first, last = random.choice(FIRST_NAMES), random.choice(LAST_NAMES)
    email = f"{first}.{last}".lower()
    suffix = 1
    while email in used_emails:
        suffix += 1
        email = f"{first}.{last}{suffix}".lower()
    used_emails.add(email)
    registered = datetime(2023, 1, 1) + timedelta(seconds=random.randrange(int((datetime(2026, 9, 1) - datetime(2023, 1, 1)).total_seconds())))
    phone = None if random.random() < 0.15 else f"+359 88 {random.randrange(1000000):07d}"
    customers.append((customer_id, first, last, f"{email}@example.com", phone, pick(COUNTRIES), registered))

artist_rows = [(i + 1, a[0], a[1], a[2]) for i, a in enumerate(ARTISTS)]
by_genre = {}
for i, a in enumerate(ARTISTS):
    by_genre.setdefault(a[1], []).append(i + 1)
MUSIC_GENRES = ["Rock", "Pop", "Hip-Hop", "Electronic", "Metal", "Jazz", "Classical", "Folk"]
popularity = {i + 1: a[3] for i, a in enumerate(ARTISTS)}
name_of = {i + 1: a[0] for i, a in enumerate(ARTISTS)}

# Events: past ones are spread from January 2025 with busier summers and Decembers, a few are upcoming.
month_weight = {1: 4, 2: 5, 3: 6, 4: 7, 5: 9, 6: 12, 7: 14, 8: 13, 9: 10, 10: 8, 11: 7, 12: 11}
months = [(y, m) for y in (2025, 2026, 2027) for m in range(1, 13) if datetime(2025, 1, 1) <= datetime(y, m, 1) <= datetime(2027, 3, 1)]
events, event_artists, categories = [], [], []
info = {}
category_id = 0

for event_id in range(1, 91):
    year, month = random.choices(months, [month_weight[m] for _, m in months])[0]
    kind = random.choices(["concert", "festival", "sport", "theatre"], [62, 10, 18, 10])[0]
    start = datetime(year, month, random.randint(1, 28), random.choice([18, 19, 20, 21]), random.choice([0, 30]))

    if kind == "sport":
        teams = random.sample(by_genre["Sport"], 2)
        lineup, name = teams, f"{name_of[teams[0]]} vs {name_of[teams[1]]}"
        venue_id = random.choice([1, 2, 6, 7, 9, 12])
    elif kind == "festival":
        genre = random.choice(["Rock", "Pop", "Electronic", "Hip-Hop"])
        others = [a for g in MUSIC_GENRES if g != genre for a in by_genre[g]]
        lineup = random.sample(by_genre[genre], min(3, len(by_genre[genre]))) + random.sample(others, 2)
        lineup.sort(key=lambda a: -popularity[a])
        name, venue_id = f"{genre} Festival {start:%B} {year}", random.choice([2, 8, 9, 12])
    elif kind == "theatre":
        troupe = random.choice(by_genre["Theatre"])
        lineup, name = [troupe], f"{random.choice(PLAYS)} by {name_of[troupe]}"
        venue_id = random.choice([3, 5, 10])
    else:
        genre = random.choices(MUSIC_GENRES + ["Comedy"], [18, 22, 12, 12, 8, 6, 6, 6, 10])[0]
        artist = random.choice(by_genre[genre])
        lineup, name = [artist], f"{name_of[artist]} {random.choice(TOURS)} {year}"
        if popularity[artist] >= 1.2:
            venue_id = random.choice([1, 7, 9, 11, 12, 13])
        elif popularity[artist] >= 0.9:
            venue_id = random.choice([3, 5, 6, 8, 10])
        else:
            venue_id = random.choice([3, 4, 5, 10])

    fame = max(popularity[a] for a in lineup)
    promoter_id = 6 if kind == "sport" else 7 if kind == "theatre" else random.randint(1, 5)
    capacity = VENUES[venue_id - 1][4]

    # The online allocation is a share of the venue, kept small enough for the sample size.
    allocation = min(capacity, int(random.randint(90, 220) * fame))
    future = start > NOW
    cancelled = not future and random.random() < 0.05
    draft = future and start > NOW + timedelta(days=110) and random.random() < 0.15
    cancel_date = start - timedelta(days=random.randint(10, 40)) if cancelled else None

    events.append((event_id, venue_id, promoter_id, name[:100], start))
    event_artists.extend((event_id, artist, position + 1) for position, artist in enumerate(lineup))
    info[event_id] = dict(start=start, future=future, cancelled=cancelled, draft=draft, cancel_date=cancel_date,
                          fame=fame, venue_id=venue_id, categories=[])
    if draft:
        continue
    for label, base_price, share in CATEGORIES[kind]:
        category_id += 1
        price = float(round(base_price * (0.75 + 0.4 * fame)))
        quantity = max(5, int(allocation * share))
        categories.append((category_id, event_id, label, price, quantity))
        info[event_id]["categories"].append(dict(id=category_id, price=price, left=quantity, share=share))

# Orders, tickets and payments
orders, tickets, payments, refunds, checkins, abandoned = [], [], [], [], [], []
order_id = ticket_id = payment_id = refund_id = checkin_id = 0
customers_by_date = sorted(customers, key=lambda c: c[6])

for event_id, ev in info.items():
    if ev["draft"]:
        continue
    start = ev["start"]
    last_sale = ev["cancel_date"] or start - timedelta(hours=2)
    # Popular events sell out more, and sales open 120 days before the event.
    target = sum(c["left"] for c in ev["categories"]) * min(1.0, random.uniform(0.45, 0.8) + 0.25 * (ev["fame"] - 0.8))
    sold = 0
    event_tickets = []

    while sold < target:
        # Sales peak right after they open and again just before the event.
        days_before = random.expovariate(1 / 12) if random.random() < 0.55 else 120 - random.expovariate(1 / 15)
        order_date = (start - timedelta(days=max(0.2, min(days_before, 120)))).replace(microsecond=0)
        if order_date > last_sale or order_date > NOW:
            sold += 2  # a sale that has not happened yet still uses up the planned demand
            continue
        available = [c for c in ev["categories"] if c["left"] > 0]
        if not available:
            break
        category = random.choices(available, [c["share"] for c in available])[0]
        quantity = min(category["left"], random.choices([1, 2, 3, 4, 5, 6], [20, 48, 12, 14, 3, 3])[0])
        eligible = [c for c in customers_by_date if c[6] < order_date]
        if not eligible:
            continue
        customer = random.choice(eligible)

        # Early buyers pay less: price_paid keeps the price at the moment of purchase.
        price = round(category["price"] * (0.85 if days_before > 60 else 1.0), 2)
        order_id += 1
        category["left"] -= quantity
        sold += quantity
        orders.append((order_id, customer[0], order_date))
        new_tickets = []
        for _ in range(quantity):
            ticket_id += 1
            tickets.append((ticket_id, order_id, category["id"], f"TM{event_id:04d}{ticket_id:08d}{random.randrange(16**6):06X}", price))
            new_tickets.append(dict(id=ticket_id, price=price, order_date=order_date))

        total = round(price * quantity, 2)
        method = pick(METHODS)
        outcome = random.random()
        if outcome < 0.08:
            payment_id += 1
            payments.append((payment_id, order_id, total, method, "Failed", None))
            method = pick(METHODS)
        if outcome > 0.985:  # never paid: unpaid recent orders stay pending, older ones were cancelled
            payment_id += 1
            payments.append((payment_id, order_id, total, method, "Failed", None))
            if ev["future"] and order_date > NOW - timedelta(days=2):
                continue
            abandoned.append(order_id)
            continue
        payment_id += 1
        payments.append((payment_id, order_id, total, method, "Succeeded", order_date + timedelta(seconds=random.randint(30, 400))))
        event_tickets.extend(new_tickets)

    # Refunds and check-ins
    for ticket in event_tickets:
        if ev["cancelled"]:
            refund_id += 1
            refunds.append((refund_id, ticket["id"], ticket["price"], "Event cancelled", ev["cancel_date"] + timedelta(hours=random.randint(1, 72))))
            continue
        deadline = min(start - timedelta(days=7), NOW)
        if random.random() < 0.035 and ticket["order_date"] < deadline:
            seconds = int((deadline - ticket["order_date"]).total_seconds())
            refund_id += 1
            refunds.append((refund_id, ticket["id"], ticket["price"], random.choice(REFUND_REASONS),
                            ticket["order_date"] + timedelta(seconds=random.randrange(seconds))))
            continue
        if not ev["future"] and random.random() < 0.93:
            gates = VENUES[ev["venue_id"] - 1][5]
            checkin_id += 1
            checkins.append((checkin_id, ticket["id"], start + timedelta(minutes=random.randint(-90, 40)), f"Gate {random.randint(1, gates)}"))

# Payment rows are inserted in id order, so the failed attempt of an order lands before its success.
lines = ["-- Generated by generate_seed.py. All people, companies, artists and venues are fictional.",
         "SET QUOTED_IDENTIFIER ON;", "SET ANSI_NULLS ON;", "SET NOCOUNT ON;", "GO", "", "USE TicketmasterDB;", "GO", ""]
insert(lines, "Promoter", ["promoter_id", "name", "contact_email", "phone"], [(i + 1, *p) for i, p in enumerate(PROMOTERS)])
insert(lines, "Venue", ["venue_id", "name", "address", "city", "country", "capacity"], [(i + 1, *v[:5]) for i, v in enumerate(VENUES)])
insert(lines, "Artist", ["artist_id", "name", "genre", "country"], artist_rows)
insert(lines, "Customer", ["customer_id", "first_name", "last_name", "email", "phone", "country", "registered_at"], customers)
insert(lines, "Event", ["event_id", "venue_id", "promoter_id", "name", "start_datetime"], events)
insert(lines, "EventArtist", ["event_id", "artist_id", "billing_order"], event_artists, identity=False)
insert(lines, "TicketCategory", ["category_id", "event_id", "name", "price", "quantity_available"], categories)

# Sales go through the same triggers as live data, so every event is on sale while they load.
draft_ids = ", ".join(str(e) for e, ev in info.items() if ev["draft"]) or "0"
lines += [f"UPDATE dbo.Event SET status = 'OnSale' WHERE event_id NOT IN ({draft_ids});", "GO\n"]
insert(lines, "[Order]", ["order_id", "customer_id", "order_date"], orders)
insert(lines, "Ticket", ["ticket_id", "order_id", "category_id", "barcode", "price_paid"], tickets)
insert(lines, "Payment", ["payment_id", "order_id", "amount", "method", "status", "paid_at"], payments)
insert(lines, "Refund", ["refund_id", "ticket_id", "amount", "reason", "refunded_at"], refunds)
insert(lines, "CheckIn", ["checkin_id", "ticket_id", "checked_in_at", "gate"], checkins)

# Final states
abandoned_ids = ", ".join(map(str, abandoned)) or "0"
cancelled_ids = ", ".join(str(e) for e, ev in info.items() if ev["cancelled"]) or "0"
completed_ids = ", ".join(str(e) for e, ev in info.items() if not ev["future"] and not ev["cancelled"]) or "0"
lines += [f"UPDATE dbo.[Order] SET status = 'Cancelled' WHERE order_id IN ({abandoned_ids});",
          f"UPDATE dbo.Ticket SET status = 'Cancelled' WHERE order_id IN ({abandoned_ids});",
          f"UPDATE dbo.Event SET status = 'Cancelled' WHERE event_id IN ({cancelled_ids});",
          f"UPDATE dbo.Event SET status = 'Completed' WHERE event_id IN ({completed_ids});", "GO", ""]

Path(__file__).with_name("03_seed_data.sql").write_text("\n".join(lines), encoding="utf-8")
print(f"customers={len(customers)} events={len(events)} categories={len(categories)} orders={len(orders)} "
      f"tickets={len(tickets)} payments={len(payments)} refunds={len(refunds)} checkins={len(checkins)}")
