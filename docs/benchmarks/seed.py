#!/usr/bin/env python3
"""Deterministic canonical Sky benchmark dataset seeder.

Creates /tmp/sky-bench/canonical/sky.db (Drift schema version 4) and
/tmp/sky-bench/canonical/documents/ for Nov-Dec 2026.
"""
from __future__ import annotations

import csv
import io
import json
import shutil
import sqlite3
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

BASE = Path("/tmp/sky-bench/canonical")
DOCS = BASE / "documents"
DB_PATH = BASE / "sky.db"
UTC = timezone.utc

SCHEMA_SQL = '''
CREATE TABLE "messages" ("id" TEXT NOT NULL, "role" TEXT NOT NULL, "body" TEXT NOT NULL, "created_at" TEXT NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "pending_actions" ("id" TEXT NOT NULL, "reply_message_id" TEXT NOT NULL, "tool" TEXT NOT NULL, "arguments_json" TEXT NOT NULL, "summary" TEXT NOT NULL, "status" TEXT NOT NULL, "result_json" TEXT NULL, "created_at" TEXT NOT NULL, "expires_at" TEXT NOT NULL, "resolved_at" TEXT NULL, PRIMARY KEY ("id"));
CREATE TABLE "sessions" ("id" TEXT NOT NULL, "started_at" TEXT NOT NULL, "stopped_at" TEXT NULL, "description" TEXT NULL, "category" TEXT NOT NULL DEFAULT 'general', "tags" TEXT NOT NULL DEFAULT '[]', "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, PRIMARY KEY ("id"));
CREATE TABLE "transactions" ("id" TEXT NOT NULL, "type" TEXT NOT NULL, "amount_minor" INTEGER NOT NULL, "category" TEXT NULL, "person" TEXT NULL, "place" TEXT NULL, "method" TEXT NOT NULL DEFAULT 'unspecified', "description" TEXT NULL, "tags" TEXT NOT NULL DEFAULT '[]', "occurred_at" TEXT NOT NULL, "deleted_at" TEXT NULL, "created_at" TEXT NOT NULL, "updated_at" TEXT NOT NULL, PRIMARY KEY ("id"));
CREATE INDEX messages_created_at_idx ON messages (created_at, id);
CREATE INDEX pending_actions_reply_idx ON pending_actions (reply_message_id);
CREATE INDEX sessions_active_idx ON sessions (stopped_at);
CREATE INDEX sessions_category_idx ON sessions (category);
CREATE INDEX sessions_started_at_idx ON sessions (started_at, id);
CREATE INDEX transactions_category_idx ON transactions (category);
CREATE INDEX transactions_method_idx ON transactions (method);
CREATE INDEX transactions_occurred_at_idx ON transactions (occurred_at, id);
CREATE VIEW active_transactions AS SELECT id, type, amount_minor, category, person, place, method, description, tags, occurred_at, created_at, updated_at FROM transactions WHERE deleted_at IS NULL;
PRAGMA user_version = 4;
'''


def dt(y, m, d, hh=0, mm=0, ss=0):
    return datetime(y, m, d, hh, mm, ss, tzinfo=UTC)


def iso(value: datetime) -> str:
    return value.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def group_indian(n: int) -> str:
    s = str(n)
    if len(s) <= 3:
        return s
    last3 = s[-3:]
    rest = s[:-3]
    parts = []
    while len(rest) > 2:
        parts.insert(0, rest[-2:])
        rest = rest[:-2]
    if rest:
        parts.insert(0, rest)
    return ",".join(parts + [last3])


def fmt_inr(paise: int) -> str:
    sign = "-" if paise < 0 else ""
    ap = abs(paise)
    return f"{sign}₹{group_indian(ap // 100)}.{ap % 100:02d}"


def plain_inr(paise: int) -> str:
    sign = "-" if paise < 0 else ""
    ap = abs(paise)
    return f"{sign}{ap // 100}.{ap % 100:02d}"


def md_table(headers, rows):
    lines = ["| " + " | ".join(str(h) for h in headers) + " |",
             "| " + " | ".join("---" for _ in headers) + " |"]
    for row in rows:
        lines.append("| " + " | ".join(str(c) for c in row) + " |")
    return "\n".join(lines)


def write_doc(rel: str, content: str):
    path = DOCS / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content.rstrip() + "\n", encoding="utf-8")


# ---------------------------------------------------------------------------
# Transactions
# ---------------------------------------------------------------------------
txs = []


def tx(occurred: datetime, type_: str, amount_minor: int, category=None, person=None,
       place=None, method="unspecified", description=None, tags=None,
       deleted_at: datetime | None = None, created_at: datetime | None = None,
       updated_at: datetime | None = None):
    created = created_at or (occurred + timedelta(minutes=3))
    if deleted_at is not None:
        updated = updated_at or deleted_at
    else:
        updated = updated_at or created
    txs.append({
        "type": type_,
        "amount_minor": int(amount_minor),
        "category": category,
        "person": person,
        "place": place,
        "method": method,
        "description": description,
        "tags": list(tags or []),
        "occurred_dt": occurred,
        "deleted_dt": deleted_at,
        "created_dt": created,
        "updated_dt": updated,
    })


def days_in_month(y, m):
    d = date(y, m, 1)
    while d.month == m:
        yield d
        d += timedelta(days=1)


COMMUTE = [
    (4000, "Namma Metro", None, "upi", "Metro ride to office", ["commute"]),
    (4500, "Namma Metro", None, "upi", "Metro ride to office", ["commute"]),
    (5200, "Namma Metro", None, "card", "Metro top-up and ride", ["commute"]),
    (16000, "Auto stand, Indiranagar", "Ravi Kumar", "cash", "Auto to coworking space", ["commute"]),
    (24000, "Uber", None, "card", "Uber to office", ["commute", "work"]),
    (31000, "Ola", None, "upi", "Ola cab to client office", ["commute", "client"]),
    (12000, "BMTC", "BMTC conductor", "cash", "Bus ride to office", ["commute"]),
]

BREAKFAST = [
    (3500, "Chai Point", None, "upi", "Masala chai and vada", ["coffee"]),
    (28000, "Third Wave Coffee", None, "card", "Cold brew and croissant", ["coffee"]),
    (18000, "Blue Tokai", None, "upi", "Filter coffee and sandwich", ["coffee"]),
    (12000, "Darshini", None, "cash", "Idli and filter coffee", ["breakfast"]),
    (25000, "Swiggy", None, "online", "Breakfast order", ["delivery"]),
    (45000, "Sattva Cafe", None, "card", "Avocado toast and coffee", ["coffee", "eating-out"]),
    (15000, "Local tea stall", None, "cash", "Tea and biscuit", ["coffee"]),
]

LUNCH = [
    (18000, "Office canteen", None, "upi", "Thali lunch", ["lunch"]),
    (32000, "Swiggy", None, "online", "Lunch delivery", ["delivery", "lunch"]),
    (45000, "Zomato", None, "online", "Biryani bowl lunch", ["delivery", "lunch"]),
    (55000, "Toit", None, "card", "Team lunch main course", ["work-lunch"]),
    (38000, "Truffles", None, "card", "Burger and fries", ["eating-out"]),
    (22000, "Darshini", None, "cash", "South Indian meals", ["lunch"]),
]

SAT_GROCERY = [
    (185000, "BigBasket", None, "online", "Weekly grocery order", ["weekly-essentials"]),
    (245000, "Reliance Fresh", None, "upi", "Weekly groceries", ["weekly-essentials"]),
    (128000, "More Supermarket", None, "card", "Weekly groceries", ["weekly-essentials"]),
    (315000, "Spencer's", None, "card", "Weekly groceries and cleaning supplies", ["weekly-essentials"]),
]

SAT_FUN = [
    (92000, "PVR Forum", None, "card", "Weekend movie tickets", ["movie"]),
    (145000, "Toit", None, "card", "Dinner with friends", ["friends", "eating-out"]),
    (176000, "BookMyShow", None, "online", "Concert tickets", ["music"]),
    (85000, "Hard Rock Cafe", None, "card", "Brunch and drinks", ["friends"]),
]

SUN_GROCERY = [
    (64000, "Sunday market", None, "cash", "Fruits and vegetables", ["weekly-essentials"]),
    (98000, "HopComs", None, "card", "Fruits and vegetables", ["weekly-essentials"]),
    (72000, "Local vegetable vendor", None, "cash", "Fresh produce", ["weekly-essentials"]),
]

SUN_FOOD = [
    (125000, "Sattva Cafe", None, "card", "Weekend brunch", ["eating-out"]),
    (68000, "Darshini", None, "upi", "Sunday breakfast", ["breakfast"]),
    (155000, "Bhoja", None, "card", "Family lunch", ["family", "eating-out"]),
]


def add_daily_transactions(y, m):
    for d in days_in_month(y, m):
        idx = d.day
        wd = d.weekday()
        if wd < 5:
            a, place, person, method, desc, tags = COMMUTE[idx % len(COMMUTE)]
            tx(dt(y, m, d.day, 2, 45) + timedelta(minutes=(idx % 5) * 5),
               "expense", a, "Transport", person, place, method, desc, tags)
            a, place, person, method, desc, tags = BREAKFAST[idx % len(BREAKFAST)]
            tx(dt(y, m, d.day, 3, 30) + timedelta(minutes=(idx % 4) * 8),
               "expense", a, "Food", person, place, method, desc, tags)
            a, place, person, method, desc, tags = LUNCH[idx % len(LUNCH)]
            tx(dt(y, m, d.day, 7, 15) + timedelta(minutes=(idx % 6) * 7),
               "expense", a, "Food", person, place, method, desc, tags)
        elif wd == 5:
            a, place, person, method, desc, tags = SAT_GROCERY[idx % len(SAT_GROCERY)]
            tx(dt(y, m, d.day, 5, 30) + timedelta(minutes=(idx % 3) * 10),
               "expense", a, "Groceries", person, place, method, desc, tags)
            a, place, person, method, desc, tags = SAT_FUN[idx % len(SAT_FUN)]
            tx(dt(y, m, d.day, 13, 30) + timedelta(minutes=(idx % 4) * 8),
               "expense", a, "Entertainment", person, place, method, desc, tags)
        else:
            a, place, person, method, desc, tags = SUN_GROCERY[idx % len(SUN_GROCERY)]
            tx(dt(y, m, d.day, 4, 30) + timedelta(minutes=(idx % 3) * 10),
               "expense", a, "Groceries", person, place, method, desc, tags)
            a, place, person, method, desc, tags = SUN_FOOD[idx % len(SUN_FOOD)]
            tx(dt(y, m, d.day, 6, 15) + timedelta(minutes=(idx % 4) * 9),
               "expense", a, "Food", person, place, method, desc, tags)


add_daily_transactions(2026, 11)
add_daily_transactions(2026, 12)

# --- November special rows ---
tx(dt(2026, 11, 1, 0, 10), "expense", 2850000, "Rent", "Rao Properties", "Indiranagar", "online", "November apartment rent", ["housing", "fixed"])
tx(dt(2026, 11, 2, 4, 20), "expense", 284000, "Utilities", None, "BESCOM", "upi", "Electricity bill for October", ["utilities", "monthly"])
tx(dt(2026, 11, 2, 4, 25), "expense", 7500, "Subscriptions", None, "Apple", "card", "iCloud+ 200GB monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 3, 5, 10), "expense", 11900, "Subscriptions", None, "Spotify", "card", "Spotify Premium monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 4, 14, 10), "expense", 245000, "Food", "Arjun Nair", "Toit, Indiranagar", "card", "Dinner with friends", ["friends", "eating-out"])
tx(dt(2026, 11, 5, 4, 5), "expense", 99900, "Utilities", None, "Airtel", "card", "Airtel Fiber broadband bill", ["utilities", "monthly"])
tx(dt(2026, 11, 5, 14, 30), "expense", 270000, "Food", "Nimbus Labs", "Toit, Indiranagar", "card", "Client dinner with Nimbus Labs", ["work", "reimbursable", "client"])
tx(dt(2026, 11, 6, 12, 40), "expense", 78000, "Health", None, "Apollo Pharmacy", "upi", "Pharmacy — seasonal cold medicine", ["health"])
tx(dt(2026, 11, 7, 13, 0), "expense", 64900, "Subscriptions", None, "Netflix", "card", "Netflix Standard plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 9, 6, 40), "expense", 320000, "Education", None, "Coursera", "online", "Restored after payment confirmation — Coursera SQL course", ["education", "study", "restored"], created_at=dt(2026, 11, 9, 6, 45), updated_at=dt(2026, 11, 17, 10, 0))
tx(dt(2026, 11, 9, 10, 15), "expense", 59900, "Subscriptions", None, "Headspace", "card", "Headspace annual plan installment", ["subscriptions", "cancelled"])
tx(dt(2026, 11, 10, 11, 10), "expense", 25000, None, None, None, "unspecified", "Misc cash adjustment", [])
tx(dt(2026, 11, 11, 5, 30), "income", 1800000, "Freelance", "Nimbus Labs", "Bengaluru", "online", "Invoice #NL-1101 — dashboard milestone", ["freelance", "income", "invoice"])
tx(dt(2026, 11, 12, 5, 5), "expense", 110500, "Utilities", None, "Indane Gas", "upi", "Indane gas cylinder refill", ["utilities", "monthly"])
tx(dt(2026, 11, 12, 6, 30), "expense", 84000, "Subscriptions", None, "Notion", "card", "Notion Plus monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 12, 9, 45), "expense", 64000, "Transport", "Nimbus Labs", "Uber", "card", "Cab to Nimbus Labs office", ["work", "reimbursable", "client"])
tx(dt(2026, 11, 13, 11, 20), "expense", 219900, "Shopping", None, "Myntra", "card", "Winter jacket", ["clothing"])
tx(dt(2026, 11, 14, 12, 15), "expense", 184000, "Travel", "Indian Railways", "Bengaluru to Mysuru", "online", "Weekend train tickets", ["travel", "weekend"])
tx(dt(2026, 11, 15, 14, 0), "expense", 92000, "Entertainment", None, "PVR Orion", "card", "Movie tickets — Dune rerelease", ["movie"])
tx(dt(2026, 11, 15, 5, 15), "expense", 40000, "Subscriptions", None, "GitHub", "card", "GitHub Pro monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 18, 5, 0), "expense", 64000, "Utilities", None, "BWSSB", "upi", "Water bill", ["utilities", "monthly"])
tx(dt(2026, 11, 19, 11, 0), "expense", 150000, "Health", "Dr. Menon", "Smile Dental", "card", "Dental checkup and cleaning", ["health", "dental"])
tx(dt(2026, 11, 20, 10, 20), "expense", 349900, "Shopping", None, "Amazon", "card", "Noise-cancelling headphones", ["electronics"])
tx(dt(2026, 11, 21, 8, 30), "expense", 300000, "Gifts", "Riya", "Jayanagar", "cash", "Wedding gift for cousin Riya", ["family", "gift"])
tx(dt(2026, 11, 22, 12, 45), "expense", 160000, "Entertainment", "Arjun Nair", "Windmills Craftworks", "upi", "Live music concert", ["friends", "music"])
tx(dt(2026, 11, 22, 6, 55), "expense", 29900, "Subscriptions", None, "Amazon Kindle", "card", "Kindle Unlimited monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 11, 23, 6, 15), "expense", 135000, "Transport", None, "Shell, Old Airport Road", "card", "Car fuel refill", ["fuel"])
tx(dt(2026, 11, 24, 4, 30), "expense", 250000, "Health", None, "Cult Fit", "card", "Gym membership monthly fee", ["fitness", "monthly"])
tx(dt(2026, 11, 25, 4, 50), "income", 750000, "Freelance", "Kestrel Design", "Pune", "online", "Invoice #KD-118 — landing page copy", ["freelance", "income", "invoice"])
tx(dt(2026, 11, 25, 7, 20), "expense", 420000, "Travel", None, "MakeMyTrip", "online", "Mysuru hotel advance", ["travel", "hotel", "weekend"])
tx(dt(2026, 11, 26, 9, 30), "expense", 100000, "Gifts", "Akshaya Patra", "Bengaluru", "other", "NGO donation", ["donation"])
tx(dt(2026, 11, 27, 14, 0), "expense", 285000, "Food", "Priya Shah", "Bhoja", "card", "Birthday dinner for Priya", ["friends", "celebration"])
tx(dt(2026, 11, 28, 10, 40), "expense", 189900, "Shopping", None, "Flipkart", "card", "Mechanical keyboard", ["electronics", "desk"])
tx(dt(2026, 11, 29, 7, 10), "expense", 65000, "Travel", "KSRTC", "Mysuru to Bengaluru", "upi", "Bus back from Mysuru", ["travel"])
tx(dt(2026, 11, 30, 1, 0), "income", 8500000, "Salary", "Acme Analytics Pvt Ltd", "Bengaluru", "online", "November salary credit", ["salary", "income", "monthly"])
tx(dt(2026, 11, 30, 10, 30), "expense", 39900, "Utilities", None, "Jio", "online", "Mobile recharge", ["utilities", "monthly"])
tx(dt(2026, 11, 30, 23, 45), "expense", 18000, "Food", None, "24x7 store", "cash", "Late-night Maggi and tea", ["late-night"])

# --- November soft-deleted rows ---
tx(dt(2026, 11, 5, 6, 10), "expense", 42000, "Food", None, "Swiggy", "online", "Duplicate Swiggy order", ["delivery"], deleted_at=dt(2026, 11, 6, 4, 0))
tx(dt(2026, 11, 9, 12, 30), "expense", 38000, "Transport", None, "Uber", "card", "Duplicate Uber charge", ["commute"], deleted_at=dt(2026, 11, 10, 5, 0))
tx(dt(2026, 11, 13, 10, 0), "expense", 199900, "Groceries", None, "BigBasket", "online", "Wrong grocery amount entry", ["weekly-essentials"], deleted_at=dt(2026, 11, 14, 3, 0))
tx(dt(2026, 11, 20, 15, 0), "expense", 99900, "Shopping", None, "Amazon", "card", "Test transaction", ["test"], deleted_at=dt(2026, 11, 21, 4, 0))
tx(dt(2026, 11, 24, 4, 35), "expense", 250000, "Health", None, "Cult Fit", "card", "Duplicate gym membership charge", ["fitness", "monthly"], deleted_at=dt(2026, 11, 25, 4, 0))
tx(dt(2026, 11, 29, 8, 0), "expense", 480000, "Travel", None, "MakeMyTrip", "online", "Cancelled Mysuru hotel booking", ["travel", "hotel"], deleted_at=dt(2026, 11, 30, 3, 30))

# --- December special rows ---
tx(dt(2026, 12, 1, 0, 15), "expense", 2900000, "Rent", "Rao Properties", "Indiranagar", "online", "December apartment rent (revised)", ["housing", "fixed", "rent-increase"])
tx(dt(2026, 12, 2, 4, 10), "expense", 7500, "Subscriptions", None, "Apple", "card", "iCloud+ 200GB monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 2, 8, 0), "expense", 185000, "Food", "Meera Iyer", "Truffles", "card", "Team lunch", ["work", "team-lunch"])
tx(dt(2026, 12, 3, 4, 20), "expense", 312000, "Utilities", None, "BESCOM", "upi", "Electricity bill — higher due to guests", ["utilities", "monthly"])
tx(dt(2026, 12, 3, 5, 10), "expense", 11900, "Subscriptions", None, "Spotify", "card", "Spotify Premium monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 3, 13, 15), "expense", 195000, "Food", "Kestrel Design", "Truffles", "card", "Client lunch with Kestrel Design", ["work", "reimbursable", "client"])
tx(dt(2026, 12, 4, 10, 0), "expense", 129900, "Shopping", None, "Amazon", "card", "Desk lamp", ["desk"])
tx(dt(2026, 12, 5, 5, 40), "expense", 120000, "Subscriptions", None, "Figma", "card", "Figma Professional monthly plan", ["subscriptions", "design"])
tx(dt(2026, 12, 5, 6, 0), "income", 334000, "Reimbursement", "Nimbus Labs", "Bengaluru", "online", "Reimbursement payout — Nimbus Labs (RE-01, RE-02)", ["reimbursement", "income", "work"])
tx(dt(2026, 12, 5, 8, 30), "expense", 80000, "Gifts", "Team", "Commercial Street", "upi", "Secret Santa gift", ["gifts", "work"])
tx(dt(2026, 12, 5, 11, 0), "expense", 99900, "Utilities", None, "Airtel", "card", "Airtel Fiber broadband bill", ["utilities", "monthly"])
tx(dt(2026, 12, 6, 10, 20), "expense", 540000, "Travel", "IndiGo", "Bengaluru to Kochi", "online", "Flight ticket for family visit", ["travel", "family"])
tx(dt(2026, 12, 7, 5, 45), "expense", 64900, "Subscriptions", None, "Netflix", "card", "Netflix Standard plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 7, 11, 30), "expense", 124000, "Health", "Family", "Apollo Pharmacy", "upi", "Pharmacy — family medicines", ["health", "family"])
tx(dt(2026, 12, 8, 5, 20), "income", 2200000, "Freelance", "Nimbus Labs", "Bengaluru", "online", "Invoice #NL-1125 — analytics milestone", ["freelance", "income", "invoice"])
tx(dt(2026, 12, 9, 9, 40), "expense", 299900, "Education", None, "Coursera", "card", "Advanced SQL course", ["education", "study"])
tx(dt(2026, 12, 10, 9, 0), "expense", 345000, "Shopping", None, "Myntra", "card", "Winter wear and shoes", ["clothing"])
tx(dt(2026, 12, 11, 14, 15), "expense", 210000, "Food", "Kabir Rao", "Toit", "card", "Dinner at Toit", ["friends"])
tx(dt(2026, 12, 12, 5, 10), "expense", 110500, "Utilities", None, "Indane Gas", "upi", "Indane gas cylinder refill", ["utilities", "monthly"])
tx(dt(2026, 12, 12, 10, 20), "expense", 84000, "Subscriptions", None, "Notion", "card", "Notion Plus monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 12, 11, 45), "expense", 240000, "Gifts", "Family", "Commercial Street", "cash", "Family gift hampers", ["family", "gifts"])
tx(dt(2026, 12, 13, 7, 30), "expense", 480000, "Travel", None, "Zostel Kochi", "card", "Hotel stay in Kochi", ["travel", "hotel", "family"])
tx(dt(2026, 12, 14, 3, 45), "expense", 115000, "Transport", "Nimbus Labs", "Uber", "card", "Airport cab for client visit", ["work", "reimbursable", "transport"])
tx(dt(2026, 12, 14, 12, 0), "expense", 250000, "Travel", "Local guide", "Alleppey", "cash", "Backwater tour", ["travel", "experience", "family"])
tx(dt(2026, 12, 15, 4, 5), "expense", 40000, "Subscriptions", None, "GitHub", "card", "GitHub Pro monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 15, 8, 30), "expense", 165000, "Food", "Meera Iyer", "Darshini", "card", "Midmonth team lunch", ["work"])
tx(dt(2026, 12, 15, 10, 40), "expense", 250000, "Health", None, "Cult Fit", "card", "Gym membership monthly fee", ["fitness", "monthly"])
tx(dt(2026, 12, 16, 10, 15), "expense", 15000, None, None, "Local vendor", "unspecified", None, ["misc"])
tx(dt(2026, 12, 16, 11, 0), "expense", 279900, "Shopping", None, "Amazon", "card", "Monitor stand and desk accessories", ["electronics", "desk"])
tx(dt(2026, 12, 17, 9, 15), "expense", 120000, "Gifts", "Goonj", "Bengaluru", "online", "Donation to Goonj", ["donation"])
tx(dt(2026, 12, 18, 5, 0), "expense", 66000, "Utilities", None, "BWSSB", "upi", "Water bill", ["utilities", "monthly"])
tx(dt(2026, 12, 18, 7, 10), "income", 900000, "Freelance", "Kestrel Design", "Pune", "online", "Invoice #KD-131 — brand guide", ["freelance", "income", "invoice"])
tx(dt(2026, 12, 18, 13, 50), "expense", 78000, "Entertainment", None, "PVR Forum", "card", "Movie night", ["movie"])
tx(dt(2026, 12, 19, 13, 30), "expense", 180000, "Food", "Arjun Nair", "Swiggy", "upi", "House party snacks", ["friends", "delivery"])
tx(dt(2026, 12, 20, 6, 20), "expense", 120000, "Health", "Dr. Iyer", "Vision Care", "card", "Eye checkup", ["health"])
tx(dt(2026, 12, 20, 6, 40), "income", 195000, "Reimbursement", "Kestrel Design", "Pune", "online", "Reimbursement payout — Kestrel Design (RE-03)", ["reimbursement", "income", "work"])
tx(dt(2026, 12, 20, 9, 20), "expense", 95000, "Gifts", "Priya Shah", "Blossom Book House", "card", "Birthday book gift for Priya", ["birthday", "books"])
tx(dt(2026, 12, 21, 5, 50), "expense", 150000, "Transport", None, "Shell, Old Airport Road", "card", "Car fuel refill", ["fuel"])
tx(dt(2026, 12, 21, 11, 10), "expense", 175000, "Shopping", None, "Nykaa", "card", "Skincare gift set", ["gifts"])
tx(dt(2026, 12, 22, 5, 30), "income", 450000, "Freelance", "Sundry client", "Remote", "upi", "Invoice #SC-001 — blog edit", ["freelance", "income", "invoice"])
tx(dt(2026, 12, 22, 6, 20), "expense", 29900, "Subscriptions", None, "Amazon Kindle", "card", "Kindle Unlimited monthly plan", ["subscriptions", "monthly"])
tx(dt(2026, 12, 23, 8, 30), "expense", 110000, "Food", "Meera Iyer", "Office", "cash", "Office potluck contribution", ["work", "food"])
tx(dt(2026, 12, 24, 8, 10), "expense", 360000, "Gifts", "Family", "Hamleys", "card", "Christmas gifts for family", ["family", "christmas"])
tx(dt(2026, 12, 25, 7, 45), "expense", 275000, "Food", "Family", "Taj West End", "card", "Christmas lunch", ["christmas", "family", "eating-out"])
tx(dt(2026, 12, 25, 14, 15), "expense", 90000, "Entertainment", "Family", "PVR Forum", "upi", "Christmas movie outing", ["christmas", "movie", "family"])
tx(dt(2026, 12, 26, 8, 30), "expense", 429900, "Shopping", None, "Flipkart", "card", "Tablet cover and accessories", ["electronics", "sale"])
tx(dt(2026, 12, 27, 6, 10), "expense", 185000, "Food", "Priya Shah", "Sattva Cafe", "card", "Brunch with friends", ["friends"])
tx(dt(2026, 12, 28, 4, 45), "expense", 135000, "Transport", None, "Ola", "upi", "Cab from Kochi airport", ["travel", "transport"])
tx(dt(2026, 12, 29, 10, 30), "expense", 100000, "Gifts", "Lakshmi", "Indiranagar", "cash", "Year-end tip for house help", ["family", "festive"])
tx(dt(2026, 12, 30, 6, 5), "expense", 44900, "Utilities", None, "Jio", "online", "Mobile recharge", ["utilities", "monthly"])
tx(dt(2026, 12, 30, 8, 50), "expense", 65000, "Education", None, "Gangarams", "cash", "Notebooks and stationery", ["study", "stationery"])
tx(dt(2026, 12, 31, 1, 30), "income", 8800000, "Salary", "Acme Analytics Pvt Ltd", "Bengaluru", "online", "December salary credit", ["salary", "income", "monthly"])
tx(dt(2026, 12, 31, 4, 10), "expense", 145000, "Travel", "IRCTC", "Bengaluru to Chennai", "online", "Train ticket home", ["travel", "family"])
tx(dt(2026, 12, 31, 16, 30), "expense", 160000, "Entertainment", "Arjun Nair", "House party", "upi", "New Year party contribution", ["celebration", "friends"])
tx(dt(2026, 12, 31, 23, 50), "expense", 32000, "Food", None, "24x7 store", "cash", "New Year Eve late snack", ["late-night", "new-year"])

# --- December soft-deleted rows ---
tx(dt(2026, 12, 3, 5, 40), "expense", 35000, "Food", None, "Third Wave Coffee", "card", "Entered twice", ["coffee"], deleted_at=dt(2026, 12, 3, 6, 5))
tx(dt(2026, 12, 7, 5, 50), "expense", 64900, "Subscriptions", None, "Netflix", "card", "Duplicate subscription log", ["subscriptions"], deleted_at=dt(2026, 12, 8, 4, 0))
tx(dt(2026, 12, 11, 6, 30), "expense", 549900, "Shopping", None, "Flipkart", "card", "Wrong amount replaced", ["electronics"], deleted_at=dt(2026, 12, 12, 4, 0))
tx(dt(2026, 12, 18, 3, 20), "expense", 6000, "Transport", None, "Namma Metro", "upi", "Duplicate metro tap", ["commute"], deleted_at=dt(2026, 12, 18, 3, 30))
tx(dt(2026, 12, 24, 12, 20), "expense", 220000, "Gifts", None, "Amazon", "card", "Returned gift — refund pending", ["gifts"], deleted_at=dt(2026, 12, 25, 4, 0))
tx(dt(2026, 12, 31, 17, 40), "expense", 100000, "Utilities", None, "Local vendor", "cash", "Year-end cleanup test entry", ["test"], deleted_at=dt(2026, 12, 31, 18, 10))

# Sort chronologically and assign stable IDs per month.
txs.sort(key=lambda t: (t["occurred_dt"], t["description"] or "", t["amount_minor"], t["type"]))
month_counts = {}
for t in txs:
    ym = t["occurred_dt"].strftime("%Y%m")
    month_counts[ym] = month_counts.get(ym, 0) + 1
    t["id"] = f"txn_{ym}_{month_counts[ym]:03d}"
    t["occurred_at"] = iso(t["occurred_dt"])
    t["deleted_at"] = iso(t["deleted_dt"]) if t["deleted_dt"] else None
    t["created_at"] = iso(t["created_dt"])
    t["updated_at"] = iso(t["updated_dt"])
    t["tags_json"] = json.dumps(t["tags"], separators=(",", ":"))


# ---------------------------------------------------------------------------
# Sessions
# ---------------------------------------------------------------------------
sessions = []


def sess(start: datetime, duration_min: int | None, category: str, description: str, tags=None):
    stopped = None if duration_min is None else start + timedelta(minutes=duration_min)
    sessions.append({
        "started_dt": start,
        "stopped_dt": stopped,
        "description": description,
        "category": category,
        "tags": list(tags or []),
        "created_dt": start,
        "updated_dt": stopped or start,
    })


MORNING_TEMPLATES = [
    ("coding", 90, "Coding: Atlas auth token refresh handler", ["atlas", "backend"]),
    ("work", 60, "Atlas migration planning and tickets", ["atlas", "planning"]),
    ("study", 75, "Study: DDIA replication chapter", ["study", "distributed-systems"]),
    ("research", 50, "Research: benchmark query patterns", ["research", "sky-benchmark"]),
    ("coding", 105, "Coding: finance aggregation endpoints", ["atlas", "backend", "finance"]),
    ("work", 45, "Inbox triage and client updates", ["work", "admin"]),
]

AFTERNOON_TEMPLATES = [
    ("meetings", 45, "Weekly sync with Atlas team", ["meetings", "atlas"]),
    ("writing", 50, "Write weekly review and notes", ["writing", "review"]),
    ("planning", 40, "Sprint planning and backlog grooming", ["planning", "atlas"]),
    ("study", 60, "SQL window functions practice", ["study", "sql"]),
    ("meetings", 60, "Client call with Nimbus Labs", ["meetings", "client", "freelance"]),
    ("writing", 30, "Draft documentation for document tools", ["writing", "sky-benchmark"]),
]

WEEKEND_MORNING = [
    ("exercise", 45, "Morning run in Cubbon Park", ["exercise", "health"]),
    ("reading", 45, "Reading: DDIA chapter 6", ["reading", "ddia"]),
    ("exercise", 60, "Gym session: strength and mobility", ["exercise", "health"]),
    ("reading", 30, "Reading: SQL Performance Explained", ["reading", "sql"]),
]

WEEKEND_AFTERNOON = [
    ("coding", 120, "Weekend coding: Atlas migration fixtures", ["coding", "atlas", "weekend"]),
    ("study", 90, "Weekend study: mock questions", ["study", "exam", "weekend"]),
    ("writing", 75, "Writing: project notes and decisions", ["writing", "projects"]),
    ("planning", 60, "Planning: next week priorities", ["planning", "review"]),
]


def add_daily_sessions(y, m):
    for d in days_in_month(y, m):
        wd = d.weekday()
        if wd < 5:
            cat, base, desc, tags = MORNING_TEMPLATES[(d.day + m) % len(MORNING_TEMPLATES)]
            start = dt(y, m, d.day, 2, 0) + timedelta(minutes=(d.day % 4) * 10)
            sess(start, base + (d.day % 3) * 15, cat, desc, tags)
            cat, base, desc, tags = AFTERNOON_TEMPLATES[(d.day + 2 * m) % len(AFTERNOON_TEMPLATES)]
            start = dt(y, m, d.day, 12, 0) + timedelta(minutes=(d.day % 4) * 15)
            sess(start, base, cat, desc, tags)
        else:
            cat, base, desc, tags = WEEKEND_MORNING[(d.day + m) % len(WEEKEND_MORNING)]
            start = dt(y, m, d.day, 1, 45) + timedelta(minutes=(d.day % 3) * 10)
            sess(start, base, cat, desc, tags)
            if wd == 5:
                cat, base, desc, tags = WEEKEND_AFTERNOON[(d.day + m) % len(WEEKEND_AFTERNOON)]
                start = dt(y, m, d.day, 7, 30) + timedelta(minutes=(d.day % 2) * 15)
                sess(start, base, cat, desc, tags)


add_daily_sessions(2026, 11)
add_daily_sessions(2026, 12)

# Remove the generated morning session on Dec 15 so the canonical active session is clean.
sessions[:] = [s for s in sessions if not (s["started_dt"].date() == date(2026, 12, 15) and s["started_dt"].hour < 6)]

# Curated multi-hour, late-night, client, and active sessions.
sess(dt(2026, 11, 7, 22, 30), 165, "coding", "Late-night debugging: Atlas webhook retries", ["atlas", "debugging", "late-night"])
sess(dt(2026, 11, 8, 9, 30), 120, "coding", "Atlas event schema migration spike", ["atlas", "migration", "weekend"])
sess(dt(2026, 11, 14, 9, 0), 270, "study", "Mock exam: distributed systems and SQL", ["study", "exam", "mock"])
sess(dt(2026, 11, 18, 21, 0), 135, "writing", "Draft subscriptions audit and budget notes", ["writing", "finance"])
sess(dt(2026, 11, 21, 23, 0), 150, "reading", "Late-night reading: DDIA chapter 6 partitioning", ["reading", "ddia", "late-night"])
sess(dt(2026, 11, 24, 15, 30), 90, "meetings", "Monthly retro prep with Meera", ["meetings", "atlas"])
sess(dt(2026, 11, 28, 9, 30), 270, "coding", "Coding sprint: benchmark query runner prototype", ["coding", "sky-benchmark", "weekend"])

sess(dt(2026, 12, 5, 22, 45), 210, "coding", "Hackathon warm-up: streaming SQL guard tests", ["coding", "sky-benchmark", "late-night"])
sess(dt(2026, 12, 8, 15, 0), 60, "meetings", "Client review: Nimbus Labs", ["meetings", "client", "freelance"])
sess(dt(2026, 12, 11, 21, 30), 90, "writing", "Write December budget notes", ["writing", "finance"])
sess(dt(2026, 12, 13, 9, 0), 270, "study", "Deep study: SQL window functions practice", ["study", "sql", "weekend"])
sess(dt(2026, 12, 15, 7, 30), None, "coding", "Deep work: Sky benchmark harness", ["deep-work", "sky-benchmark", "coding"])
sess(dt(2026, 12, 19, 23, 10), 90, "planning", "Year-end planning and reflections outline", ["planning", "late-night"])
sess(dt(2026, 12, 20, 9, 0), 210, "research", "Research: agent tooling evaluation notes", ["research", "sky-benchmark"])
sess(dt(2026, 12, 24, 22, 0), 75, "writing", "Year-end journal draft", ["writing", "journal", "late-night"])
sess(dt(2026, 12, 26, 10, 0), 120, "exercise", "Long walk in Cubbon Park", ["exercise", "weekend"])
sess(dt(2026, 12, 31, 15, 0), 120, "planning", "2027 goal setting and review", ["planning", "review"])
# Short 15-20 minute sessions so the duration range includes the minimum.
sess(dt(2026, 11, 5, 10, 0), 15, "planning", "Daily priorities check", ["planning", "admin"])
sess(dt(2026, 11, 18, 8, 30), 15, "writing", "Quick notes capture", ["writing", "admin"])
sess(dt(2026, 12, 3, 10, 15), 20, "reading", "Skim Raft paper abstract", ["reading", "paper"])
sess(dt(2026, 12, 17, 7, 0), 15, "exercise", "Stretch and mobility break", ["exercise", "health"])

sessions.sort(key=lambda s: (s["started_dt"], s["description"] or ""))
s_counters = {}
for s in sessions:
    ym = s["started_dt"].strftime("%Y%m")
    s_counters[ym] = s_counters.get(ym, 0) + 1
    s["id"] = f"sess_{ym}_{s_counters[ym]:03d}"
    s["started_at"] = iso(s["started_dt"])
    s["stopped_at"] = iso(s["stopped_dt"]) if s["stopped_dt"] else None
    s["created_at"] = iso(s["created_dt"])
    s["updated_at"] = iso(s["updated_dt"])
    s["tags_json"] = json.dumps(s["tags"], separators=(",", ":"))


# ---------------------------------------------------------------------------
# Messages and pending actions (small realistic history)
# ---------------------------------------------------------------------------
messages = []
pending_actions = []


def msg(num: int, role: str, when: datetime, body: str):
    suffix = "" if role == "user" else "-reply"
    mid = f"seedmsg-{num:03d}{suffix}"
    messages.append({
        "id": mid,
        "role": role,
        "body": body,
        "created_at": iso(when),
    })
    return mid


def action(aid: str, reply_id: str, tool: str, args: dict, summary: str, status: str,
           created: datetime, result: dict | None = None, resolved: datetime | None = None):
    pending_actions.append({
        "id": aid,
        "reply_message_id": reply_id,
        "tool": tool,
        "arguments_json": json.dumps(args, separators=(",", ":")),
        "summary": summary,
        "status": status,
        "result_json": json.dumps(result, separators=(",", ":")) if result is not None else None,
        "created_at": iso(created),
        "expires_at": iso(created + timedelta(minutes=15)),
        "resolved_at": iso(resolved) if resolved else None,
    })


def find_tx_id(desc_fragment: str, ym: str | None = None) -> str:
    matches = [t for t in txs if desc_fragment.lower() in (t["description"] or "").lower()
               and (ym is None or t["occurred_at"].startswith(ym))]
    if len(matches) != 1:
        raise SystemExit(f"find_tx_id matched {len(matches)} rows for {desc_fragment!r} in {ym}")
    return matches[0]["id"]


def add_exchange(num: int, when: datetime, user_text: str, bot_text: str):
    msg(num, "user", when, user_text)
    r = msg(num, "bot", when + timedelta(seconds=20), bot_text)
    return r


r1 = add_exchange(1, dt(2026, 11, 3, 3, 0),
    "What is on my plate this week?",
    "You have the Atlas kickoff follow-ups and two client invoices. The kickoff notes are in meetings/2026-11-03-project-kickoff.md.")
r2 = add_exchange(2, dt(2026, 11, 6, 5, 0),
    "Delete the duplicate Swiggy order from yesterday.",
    "I can soft-delete that duplicate Swiggy order of ₹420.00. Please confirm the action I prepared.")
action("action_seed_001", r2, "delete_transaction", {"id": find_tx_id("Duplicate Swiggy order", "2026-11")},
       "Delete duplicate Swiggy order ₹420.00", "confirmed", dt(2026, 11, 6, 5, 1),
       {"transactionId": find_tx_id("Duplicate Swiggy order", "2026-11"), "deleted": True}, dt(2026, 11, 6, 5, 2))
r3 = add_exchange(3, dt(2026, 11, 10, 8, 0),
    "How much did I spend on food so far this month?",
    "I can check the November transactions; tell me if you want the active-only total or a category breakdown.")
r4 = add_exchange(4, dt(2026, 11, 18, 9, 0),
    "Summarize my subscriptions.",
    "Spotify, Netflix, Notion, iCloud+, GitHub and Kindle Unlimited are active in November. Headspace was cancelled after the November charge. Full notes are in finance/subscriptions-audit-2026-11-18.md.")
add_exchange(5, dt(2026, 11, 22, 14, 0),
    "Log a 45 minute reading session for DDIA.",
    "The timer tool would normally create that session. For this benchmark seed the sessions already include a late-night DDIA reading block on November 21.")
r5 = add_exchange(6, dt(2026, 11, 30, 12, 0),
    "How did November look overall?",
    "November closed with salary and freelance income, rent on November 1, and a few soft-deleted duplicates that should be excluded. See finance/monthly-report-2026-11.md.")
add_exchange(7, dt(2026, 12, 1, 10, 0),
    "What changed in the December budget?",
    "Rent increased to ₹29,000.00 and travel has the Kochi trip. The plan is in finance/budget-2026-12.md.")
add_exchange(8, dt(2026, 12, 5, 11, 0),
    "Did the Nimbus Labs reimbursement arrive?",
    "Yes — a reimbursement payout of ₹3,340.00 was credited on December 5 for RE-01 and RE-02.")
r6 = add_exchange(9, dt(2026, 12, 8, 16, 0),
    "What happened in the client review?",
    "Nimbus Labs accepted the analytics milestone and invoice NL-1125 was issued for ₹22,000.00. Notes are in meetings/2026-12-08-client-review.md.")
add_exchange(10, dt(2026, 12, 10, 10, 0),
    "Find my SQL notes on window functions.",
    "Your notes are in study/notes-sql-window-functions.md; they include json_each examples for tags and the active_transactions view.")
r7 = add_exchange(11, dt(2026, 12, 12, 9, 0),
    "Delete the wrong Flipkart amount entry.",
    "That Flipkart entry for ₹5,499.00 looks like the wrong-amount duplicate. Confirm and I will soft-delete it.")
action("action_seed_002", r7, "delete_transaction", {"id": find_tx_id("Wrong amount replaced", "2026-12")},
       "Delete wrong Flipkart amount ₹5,499.00", "cancelled", dt(2026, 12, 12, 9, 5),
       None, dt(2026, 12, 12, 9, 8))
add_exchange(12, dt(2026, 12, 13, 7, 0),
    "Why is my December subscription spend higher than planned?",
    "Netflix still appears on December 7 despite the expected cancellation, and Figma Pro was added on December 5. I flagged this for review.")
r8 = add_exchange(13, dt(2026, 12, 15, 6, 45),
    "What should I focus on today?",
    "Your 07:30 UTC deep-work block is for the Sky benchmark harness. Midmonth priorities are in meetings/2026-12-15-midmonth-checkin.md.")
action("action_seed_003", r8, "update_transaction", {"id": find_tx_id("Netflix Standard plan", "2026-12"), "category": "Subscriptions"},
       "Review Netflix December charge", "expired", dt(2026, 12, 15, 6, 50), None, dt(2026, 12, 15, 7, 6))
action("action_seed_004", r8, "restore_transaction", {"id": find_tx_id("Restored after payment confirmation", "2026-11")},
       "Restore Coursera SQL course after confirmation", "failed", dt(2026, 12, 15, 6, 55),
       {"error": "Transaction is already active"}, dt(2026, 12, 15, 6, 56))


# ---------------------------------------------------------------------------
# Create DB and insert seed rows
# ---------------------------------------------------------------------------
if BASE.exists():
    shutil.rmtree(BASE)
BASE.mkdir(parents=True, exist_ok=True)
DOCS.mkdir(parents=True, exist_ok=True)

conn = sqlite3.connect(DB_PATH)
conn.executescript(SCHEMA_SQL)
conn.executemany(
    "INSERT INTO transactions (id, type, amount_minor, category, person, place, method, description, tags, occurred_at, deleted_at, created_at, updated_at) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
    [(t["id"], t["type"], t["amount_minor"], t["category"], t["person"], t["place"],
      t["method"], t["description"], t["tags_json"], t["occurred_at"], t["deleted_at"],
      t["created_at"], t["updated_at"]) for t in txs],
)
conn.executemany(
    "INSERT INTO sessions (id, started_at, stopped_at, description, category, tags, created_at, updated_at) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
    [(s["id"], s["started_at"], s["stopped_at"], s["description"], s["category"],
      s["tags_json"], s["created_at"], s["updated_at"]) for s in sessions],
)
conn.executemany(
    "INSERT INTO messages (id, role, body, created_at) VALUES (?, ?, ?, ?)",
    [(m["id"], m["role"], m["body"], m["created_at"]) for m in messages],
)
conn.executemany(
    "INSERT INTO pending_actions (id, reply_message_id, tool, arguments_json, summary, status, result_json, created_at, expires_at, resolved_at) "
    "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
    [(a["id"], a["reply_message_id"], a["tool"], a["arguments_json"], a["summary"],
      a["status"], a["result_json"], a["created_at"], a["expires_at"], a["resolved_at"]) for a in pending_actions],
)
conn.commit()
conn.execute("PRAGMA user_version = 4")
conn.commit()


# ---------------------------------------------------------------------------
# Analytics helpers for documents
# ---------------------------------------------------------------------------
def fetchall(sql, params=()):
    return conn.execute(sql, params).fetchall()


def scalar(sql, params=()):
    row = conn.execute(sql, params).fetchone()
    return row[0] if row else None


def month_stats(ym: str):
    income = scalar("SELECT COALESCE(SUM(amount_minor),0) FROM active_transactions WHERE type='income' AND substr(occurred_at,1,7)=?", (ym,))
    expense = scalar("SELECT COALESCE(SUM(amount_minor),0) FROM active_transactions WHERE type='expense' AND substr(occurred_at,1,7)=?", (ym,))
    count_active = scalar("SELECT COUNT(*) FROM active_transactions WHERE substr(occurred_at,1,7)=?", (ym,))
    count_deleted = scalar("SELECT COUNT(*) FROM transactions WHERE deleted_at IS NOT NULL AND substr(occurred_at,1,7)=?", (ym,))
    expense_rows = fetchall(
        "SELECT COALESCE(category,'(uncategorized)') cat, COUNT(*) c, SUM(amount_minor) total "
        "FROM active_transactions WHERE type='expense' AND substr(occurred_at,1,7)=? "
        "GROUP BY COALESCE(category,'(uncategorized)') ORDER BY total DESC", (ym,))
    expense_by_cat = {r[0]: {"count": r[1], "total": r[2]} for r in expense_rows}
    income_rows = fetchall(
        "SELECT COALESCE(category,'(uncategorized)') cat, COUNT(*) c, SUM(amount_minor) total "
        "FROM active_transactions WHERE type='income' AND substr(occurred_at,1,7)=? "
        "GROUP BY COALESCE(category,'(uncategorized)') ORDER BY total DESC", (ym,))
    income_by_cat = {r[0]: {"count": r[1], "total": r[2]} for r in income_rows}
    method_rows = fetchall(
        "SELECT method, COUNT(*) c, "
        "SUM(CASE WHEN type='expense' THEN amount_minor ELSE 0 END) expense_minor, "
        "SUM(CASE WHEN type='income' THEN amount_minor ELSE 0 END) income_minor "
        "FROM active_transactions WHERE substr(occurred_at,1,7)=? GROUP BY method ORDER BY c DESC, method", (ym,))
    top_expenses = fetchall(
        "SELECT id, occurred_at, category, description, COALESCE(person,''), COALESCE(place,''), method, amount_minor "
        "FROM active_transactions WHERE type='expense' AND substr(occurred_at,1,7)=? "
        "ORDER BY amount_minor DESC, occurred_at ASC LIMIT 5", (ym,))
    tag_rows = fetchall(
        "SELECT json_each.value AS tag, COUNT(*) c, SUM(active_transactions.amount_minor) total "
        "FROM active_transactions, json_each(active_transactions.tags) "
        "WHERE active_transactions.type='expense' AND substr(active_transactions.occurred_at,1,7)=? "
        "GROUP BY json_each.value ORDER BY total DESC, tag LIMIT 6", (ym,))
    return {
        "income": income, "expense": expense, "balance": income - expense,
        "count_active": count_active, "count_deleted": count_deleted,
        "expense_rows": expense_rows, "expense_by_cat": expense_by_cat,
        "income_rows": income_rows, "income_by_cat": income_by_cat,
        "method_rows": method_rows, "top_expenses": top_expenses,
        "tag_rows": tag_rows,
    }


stats = {"2026-11": month_stats("2026-11"), "2026-12": month_stats("2026-12")}

EXPENSE_CATEGORIES = [
    "Rent", "Food", "Groceries", "Transport", "Utilities", "Shopping",
    "Entertainment", "Health", "Education", "Gifts", "Travel", "Subscriptions",
    "(uncategorized)",
]

BUDGET_FACTORS = {
    "2026-11": {
        "Rent": 1.00, "Food": 0.85, "Groceries": 1.10, "Transport": 0.90,
        "Utilities": 1.15, "Shopping": 0.80, "Entertainment": 1.20, "Health": 1.05,
        "Education": 0.90, "Gifts": 1.25, "Travel": 0.75, "Subscriptions": 1.00,
        "(uncategorized)": 1.00,
    },
    "2026-12": {
        "Rent": 1.00, "Food": 1.10, "Groceries": 0.95, "Transport": 1.05,
        "Utilities": 1.00, "Shopping": 1.15, "Entertainment": 0.85, "Health": 1.10,
        "Education": 1.05, "Gifts": 0.90, "Travel": 1.20, "Subscriptions": 1.00,
        "(uncategorized)": 1.00,
    },
}


def budget_for(ym: str):
    st = stats[ym]
    budgets = {}
    for cat in EXPENSE_CATEGORIES:
        actual = st["expense_by_cat"].get(cat, {}).get("total", 0)
        if actual == 0:
            continue
        factor = BUDGET_FACTORS[ym][cat]
        rupees = max(100, int(round(actual * factor / 10000)) * 100)
        budgets[cat] = rupees * 100
    return budgets


budgets = {"2026-11": budget_for("2026-11"), "2026-12": budget_for("2026-12")}

CATEGORY_NOTES = {
    "Rent": "Apartment rent in Indiranagar",
    "Food": "Meals, coffee, delivery and weekend dining",
    "Groceries": "Weekly produce, supermarket runs and household staples",
    "Transport": "Metro, buses, autos, cabs and fuel",
    "Utilities": "Electricity, water, gas, broadband and mobile recharge",
    "Shopping": "Clothing, electronics and household purchases",
    "Entertainment": "Movies, concerts, games and outings",
    "Health": "Pharmacy, dental, eye care, gym and fitness",
    "Education": "Courses, books and stationery",
    "Gifts": "Family gifts, weddings, donations and festive tips",
    "Travel": "Flights, trains, hotels and trip experiences",
    "Subscriptions": "Recurring digital subscriptions",
    "(uncategorized)": "Uncategorized small cash entries",
}


def tx_id(desc_fragment: str, ym: str | None = None) -> str:
    return find_tx_id(desc_fragment, ym)


def range_finance(start_day: str, end_day: str):
    income = scalar(
        "SELECT COALESCE(SUM(amount_minor),0) FROM active_transactions WHERE type='income' AND substr(occurred_at,1,10) BETWEEN ? AND ?",
        (start_day, end_day))
    expense = scalar(
        "SELECT COALESCE(SUM(amount_minor),0) FROM active_transactions WHERE type='expense' AND substr(occurred_at,1,10) BETWEEN ? AND ?",
        (start_day, end_day))
    count = scalar(
        "SELECT COUNT(*) FROM active_transactions WHERE substr(occurred_at,1,10) BETWEEN ? AND ?",
        (start_day, end_day))
    days = (date.fromisoformat(end_day) - date.fromisoformat(start_day)).days + 1
    return {"income": income, "expense": expense, "count": count, "days": days}


def range_sessions(start_day: str, end_day: str):
    rows = fetchall(
        "SELECT id, started_at, stopped_at, category, tags, description FROM sessions "
        "WHERE substr(started_at,1,10) BETWEEN ? AND ? ORDER BY started_at", (start_day, end_day))
    total_min = 0
    completed = 0
    by_cat = {}
    for r in rows:
        if r[2] is not None:
            start = datetime.fromisoformat(r[1].replace("Z", "+00:00"))
            stop = datetime.fromisoformat(r[2].replace("Z", "+00:00"))
            mins = int((stop - start).total_seconds() // 60)
            total_min += mins
            completed += 1
            by_cat[r[3]] = by_cat.get(r[3], 0) + mins
    return {"rows": rows, "total_minutes": total_min, "completed": completed, "by_cat": by_cat}


# ---------------------------------------------------------------------------
# Documents
# ---------------------------------------------------------------------------
def render_budget_table(ym):
    rows = []
    for cat in sorted(budgets[ym].keys(), key=lambda c: -budgets[ym][c]):
        amount = budgets[ym][cat]
        rows.append([cat, fmt_inr(amount), CATEGORY_NOTES.get(cat, "")])
    return md_table(["Category", "Budget", "Coverage"], rows)


def render_month_report(ym: str, month_label: str, doc_date: str, next_notes: str):
    st = stats[ym]
    total_exp = st["expense"]
    rows = []
    for cat, count, total in st["expense_rows"]:
        share = (total / total_exp * 100) if total_exp else 0
        diff = total - budgets[ym].get(cat, 0)
        rows.append([cat, count, fmt_inr(total), f"{share:.1f}%", fmt_inr(diff)])
    income_rows = [[cat, count, fmt_inr(total)] for cat, count, total in st["income_rows"]]
    method_rows = [[m, c, fmt_inr(e), fmt_inr(i)] for m, c, e, i in st["method_rows"]]
    top_rows = [[r[0], r[1][:10], r[2] or "(uncategorized)", r[3] or "", f"{r[4]} / {r[5]}".strip(" /"), r[6], fmt_inr(r[7])] for r in st["top_expenses"]]
    tag_rows = [[tag, c, fmt_inr(total)] for tag, c, total in st["tag_rows"]]
    sub_total = st["expense_by_cat"].get("Subscriptions", {}).get("total", 0)
    rent = st["expense_by_cat"].get("Rent", {}).get("total", 0)
    food = st["expense_by_cat"].get("Food", {}).get("total", 0)
    lines = [
        f"# Monthly Finance Report — {month_label}",
        f"Date: {doc_date}",
        "Owner: Ritu Sen (with Ananya Rao)",
        "Currency: INR (amounts shown in rupees; database stores integer paise)",
        "",
        "## Headline",
        f"- Active transactions (view active_transactions): {st['count_active']}.",
        f"- Soft-deleted transactions excluded from this report: {st['count_deleted']}.",
        f"- Income: **{fmt_inr(st['income'])}** across {sum(c for _, c, _ in st['income_rows'])} income entries.",
        f"- Expense: **{fmt_inr(st['expense'])}**.",
        f"- Net balance: **{fmt_inr(st['balance'])}**.",
        f"- Rent: {fmt_inr(rent)}; Food: {fmt_inr(food)}; Subscriptions: {fmt_inr(sub_total)}.",
        "",
        "## Expense by category",
        md_table(["Category", "Active count", "Total", "Share", "Vs budget"], rows),
        "",
        "## Income by category",
        md_table(["Category", "Count", "Total"], income_rows),
        "",
        "## Payment methods (active)",
        md_table(["Method", "Count", "Expense", "Income"], method_rows),
        "",
        "## Five largest active expenses",
        md_table(["ID", "Date", "Category", "Description", "Person / place", "Method", "Amount"], top_rows),
        "",
        "## Top expense tags",
        md_table(["Tag", "Count", "Total"], tag_rows),
        "",
        "## Reconciliation notes",
        next_notes,
        "",
        "Source of truth: SQLite table transactions filtered with deleted_at IS NULL (equivalent to the active_transactions view).",
    ]
    return "\n".join(lines)


# 1. November budget
write_doc("finance/budget-2026-11.md", f"""# November 2026 Budget
Date: 2026-11-01
Revised: 2026-11-12
Owner: Ritu Sen
Status: Final

## Plan
The November plan keeps rent fixed at {fmt_inr(2850000)} and tightens discretionary spending after a heavy October. Income target is salary {fmt_inr(8500000)} plus freelance target {fmt_inr(2000000)}.

{render_budget_table('2026-11')}

## Notes
- Food budget assumes two home-cooked dinners per week and one weekend outing.
- Subscriptions cover iCloud+, Spotify, Netflix, Notion, GitHub, Kindle Unlimited and the existing Headspace installment.
- Travel covers the Mysuru weekend trip; any hotel booking over {fmt_inr(400000)} needs a second check.
- The November reconciliation action is tracked as A-104 in meetings/action-items-register.csv.
- Files referenced: finance/monthly-report-2026-11.md, meetings/2026-11-24-monthly-retro.md.
""")

# 2. December budget
write_doc("finance/budget-2026-12.md", f"""# December 2026 Budget
Date: 2026-12-01
Owner: Ritu Sen
Status: Approved in sprint planning

## Changes from November
- Rent rises from {fmt_inr(2850000)} to {fmt_inr(2900000)} effective 2026-12-01.
- Travel budget rises for the Kochi family visit (flight, stay and local transport).
- Subscriptions plan assumes Netflix is cancelled before renewal and Figma Professional is added on December 5.
- Food allowance is slightly higher because of team lunches and the Christmas meal.

{render_budget_table('2026-12')}

## Targets and checks
- December income target: salary {fmt_inr(8800000)} plus freelance target {fmt_inr(3500000)}.
- Midmonth check on 2026-12-15; year-end close on 2026-12-31.
- Related documents: finance/budgets-nov-dec-2026.json, meetings/2026-12-01-sprint-planning.md, finance/monthly-report-2026-12.md.
""")

# 3. November monthly report
nov_note = (
    f"- November salary ({fmt_inr(8500000)}) posted on 2026-11-30; freelance invoices NL-1101 and KD-118 added "
    f"{fmt_inr(2550000)}.\n"
    f"- Six soft-deleted rows in November were excluded (duplicate Swiggy/Uber, wrong grocery amount, test entry, duplicate gym, cancelled hotel).\n"
    f"- The Coursera SQL course ({fmt_inr(320000)}) was restored after payment confirmation and is active with the restored tag.\n"
    f"- Food and Shopping finished over plan; Groceries and Utilities finished under plan.\n"
    f"- Netflix was charged {fmt_inr(64900)} on 2026-11-07; cancellation was requested before December renewal (see subscriptions audit)."
)
write_doc("finance/monthly-report-2026-11.md", render_month_report("2026-11", "November 2026", "2026-11-30", nov_note))

# 4. December monthly report
dec_income_extra = stats["2026-12"]["income_by_cat"].get("Reimbursement", {}).get("total", 0)
nov_exp = stats["2026-11"]["expense"]
dec_exp = stats["2026-12"]["expense"]
exp_delta = dec_exp - nov_exp
exp_pct = (exp_delta / nov_exp * 100) if nov_exp else 0
dec_note = (
    f"- December salary ({fmt_inr(8800000)}) posted on 2026-12-31; freelance income reached "
    f"{fmt_inr(stats['2026-12']['income_by_cat'].get('Freelance', {}).get('total', 0))}, plus "
    f"{fmt_inr(dec_income_extra)} in reimbursements (RE-01–RE-03).\n"
    f"- Six soft-deleted December rows were excluded, including the duplicate Netflix log and returned gift.\n"
    f"- Total expense changed by {fmt_inr(exp_delta)} ({exp_pct:+.1f}%) versus November; rent increased by {fmt_inr(50000)}.\n"
    f"- Subscriptions actual was {fmt_inr(stats['2026-12']['expense_by_cat'].get('Subscriptions', {}).get('total', 0))} versus a planned "
    f"{fmt_inr(293300)}. Netflix still billed {fmt_inr(64900)} on 2026-12-07 despite the cancellation note — tracked as A-112.\n"
    f"- Christmas Day expenses include lunch at Taj West End and a movie outing; New Year party contribution and late snack are dated 2026-12-31.\n"
    f"- Reimbursement RE-04 ({fmt_inr(115000)}) was still outstanding at month end."
)
write_doc("finance/monthly-report-2026-12.md", render_month_report("2026-12", "December 2026", "2026-12-31", dec_note))

# 5. Subscriptions audit
write_doc("finance/subscriptions-audit-2026-11-18.md", f"""# Subscriptions Audit
Date: 2026-11-18
Owner: Ananya Rao
Reviewer: Ritu Sen

## November charges
| Service | Monthly charge | Billing day | November status | December plan |
| --- | --- | --- | --- | --- |
| iCloud+ 200GB (Apple) | {fmt_inr(7500)} | 2 | Active | Renew |
| Spotify Premium | {fmt_inr(11900)} | 3 | Active | Renew |
| Netflix Standard | {fmt_inr(64900)} | 7 | Charged {fmt_inr(64900)} on 2026-11-07 | Cancel before December renewal |
| Headspace | {fmt_inr(59900)} | 9 | Charged {fmt_inr(59900)} on 2026-11-09 | Cancelled 2026-11-12; no December charge expected |
| Notion Plus | {fmt_inr(84000)} | 12 | Active | Renew |
| GitHub Pro | {fmt_inr(40000)} | 15 | Active | Renew |
| Kindle Unlimited | {fmt_inr(29900)} | 22 | Active | Renew |
| Figma Professional | {fmt_inr(120000)} | 5 | Not yet active | Add on 2026-12-05 after approval |

## Summary
- November subscription spend: **{fmt_inr(298100)}** across seven charges.
- Expected December run rate with Netflix cancelled, Headspace gone and Figma added: **{fmt_inr(293300)}**.
- Risk: if Netflix renews before the cancellation is confirmed, December subscription spend would rise by {fmt_inr(64900)}.
- Action A-112 in meetings/action-items-register.csv tracks confirming the Netflix cancellation.
- Source check: category Subscriptions in active transactions; soft-deleted duplicate logs are excluded.
""")

# 6. Reimbursements tracker
re01 = tx_id("Client dinner with Nimbus Labs", "2026-11")
re02 = tx_id("Cab to Nimbus Labs office", "2026-11")
re03 = tx_id("Client lunch with Kestrel Design", "2026-12")
re04 = tx_id("Airport cab for client visit", "2026-12")
pay_n = tx_id("Reimbursement payout — Nimbus Labs", "2026-12")
pay_k = tx_id("Reimbursement payout — Kestrel Design", "2026-12")
write_doc("finance/reimbursements-tracker-2026-12-16.md", f"""# Reimbursements Tracker
Date: 2026-12-16
Owner: Ritu Sen

| Ref | Expense date | Client | Purpose | Expense amount | Expense txn | Submitted | Approved | Payout date | Payout txn | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| RE-01 | 2026-11-05 | Nimbus Labs | Client dinner | {fmt_inr(270000)} | {re01} | 2026-11-06 | 2026-11-12 | 2026-12-05 | {pay_n} | Paid |
| RE-02 | 2026-11-12 | Nimbus Labs | Cab to client office | {fmt_inr(64000)} | {re02} | 2026-11-13 | 2026-11-18 | 2026-12-05 | {pay_n} | Paid |
| RE-03 | 2026-12-03 | Kestrel Design | Client lunch | {fmt_inr(195000)} | {re03} | 2026-12-04 | 2026-12-10 | 2026-12-20 | {pay_k} | Paid |
| RE-04 | 2026-12-14 | Nimbus Labs | Airport cab for client visit | {fmt_inr(115000)} | {re04} | 2026-12-15 | Pending | — | — | Submitted |

## Notes
- Nimbus Labs paid RE-01 and RE-02 together as {fmt_inr(334000)} on 2026-12-05 (income transaction {pay_n}, category Reimbursement).
- Kestrel Design paid RE-03 as {fmt_inr(195000)} on 2026-12-20 (income transaction {pay_k}, category Reimbursement).
- RE-04 is still outstanding at 2026-12-16 and should be followed up in January if not paid by 2026-12-31.
- Expenses are tagged reimbursable in the transactions table; only active rows are included.
""")

# 7. Finance summary CSV
all_cats = []
for ym in ("2026-11", "2026-12"):
    all_cats.extend(list(stats[ym]["expense_by_cat"].keys()))
    all_cats.extend(list(stats[ym]["income_by_cat"].keys()))
seen_cats = []
for c in all_cats:
    if c not in seen_cats:
        seen_cats.append(c)
ordered_cats = [c for c in EXPENSE_CATEGORIES if c in seen_cats] + [c for c in sorted(seen_cats) if c not in EXPENSE_CATEGORIES]
csv_buf = io.StringIO()
writer = csv.writer(csv_buf)
writer.writerow(["category", "type", "nov_budget_inr", "nov_actual_inr", "nov_variance_inr",
                 "dec_budget_inr", "dec_actual_inr", "dec_variance_inr", "mom_change_inr", "mom_change_pct"])
for cat in ordered_cats:
    nov_exp_cat = stats["2026-11"]["expense_by_cat"].get(cat)
    dec_exp_cat = stats["2026-12"]["expense_by_cat"].get(cat)
    nov_inc_cat = stats["2026-11"]["income_by_cat"].get(cat)
    dec_inc_cat = stats["2026-12"]["income_by_cat"].get(cat)
    type_ = "expense" if (nov_exp_cat or dec_exp_cat or cat in budgets["2026-11"] or cat in budgets["2026-12"]) else "income"
    nov_actual = nov_exp_cat["total"] if type_ == "expense" and nov_exp_cat else (nov_inc_cat["total"] if type_ == "income" and nov_inc_cat else 0)
    dec_actual = dec_exp_cat["total"] if type_ == "expense" and dec_exp_cat else (dec_inc_cat["total"] if type_ == "income" and dec_inc_cat else 0)
    nov_budget = budgets["2026-11"].get(cat) if type_ == "expense" else None
    dec_budget = budgets["2026-12"].get(cat) if type_ == "expense" else None
    nov_var = (nov_actual - nov_budget) if nov_budget is not None else None
    dec_var = (dec_actual - dec_budget) if dec_budget is not None else None
    change = dec_actual - nov_actual
    pct = (change / nov_actual * 100) if nov_actual else ""
    writer.writerow([
        cat, type_,
        plain_inr(nov_budget) if nov_budget is not None else "",
        plain_inr(nov_actual),
        plain_inr(nov_var) if nov_var is not None else "",
        plain_inr(dec_budget) if dec_budget is not None else "",
        plain_inr(dec_actual),
        plain_inr(dec_var) if dec_var is not None else "",
        plain_inr(change),
        f"{pct:.1f}" if pct != "" else "",
    ])
write_doc("finance/finance-summary-nov-dec-2026.csv", csv_buf.getvalue())

# 8. Budgets JSON
budgets_payload = {
    "currency": "INR",
    "unit": "paise (amount_minor integers)",
    "last_updated": "2026-12-01",
    "owner": "Ritu Sen",
    "budgets": {
        "2026-11": {k: v for k, v in sorted(budgets["2026-11"].items())},
        "2026-12": {k: v for k, v in sorted(budgets["2026-12"].items())},
    },
    "income_targets_minor": {
        "2026-11": {"Salary": 8500000, "Freelance": 2000000},
        "2026-12": {"Salary": 8800000, "Freelance": 3500000},
    },
    "notes": [
        "Expense budgets only; compare against active transactions (deleted_at IS NULL).",
        "November plan revised 2026-11-12; December plan approved 2026-12-01.",
        "Subscriptions December budget assumes Netflix cancelled and Figma Pro added.",
    ],
}
write_doc("finance/budgets-nov-dec-2026.json", json.dumps(budgets_payload, indent=2))

# 9. Meetings
write_doc("meetings/2026-11-03-project-kickoff.md", """# Atlas Onboarding — Project Kickoff
Date: 2026-11-03
Time: 10:00–10:50 IST
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Priya Shah, Kabir Rao
Absent: Ritu Sen

## Context
Atlas is the analytics onboarding migration for Nimbus Labs. We will move the event ingestion pipeline to the new schema and ship a dashboard export before the client's Q1 planning cycle.

## Decisions
- Use SQLite for local benchmark fixtures and PostgreSQL for Atlas staging (see projects/decision-log.md, D-001).
- Keep auth token refresh in Arjun's workstream; no external identity provider migration this quarter.
- Weekly Atlas sync every Tuesday; monthly retro on the last Tuesday.
- Internal beta target: **2027-01-15**. Public launch target: **2027-02-01**.

## Action items
- A-101 — Map existing event schema and migration risks (owner Kabir Rao, due 2026-11-10).
- A-102 — Implement OAuth token refresh and auth middleware (owner Arjun Nair, due 2026-11-20).
- A-103 — Define QA fixtures and migration checks (owner Kabir Rao, due 2026-11-24).
- A-104 — Reconcile November budget and subscriptions (owner Ritu Sen, due 2026-11-28).
- A-105 — Finalize dashboard export API shape (owner Ananya Rao, due 2026-12-04).

## Notes
Priya will share dashboard wireframes by Friday. Meera owns client communication. See projects/team-roster.md and projects/atlas-roadmap.md.
""")

write_doc("meetings/2026-11-10-weekly-sync.md", """# Atlas Weekly Sync
Date: 2026-11-10
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Priya Shah, Kabir Rao

## Updates
- Arjun: auth middleware skeleton is in place; token refresh tests are next. No blockers yet.
- Priya: dashboard wireframes finished; export button copy needs review.
- Kabir: event schema map is 70% complete; found two legacy fields used only by reporting exports.
- Ananya: finance review shows November food spend trending above plan; Ritu will check subscriptions.
- Meera: Nimbus Labs wants a short client review in early December.

## Actions
- A-102 stays in progress with Arjun; demo moved to 2026-12-02.
- A-103 QA fixtures due 2026-11-24.
- A-106 — Prepare Nimbus Labs client review deck (owner Meera Iyer, due 2026-12-04).
- A-104 budget reconciliation still pending with Ritu.

## References
meetings/2026-11-03-project-kickoff.md, finance/budget-2026-11.md, projects/risks-register.md.
""")

write_doc("meetings/2026-11-17-infra-review.md", """# Infrastructure and Tooling Review
Date: 2026-11-17
Attendees: Ananya Rao, Arjun Nair, Kabir Rao, Meera Iyer

## Topics
1. Read-only SQL guard for the database tool: allow SELECT/WITH only, reject writes at the parser and open SQLite in read-only mode.
2. Document tools: support md, txt, csv, json, yaml and pdf; cap file size at 2 MiB and require relative paths.
3. Backup and migration discipline: no manual edits to schema version; Drift must open database version 4 without migration.
4. Benchmark direction: use a canonical seeded dataset with deterministic IDs for finance, timer and document domains.

## Decisions
- Adopt a single active_transactions view for human-facing finance summaries; SQL authors may use transactions with deleted_at IS NULL when they need audit visibility.
- Keep the local benchmark dataset under /tmp/sky-bench/canonical/ and the seeding script at /tmp/sky-bench/seed.py.
- Log all tool risks in projects/risks-register.md (R-02 data drift, R-05 finance spreadsheet mismatch).

## Actions
- A-103 — Add SQL guard timeout and rejection tests (owner Arjun Nair, due 2026-11-24).
- A-107 — Draft benchmark plan and query families (owner Ananya Rao, due 2026-12-10).
""")

write_doc("meetings/2026-11-24-monthly-retro.md", """# November Retrospective
Date: 2026-11-24
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Priya Shah, Kabir Rao, Ritu Sen

## What went well
- Atlas kickoff was clear and the event schema map is nearly complete.
- Auth middleware skeleton landed without changing the public contract.
- Monthly finance tracking is consistent: rent and utilities are predictable and subscriptions were audited.
- Ananya kept a steady study cadence alongside project work.

## What slipped
- A-102 auth demo slipped from mid-November to 2026-12-02 because of token refresh edge cases.
- Documentation search tests were not written; A-108 moved to December.
- November food spend ran over plan, driven by team dinners and weekend outings.

## Action status
- **A-104 (November budget reconciliation) is done** — Ritu shared the final numbers on 2026-11-24.
- A-102 remains in progress.
- A-103 remains in progress; QA fixtures are not finished yet.

## December focus
- Close A-102 and run the client review.
- Freeze the Sky benchmark seed and document query families.
- Complete year-end budget close by 2026-12-31.
""")

write_doc("meetings/2026-12-01-sprint-planning.md", """# December Sprint Planning
Date: 2026-12-01
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Priya Shah, Kabir Rao

## Sprint goals
1. Finish Atlas auth token refresh and demo it on 2026-12-02.
2. Prepare and run the Nimbus Labs client review on 2026-12-08.
3. Freeze the canonical Sky benchmark dataset and 30 query families.
4. Close November books and confirm December subscription changes.

## Decisions
- Rent revision to ₹29,000.00 is effective 2026-12-01; no dispute with landlord.
- Approve Figma Professional at ₹1,200.00/month starting 2026-12-05.
- Confirm Netflix cancellation before its December renewal; Ritu to own A-112.
- Travel budget for the Kochi family visit is approved in finance/budget-2026-12.md.

## Actions
- A-105 — Finalize dashboard export API shape (owner Ananya Rao, due 2026-12-04).
- A-106 — Prepare client review deck (owner Meera Iyer, due 2026-12-04).
- A-107 — Freeze benchmark dataset and query families (owner Ananya Rao, due 2026-12-10).
- A-108 — Write document search regression tests (owner Priya Shah, due 2026-12-15).
""")

write_doc("meetings/2026-12-08-client-review.md", """# Nimbus Labs Client Review
Date: 2026-12-08
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Sonia Kulkarni (Nimbus Labs)
Apologies: Priya Shah, Kabir Rao

## Client feedback
- Nimbus Labs accepted the analytics milestone; invoice NL-1125 for ₹22,000.00 was issued today and is payable within 15 days.
- Sonia asked for a CSV export in addition to JSON; this becomes a post-beta enhancement.
- Dashboard labels are approved with one copy change on the export button.

## Delivery status
- Arjun confirmed the API integration is complete and ready for QA.
- The export endpoint returns 12 columns and passes local smoke checks.
- Remaining work before internal beta: dashboard polish and production staging checklist.

## Actions
- A-108 — Write document search regression tests (owner Priya Shah, due 2026-12-15).
- A-109 — Add CSV export request to backlog (owner Meera Iyer, due 2026-12-19).
- A-110 — Update risk register after client feedback (owner Arjun Nair, due 2026-12-15).
""")

write_doc("meetings/2026-12-15-midmonth-checkin.md", """# Midmonth Check-in
Date: 2026-12-15
Time: 11:30 IST / 06:00 UTC
Attendees: Ananya Rao, Meera Iyer, Ritu Sen

## Progress
- Ananya started a focused coding session at 07:30 UTC on 2026-12-15 for the Sky benchmark harness (still active during this check-in).
- November books are closed; December actuals are tracking roughly in line with rent and travel expectations.
- The Kochi trip expenses (flight, hotel, local transport) are all recorded; the airport cab for the client visit is tracked as RE-04.
- SQL notes and benchmark research notes are drafted.

## Concerns
- Action A-102 is still shown as in progress in several places even though the client review on December 8 said API integration was complete. Meera will clarify with Arjun.
- A-112 (Netflix cancellation) is overdue and the December 7 charge posted.
- Study log for November includes an untracked reading row that does not match the timer sessions.

## Next checkpoint
2026-12-22 year-end prep. Bring reimbursement status for RE-04 and draft December close figures.
""")

write_doc("meetings/2026-12-22-year-end-prep.md", """# Year-End Prep
Date: 2026-12-22
Attendees: Ananya Rao, Meera Iyer, Ritu Sen, Kabir Rao

## Agenda
1. Close December books and reconcile budget vs actual.
2. Collect invoices and reimbursement receipts, especially RE-04.
3. Prepare 2027 Q1 priorities and Atlas beta plan.
4. Holiday shutdown on 2026-12-25 and 2026-12-26.

## Decisions
- December monthly report and finance summary CSV are due 2026-12-31.
- Year-end reflection will be written on 2026-12-31.
- Do not carry unresolved Netflix charge into January without a support ticket; A-112 is due 2026-12-23.
- Study plan ends with the SQL mock review on 2026-12-30.

## Actions
- A-111 — Collect and file December receipts (owner Ananya Rao, due 2026-12-28).
- A-112 — Contact Netflix support about December charge (owner Ritu Sen, due 2026-12-23).
- A-113 — Confirm RE-04 reimbursement timeline with Nimbus Labs (owner Meera Iyer, due 2026-12-29).
- A-114 — Archive November–December benchmark run notes (owner Kabir Rao, due 2027-01-05).
""")

# 10. Action items register CSV
action_rows = [
    ["A-101", "2026-11-03", "Kabir Rao", "2026-11-10", "Done", "High", "meetings/2026-11-03-project-kickoff.md", "projects/atlas-roadmap.md", "Event schema map completed 2026-11-09; two legacy fields documented."],
    ["A-102", "2026-11-03", "Arjun Nair", "2026-12-02", "In Progress", "Critical", "meetings/2026-11-03-project-kickoff.md", "projects/atlas-status-2026-12-14.md", "Auth token refresh still being hardened; client review note conflicts with status report."],
    ["A-103", "2026-11-03", "Kabir Rao", "2026-11-24", "In Progress", "High", "meetings/2026-11-03-project-kickoff.md", "meetings/2026-11-17-infra-review.md", "QA fixtures and migration checks still open at Dec 15."],
    ["A-104", "2026-11-03", "Ritu Sen", "2026-11-28", "In Progress", "Medium", "meetings/2026-11-03-project-kickoff.md", "finance/budget-2026-11.md", "Retro on Nov 24 says done, but register still awaits December rent confirmation."],
    ["A-105", "2026-11-03", "Ananya Rao", "2026-12-04", "Done", "High", "meetings/2026-11-03-project-kickoff.md", "projects/sky-benchmark-plan.md", "Dashboard export API shape finalized 2026-12-04."],
    ["A-106", "2026-11-10", "Meera Iyer", "2026-12-04", "Done", "High", "meetings/2026-11-10-weekly-sync.md", "meetings/2026-12-08-client-review.md", "Client review deck delivered 2026-12-08."],
    ["A-107", "2026-11-17", "Ananya Rao", "2026-12-10", "Done", "High", "meetings/2026-11-17-infra-review.md", "projects/sky-benchmark-plan.md", "Benchmark plan and query families frozen."],
    ["A-108", "2026-12-01", "Priya Shah", "2026-12-15", "Blocked", "Medium", "meetings/2026-12-01-sprint-planning.md", "meetings/2026-12-08-client-review.md", "Blocked on document fixture examples; export copy change took priority."],
    ["A-109", "2026-12-08", "Meera Iyer", "2026-12-19", "Done", "Low", "meetings/2026-12-08-client-review.md", "meetings/2026-12-15-midmonth-checkin.md", "CSV export request added to backlog."],
    ["A-110", "2026-12-08", "Arjun Nair", "2026-12-15", "Done", "Medium", "meetings/2026-12-08-client-review.md", "projects/risks-register.md", "Risk register updated 2026-12-15."],
    ["A-111", "2026-12-22", "Ananya Rao", "2026-12-28", "Not Started", "Medium", "meetings/2026-12-22-year-end-prep.md", "finance/reimbursements-tracker-2026-12-16.md", "Collect December receipts and file them."],
    ["A-112", "2026-12-01", "Ritu Sen", "2026-12-23", "Overdue", "Medium", "meetings/2026-12-01-sprint-planning.md", "finance/subscriptions-audit-2026-11-18.md", "Netflix still charged Dec 7; support ticket not raised yet."],
    ["A-113", "2026-12-22", "Meera Iyer", "2026-12-29", "Not Started", "Medium", "meetings/2026-12-22-year-end-prep.md", "finance/reimbursements-tracker-2026-12-16.md", "Follow up RE-04 with Nimbus Labs."],
    ["A-114", "2026-12-22", "Kabir Rao", "2027-01-05", "Not Started", "Low", "meetings/2026-12-22-year-end-prep.md", "projects/sky-benchmark-plan.md", "Archive Nov-Dec benchmark run notes."],
]
csv_buf = io.StringIO()
w = csv.writer(csv_buf)
w.writerow(["action_id", "created_date", "owner", "due_date", "status", "priority", "source_doc", "related_doc", "notes"])
w.writerows(action_rows)
write_doc("meetings/action-items-register.csv", csv_buf.getvalue())

# 11. Projects
write_doc("projects/atlas-roadmap.md", """# Atlas Onboarding — Roadmap
Last updated: 2026-11-28
Owner: Meera Iyer
Status: Active

## Objective
Migrate Nimbus Labs event ingestion to the Atlas schema, ship a dashboard export, and complete onboarding before Q1 planning.

## Milestones
| Milestone | Target date | Owner | Status | Dependencies |
| --- | --- | --- | --- | --- |
| Event schema map | 2026-11-10 | Kabir Rao | Done | Legacy export field list |
| Auth middleware demo | 2026-12-02 | Arjun Nair | At risk | OAuth token refresh tests |
| Dashboard wireframes | 2026-11-13 | Priya Shah | Done | Client brand notes |
| Client review | 2026-12-08 | Meera Iyer | Done | Demo environment |
| Internal beta | 2027-01-08 | Ananya Rao | Planned | Auth, QA fixtures, staging checklist |
| Public launch | 2027-01-29 | Meera Iyer | Planned | Client sign-off, CSV export if approved |

## Phases
1. Discovery and schema mapping (November).
2. Auth, dashboard export and QA fixtures (December).
3. Staging cutover and beta hardening (January).

## Out of scope
- Identity provider migration.
- Real-time streaming ingestion; batch sync remains the release target.

## References
meetings/2026-11-03-project-kickoff.md, projects/atlas-status-2026-11-20.md, projects/risks-register.md.
""")

write_doc("projects/atlas-status-2026-11-20.md", """# Atlas Status — 2026-11-20
Owner: Ananya Rao
Overall status: **Green** (watch on auth demo)

## Completed
- Event schema map finished 2026-11-09 (A-101).
- Dashboard wireframes approved; export button copy under review.
- Database schema version 4 and backup helper verified in staging.

## In progress
- OAuth token refresh middleware (Arjun). Demo planned for 2026-12-02.
- QA fixtures and migration checks (Kabir) — due 2026-11-24.
- November budget reconciliation (Ritu) — due 2026-11-28.

## Blockers and risks
- Token refresh edge cases could delay the demo by one week.
- Risk R-02 (benchmark data drift) is being mitigated with deterministic IDs.
- Legacy reporting fields still need a migration mapping note.

## Next two weeks
1. Finish auth middleware and run the December 2 demo.
2. Complete QA fixtures.
3. Close November finances and publish the monthly report.
4. Hold the November 24 retrospective.

## References
meetings/2026-11-17-infra-review.md, meetings/2026-11-24-monthly-retro.md, projects/atlas-roadmap.md.
""")

write_doc("projects/atlas-status-2026-12-14.md", """# Atlas Status — 2026-12-14
Owner: Ananya Rao
Overall status: **Amber**

## Summary
API integration remains **blocked on OAuth token refresh**; the staging environment rejects refresh tokens after rotation. This is not ready for QA despite optimistic meeting notes. Internal beta is now expected on **2027-01-22** (moved from 2027-01-08 in the roadmap).

## Completed
- Dashboard export API shape finalized 2026-12-04 (A-105).
- Nimbus Labs client review held 2026-12-08; milestone accepted and invoice NL-1125 issued.
- Risk register updated 2026-12-15 (A-110).

## Blocked / open
- A-102: OAuth token refresh fix in progress; pair with Arjun on 2026-12-16.
- A-103: QA fixtures still incomplete.
- A-108: document search tests blocked on fixture examples.
- A-112: Netflix cancellation overdue; finance follow-up needed.

## Impact
- Auth demo cannot be marked complete.
- Beta testers cannot reliably rotate sessions in staging.
- Public launch target of 2027-01-29 may slip unless auth is fixed before 2027-01-05.

## References
meetings/2026-12-08-client-review.md, projects/risks-register.md, projects/decision-log.md.
""")

write_doc("projects/sky-benchmark-plan.md", """# Sky Benchmark Plan
Date: 2026-12-10
Updated: 2026-12-15
Owners: Ananya Rao, Kabir Rao

## Goal
Measure how reliably Sky answers multi-step questions over seeded finance, timer and document data. The canonical dataset lives at /tmp/sky-bench/canonical/ and is rebuilt by /tmp/sky-bench/seed.py.

## Dataset domains
1. **Finance** — transactions table plus active_transactions view; integer paise; soft-deleted rows excluded from active analytics.
2. **Timer** — sessions table with categories, tags and ISO UTC timestamps; one active session on 2026-12-15.
3. **Documents** — markdown, CSV and JSON files across finance, meetings, projects, study, journal, reviews, data and research.

## Query families (30 planned)
- Aggregation and ranking: monthly spend, top categories, largest expenses, method mix, tag totals.
- Temporal: weekday patterns, month boundaries, Dec 25/31, MoM changes, active timer on Dec 15.
- Exclusion and edge cases: soft-deleted duplicates, restored transaction, null fields, uncategorized rows.
- Cross-source: budget vs actual from JSON/CSV vs SQLite, reimbursement tracker vs tagged transactions, subscription audit vs actual charges.
- Documents: action item owners/status, contradictions, repeated topics, document counts and references.

## Evaluation metrics
- Answer correctness and numeric fidelity.
- SQL correctness (read-only, active-only where appropriate, UTC boundaries).
- Document citation accuracy and contradiction detection.
- Tool efficiency and latency; see research/benchmark-query-metrics.md.

## Actions
- A-107 freeze dataset and query families (done 2026-12-10).
- A-114 archive run notes by 2027-01-05.
- Related notes: research/agent-tooling-notes.md, study/notes-sql-window-functions.md.
""")

write_doc("projects/decision-log.md", """# Decision Log
Owner: Meera Iyer

| ID | Date | Decision | Context | Owner | Status |
| --- | --- | --- | --- | --- | --- |
| D-001 | 2026-11-05 | Use SQLite for local benchmark fixtures and PostgreSQL for Atlas staging | Local reproducibility and fast tests; staging needs concurrent writers | Ananya Rao | Accepted |
| D-002 | 2026-11-17 | Database tool opens SQLite read-only and allows a single SELECT/WITH query | Prevent accidental mutation during analytics queries | Arjun Nair | Accepted |
| D-003 | 2026-11-17 | active_transactions view hides soft-deleted rows for reporting | Avoid duplicate charges in finance summaries | Ritu Sen | Accepted |
| D-004 | 2026-11-24 | Keep timer active-session invariant in application logic, not a DB unique index | Supports emergency recovery and explicit migration path | Ananya Rao | Accepted |
| D-005 | 2026-12-01 | Approve Figma Pro and cancel Netflix before December renewal | Subscription cleanup; Figma needed for dashboard polish | Ritu Sen | Accepted |
| D-006 | 2026-12-10 | Freeze canonical benchmark seed with deterministic IDs | Needed for reproducible benchmark comparisons | Ananya Rao | Accepted |
| D-007 | 2026-12-15 | Reaffirm read-only SQL tool and document search as separate tools | Different failure modes; keep routing transparent | Kabir Rao | Accepted |

## Notes
- D-005 depends on A-112; the December Netflix charge is a reconciliation exception.
- D-004 means a database check must confirm exactly one row has stopped_at IS NULL.
""")

write_doc("projects/risks-register.md", """# Risks Register
Last reviewed: 2026-12-15
Owner: Meera Iyer

| Risk ID | Risk | Owner | Likelihood | Impact | Status | Mitigation |
| --- | --- | --- | --- | --- | --- | --- |
| R-01 | OAuth token refresh blocks Atlas beta | Arjun Nair | High | High | Open | Pairing session 2026-12-16; fallback token cache rotation |
| R-02 | Benchmark data drift breaks comparisons | Kabir Rao | Medium | Medium | Mitigated | Deterministic seed script and fixed IDs; verify schema version 4 |
| R-03 | Subscription creep and unverified cancellations | Ritu Sen | Medium | Low | Open | Monthly subscription audit; action A-112 |
| R-04 | Study plan collides with Atlas crunch | Ananya Rao | Medium | Medium | Watch | Protect morning study blocks; review weekly |
| R-05 | Finance notes disagree with ledger | Ritu Sen | Low | Medium | Open | Use active transactions as source of truth; reconcile monthly |
| R-06 | Client asks for out-of-scope CSV export | Meera Iyer | Medium | Medium | Watch | Logged as backlog item A-109 |

## Review notes
- R-01 escalated from Medium to High on 2026-12-14 after staging refresh failures.
- R-02 mitigation landed with the canonical seed under /tmp/sky-bench/canonical/.
- R-05 evidence: retro says A-104 is done while the action register says In Progress; November study log also has an untracked row.
""")

write_doc("projects/team-roster.md", """# Team Roster
Date: 2026-11-03
Updated: 2026-12-01

| Name | Role | Location | Timezone | Primary projects | Backup |
| --- | --- | --- | --- | --- | --- |
| Ananya Rao | Data / AI engineer | Bengaluru | IST (UTC+05:30) | Atlas migration, Sky benchmark, study plan | Meera Iyer |
| Meera Iyer | Delivery lead | Bengaluru | IST | Atlas client delivery, retros | Ananya Rao |
| Arjun Nair | Backend engineer | Kochi | IST | Atlas auth, API, SQL guard | Kabir Rao |
| Priya Shah | Product designer | Pune | IST | Dashboard UX, document search tests | Meera Iyer |
| Kabir Rao | QA / data engineer | Bengaluru | IST | Event schema map, fixtures, benchmark eval | Arjun Nair |
| Ritu Sen | Finance / ops (part-time) | Kolkata | IST | Budgets, subscriptions, reimbursements | Ananya Rao |
| Sonia Kulkarni | Client lead (Nimbus Labs) | Mumbai | IST | External stakeholder, milestone sign-off | — |

## Recurring cadence
- Atlas weekly sync: Tuesdays, 10:00 IST.
- Monthly retro: last Tuesday of month.
- Finance close: last working day of month.
- Client reviews: first or second week of month as needed.
""")

# 12. Study docs
write_doc("study/study-plan-nov-dec-2026.md", """# Study Plan — November & December 2026
Date: 2026-11-01
Updated: 2026-12-01
Owner: Ananya Rao

## Goals
- Consolidate distributed systems fundamentals (replication, quorum, partitioning, consensus).
- Become fluent with SQL window functions, CTEs and SQLite JSON functions.
- Complete two mock tests and keep a weekly reading cadence.

## Weekly cadence
- 3 focused study blocks on weekdays (45–90 minutes each).
- 1 longer weekend block (90–180 minutes) for mock questions or chapter review.
- Short reading block on weekends when the week is busy.
- Log sessions in the timer with category study and tags such as distributed-systems, sql and exam.

## November plan
- Weeks 1–2: DDIA chapters 1–4 and replication.
- Weeks 3–4: partitioning, SQL window functions, first mock test (2026-11-14).
- Target: 18–22 focused hours.

## December plan
- Week 1: finish DDIA chapter 6 and review mock mistakes.
- Weeks 2–3: SQL practice, indexing and json_each exercises; deep study weekend on 2026-12-13.
- Week 4: mock review and 2027 reading list.
- Target: 20–24 focused hours.

## References
study/study-log-2026-11.csv, study/notes-distributed-systems.md, study/notes-sql-window-functions.md, data/time-log-2026-11.csv.
""")

write_doc("study/notes-distributed-systems.md", """# Study Notes — Distributed Systems
Date: 2026-11-22
Topic: Replication, quorum and partitioning
Source: DDIA chapters 5–6, Raft paper

## Key ideas
1. **Replication lag** creates read-your-writes anomalies unless reads are routed to the leader or tracked with a write token.
2. **Quorum writes** (W + R > N) improve consistency but do not guarantee linearizability by themselves.
3. **Partitioning** by key range helps range scans; hash partitioning spreads hot keys. Rebalancing must avoid moving all data at once.
4. **Idempotency keys** make retried writes safe during failover; this is directly relevant to Atlas webhook retries.
5. **Leader leases** simplify stale-leader detection but depend on bounded clock drift.

## Atlas connection
- The webhook retry bug on 2026-11-07 was caused by missing idempotency on duplicate delivery.
- Auth token refresh is a separate failure mode from replication; do not conflate session rotation with data consistency.

## Open questions
- When should a read repair be synchronous versus background?
- How do quorum reads interact with read replicas in staging?

## Related documents
notes/reading-list.md, study/notes-sql-window-functions.md, meetings/2026-11-17-infra-review.md.
""")

write_doc("study/notes-sql-window-functions.md", """# Study Notes — SQL Window Functions and SQLite JSON
Date: 2026-12-12
Topic: Window functions, CTEs, JSON arrays, date bucketing

## Window function patterns
- Running total: SUM(amount_minor) OVER (PARTITION BY category ORDER BY occurred_at ROWS UNBOUNDED PRECEDING).
- Ranking within month: ROW_NUMBER() OVER (PARTITION BY substr(occurred_at,1,7) ORDER BY amount_minor DESC).
- Month-over-month comparison: aggregate by month in a CTE, then use LAG(total) OVER (ORDER BY month).

## SQLite JSON patterns
- tags is stored as a JSON array string, e.g. ["work","reimbursable"].
- Expand tags with json_each(tags):
  SELECT json_each.value AS tag, SUM(t.amount_minor) FROM transactions t, json_each(t.tags) WHERE t.deleted_at IS NULL GROUP BY 1;
- Do not use LIKE '%tag%' for exact tag matches; substring matches can double-count work and work-lunch.

## Schema hygiene
- Use active_transactions for user-facing spend; it already filters deleted_at IS NULL.
- For audit questions, query transactions and include deleted_at.
- Timestamps are ISO-8601 UTC strings; substr(occurred_at,1,7) yields YYYY-MM.
- amount_minor is integer paise; divide by 100.0 for rupees in display, but keep integer arithmetic for totals.

## Pitfalls from our data
- November and December each contain soft-deleted duplicates and one restored active course transaction tagged restored.
- Two active rows have category = NULL; use COALESCE(category,'(uncategorized)') if reporting a complete breakdown.
- The action item register can disagree with meeting notes; always cross-check document dates.
""")

# Study log CSV derived from Nov study sessions plus an intentional untracked row
nov_study = [s for s in sessions if s["category"] == "study" and s["started_at"].startswith("2026-11") and s["stopped_at"]]
csv_buf = io.StringIO()
w = csv.writer(csv_buf)
w.writerow(["date", "topic", "minutes", "source_timer_tag", "notes"])
for s in nov_study:
    start = s["started_dt"]
    stop = s["stopped_dt"]
    mins = int((stop - start).total_seconds() // 60)
    w.writerow([start.strftime("%Y-%m-%d"), s["description"], mins, "timer", s["id"]])
w.writerow(["2026-11-29", "Reading DDIA chapter 6 (offline, not tracked in timer)", "60", "untracked", "Intentional study-log extra row for cross-check"])
write_doc("study/study-log-2026-11.csv", csv_buf.getvalue())


# 13. Journal docs
def total_duration_minutes(prefix: str, category: str | None = None, date_from: str | None = None, date_to: str | None = None):
    rows = fetchall("SELECT started_at, stopped_at, category FROM sessions WHERE stopped_at IS NOT NULL")
    total = 0
    for started, stopped, cat in rows:
        if date_from and started[:10] < date_from:
            continue
        if date_to and started[:10] > date_to:
            continue
        if prefix and not started.startswith(prefix):
            continue
        if category and cat != category:
            continue
        a = datetime.fromisoformat(started.replace("Z", "+00:00"))
        b = datetime.fromisoformat(stopped.replace("Z", "+00:00"))
        total += int((b - a).total_seconds() // 60)
    return total


nov_study_min = total_duration_minutes("2026-11", "study")
dec_study_min = total_duration_minutes("2026-12", "study")
dec_before15_min = total_duration_minutes("2026-12", None, "2026-12-01", "2026-12-14")
nov_min = total_duration_minutes("2026-11")
dec_min = total_duration_minutes("2026-12")
nov_sess_count = sum(1 for s in sessions if s["started_at"].startswith("2026-11"))
dec_sess_count = sum(1 for s in sessions if s["started_at"].startswith("2026-12"))
active_sess = [s for s in sessions if s["stopped_at"] is None]
assert len(active_sess) == 1
active_id = active_sess[0]["id"]
restored_id = [t["id"] for t in txs if "restored" in t["tags"]][0]

write_doc("journal/2026-11-30-monthly-reflection.md", f"""# Monthly Reflection — November 2026
Date: 2026-11-30
Author: Ananya Rao

## Money
November ended with income of {fmt_inr(stats['2026-11']['income'])} and expenses of {fmt_inr(stats['2026-11']['expense'])}, a net surplus of {fmt_inr(stats['2026-11']['balance'])}. Rent and utilities were predictable, but food ran over plan because of team dinners and weekend outings. The Coursera SQL course was restored after I confirmed the payment. I need to stop ordering breakfast delivery on busy weekdays.

## Work and Atlas
The kickoff on November 3 set a clear scope. The event schema map is done, but auth token refresh is slower than hoped and A-102 slipped into December. The November 24 retro recorded the budget reconciliation as done even though the register still says in progress; that mismatch is on my list to fix.

## Study
I logged **{nov_study_min / 60:.1f} hours** of study sessions in the timer for November. The study log CSV adds an extra untracked reading row, so it will show more than the timer — remember that when comparing documents. Distributed systems notes are in good shape; SQL window functions still need practice.

## Timer and energy
There were **{nov_sess_count} sessions** in November, totaling **{nov_min / 60:.1f} hours**. The late-night debugging session on November 7 was productive but I slept badly the next day. Next month I want to keep coding sprints earlier and protect sleep.

## December intentions
1. Close A-102 and test token refresh thoroughly.
2. Keep food spending closer to plan during the Kochi trip and holidays.
3. Finish SQL notes and complete at least one mock test.
4. Verify the Netflix cancellation and reconcile subscriptions.
""")

write_doc("journal/2026-12-15-midmonth-journal.md", f"""# Midmonth Journal — 2026-12-15
Date: 2026-12-15
Author: Ananya Rao

Today started with a focused coding block at 07:30 UTC for the Sky benchmark harness; it is still running while I write this. The midmonth check-in with Meera and Ritu was useful — rent is higher this month, the Kochi trip is mostly paid for, and December spending is close to plan apart from the Netflix surprise.

## December so far
- Completed sessions logged through 2026-12-14: **{dec_before15_min / 60:.1f} hours**.
- The December 13 deep study block for SQL window functions went well; I drafted study/notes-sql-window-functions.md the day before.
- The Nimbus Labs reimbursement of ₹3,340.00 arrived on December 5 for RE-01 and RE-02. RE-03 was approved on December 10 and should be paid by Kestrel Design soon; RE-04 for the airport cab was submitted today and is still pending.

## Friction
- The client review on December 8 said API integration was complete, but the December 14 status report says auth is blocked on OAuth token refresh. I trust the status report and will pair with Arjun tomorrow.
- Netflix charged ₹649.00 on December 7 even though the subscriptions audit expected cancellation. A-112 is overdue.
- I need to stop buying lunch delivery when the office canteen is open; Food is still the easiest category to trim.

## Focus for the rest of December
Finish the benchmark harness, close the year-end books cleanly, and write the year-end reflection without rushing it on December 31.
""")

write_doc("journal/2026-12-31-year-end-reflection.md", f"""# Year-End Reflection — 2026
Date: 2026-12-31
Author: Ananya Rao

## December close
December income was {fmt_inr(stats['2026-12']['income'])} and expenses were {fmt_inr(stats['2026-12']['expense'])}, leaving a net balance of {fmt_inr(stats['2026-12']['balance'])}. Compared with November, spending changed by {fmt_inr(stats['2026-12']['expense'] - stats['2026-11']['expense'])}; rent rose by ₹500 and the Kochi trip lifted travel. Reimbursements added {fmt_inr(stats['2026-12']['income_by_cat'].get('Reimbursement', {}).get('total', 0))} of income.

## What I learned
- A deterministic dataset is worth the effort: the benchmark seed makes finance, timer and document checks repeatable.
- A soft-delete field is not enough if reports forget to filter it; active_transactions should be the default view.
- Contradictions in notes are real: A-104 is marked done in the retro and in progress in the register, and the client review overstates API readiness.
- Subscription reviews need calendar reminders, not just good intentions. Netflix still posted on December 7.

## Timer and study
December contained **{dec_sess_count} sessions** totaling **{dec_min / 60:.1f} completed hours** plus the active session on December 15. Study sessions accounted for **{dec_study_min / 60:.1f} hours** in December versus **{nov_study_min / 60:.1f} hours** in November. The late-night sessions were fun but I want fewer of them next year.

## 2027 intentions
1. Ship Atlas internal beta and keep auth risks visible early.
2. Keep monthly finances reconciled by the 5th of the next month.
3. Read four technical books and finish the advanced SQL course.
4. Protect sleep on weeknights and move deep work into daylight blocks.
""")

# 14. Reviews (computed weekly stats)
def session_summary_for_range(start_day, end_day):
    return range_sessions(start_day, end_day)


def finance_summary_for_range(start_day, end_day):
    return range_finance(start_day, end_day)


w1f = finance_summary_for_range("2026-11-02", "2026-11-08")
w1s = session_summary_for_range("2026-11-02", "2026-11-08")
write_doc("reviews/weekly-review-2026-11-08.md", f"""# Weekly Review — Week of 2026-11-02
Date: 2026-11-08
Author: Ananya Rao

## Finance
- Active transactions in the week: {w1f['count']}; spending {fmt_inr(w1f['expense'])}; income {fmt_inr(w1f['income'])}.
- Rent and electricity posted at the start of the month; the rest of the week was mostly food, transport and groceries.
- Client dinner on November 5 for ₹2,700.00 is reimbursable under RE-01.

## Timer
- Completed sessions: {w1s['completed']}, totaling {w1s['total_minutes'] / 60:.1f} hours.
- The late-night Atlas debugging session on November 7 ran into November 8; it helped find the webhook retry issue.
- Reading and exercise showed up on the weekend.

## Atlas and admin
- Kickoff held November 3 (meetings/2026-11-03-project-kickoff.md).
- A-101 schema map due November 10; A-102 auth demo moved to December 2.
- Checked November budget (finance/budget-2026-11.md); food needs watching.

## Next week
Finish the schema map, finish auth skeleton, and study replication notes.
""")

w2f = finance_summary_for_range("2026-11-16", "2026-11-22")
w2s = session_summary_for_range("2026-11-16", "2026-11-22")
write_doc("reviews/weekly-review-2026-11-22.md", f"""# Weekly Review — Week of 2026-11-16
Date: 2026-11-22
Author: Ananya Rao

## Finance
- Active transactions in the week: {w2f['count']}; spending {fmt_inr(w2f['expense'])}; income {fmt_inr(w2f['income'])}.
- Subscriptions audit published November 18; Netflix cancellation was requested and Headspace was cancelled after its November charge.
- Gym membership and dental checkup posted this week; concert tickets on November 22 were a planned social expense.
- Client cab on November 12 is reimbursable under RE-02.

## Timer
- Completed sessions: {w2s['completed']}, totaling {w2s['total_minutes'] / 60:.1f} hours.
- Most hours went to {', '.join(f'{k} ({v/60:.1f}h)' for k, v in sorted(w2s['by_cat'].items(), key=lambda kv: -kv[1])[:3])}.
- Late-night reading on November 21 counted toward study/reading, not formal study; keep it separate when checking study targets.

## Atlas
- November 20 status is green with a watch on auth (projects/atlas-status-2026-11-20.md).
- Infra review on November 17 confirmed read-only SQL and table/view semantics (meetings/2026-11-17-infra-review.md).
- Distributed systems notes written today (study/notes-distributed-systems.md).

## Next week
Monthly retro on November 24; close November budget; prepare December travel and rent changes.
""")

w3f = finance_summary_for_range("2026-11-30", "2026-12-06")
w3s = session_summary_for_range("2026-11-30", "2026-12-06")
write_doc("reviews/weekly-review-2026-12-06.md", f"""# Weekly Review — Week of 2026-11-30
Date: 2026-12-06
Author: Ananya Rao

## Finance
- Active transactions in the week: {w3f['count']}; spending {fmt_inr(w3f['expense'])}; income {fmt_inr(w3f['income'])}.
- Month boundary: November salary posted November 30; December rent jumped to ₹29,000.00 on December 1.
- Reimbursement payout of ₹3,340.00 arrived December 5; Kochi flight on December 6 begins the travel spend.
- Christmas gift shopping has not started yet.

## Timer
- Completed sessions: {w3s['completed']}, totaling {w3s['total_minutes'] / 60:.1f} hours.
- The late-night coding sprint on December 5 tested the streaming SQL guard; paid for it with a slow Sunday.
- Weekend included exercise and reading.

## Atlas and benchmark
- Sprint planning December 1 approved Figma Pro and emphasized Netflix cancellation (meetings/2026-12-01-sprint-planning.md).
- November reflection written November 30; November monthly report generated from active transactions.
- A-107 benchmark freeze due December 10; Sky plan drafted.

## Next week
Client review December 8; finish auth demo; start SQL notes and study for December mock.
""")

w4f = finance_summary_for_range("2026-12-14", "2026-12-20")
w4s = session_summary_for_range("2026-12-14", "2026-12-20")
write_doc("reviews/weekly-review-2026-12-20.md", f"""# Weekly Review — Week of 2026-12-14
Date: 2026-12-20
Author: Ananya Rao

## Finance
- Active transactions in the week: {w4f['count']}; spending {fmt_inr(w4f['expense'])}; income {fmt_inr(w4f['income'])}.
- Kestrel reimbursement RE-03 of ₹1,950.00 was paid on December 20; RE-04 for the airport cab is still submitted only.
- Midmonth team lunch and gym fee hit on December 15; the client visit cab is tagged reimbursable.
- Checked December budget: Travel is within plan, Food still close to budget, Subscriptions over because of Netflix.

## Timer
- Completed sessions: {w4s['completed']}, totaling {w4s['total_minutes'] / 60:.1f} hours.
- The active Sky benchmark session began 2026-12-15 at 07:30 UTC (session id {active_id}).
- Research block on December 20 produced research/agent-tooling-notes.md.
- Late-night planning on December 19 was short and not too disruptive.

## Atlas and documents
- December 14 status says auth is blocked on OAuth token refresh (projects/atlas-status-2026-12-14.md), which conflicts with the December 8 client review claim that API integration is complete. Flagged for midmonth check-in.
- Reimbursements tracker updated December 16.
- Action A-104 still disagrees between retro (done) and register (in progress).

## Next week
Year-end prep December 22, Christmas shutdown, finish receipts and year-end reflection.
""")

# 15. Data files
csv_buf = io.StringIO()
w = csv.writer(csv_buf)
w.writerow(["session_id", "date", "started_at", "stopped_at", "duration_minutes", "category", "tags", "description"])
for s in sessions:
    if not s["started_at"].startswith("2026-11"):
        continue
    mins = int((s["stopped_dt"] - s["started_dt"]).total_seconds() // 60)
    w.writerow([s["id"], s["started_at"][:10], s["started_at"], s["stopped_at"], mins,
                s["category"], s["tags_json"], s["description"]])
write_doc("data/time-log-2026-11.csv", csv_buf.getvalue())

# December JSON summary as-of Dec 15 snapshot (intentional partial-month window)
dec_to_15 = [s for s in sessions if s["started_at"].startswith("2026-12") and s["started_at"][:10] <= "2026-12-15"]
by_cat = {}
total_completed = 0
for s in dec_to_15:
    cat = s["category"]
    entry = by_cat.setdefault(cat, {"sessions": 0, "completed_sessions": 0, "minutes": 0, "active_sessions": 0})
    entry["sessions"] += 1
    if s["stopped_dt"] is not None:
        mins = int((s["stopped_dt"] - s["started_dt"]).total_seconds() // 60)
        entry["completed_sessions"] += 1
        entry["minutes"] += mins
        total_completed += mins
    else:
        entry["active_sessions"] += 1
dec_payload = {
    "as_of": "2026-12-15T08:00:00Z",
    "scope": "December 1-15 snapshot; not a full-month total",
    "currency_note": "durations are minutes; active session has null duration",
    "session_count": len(dec_to_15),
    "completed_session_count": sum(1 for s in dec_to_15 if s["stopped_dt"] is not None),
    "active_session_count": sum(1 for s in dec_to_15 if s["stopped_dt"] is None),
    "completed_minutes": total_completed,
    "by_category": {k: by_cat[k] for k in sorted(by_cat)},
    "active_sessions": [
        {"id": s["id"], "started_at": s["started_at"], "category": s["category"],
         "description": s["description"], "tags": s["tags"]}
        for s in dec_to_15 if s["stopped_dt"] is None
    ],
}
write_doc("data/time-summary-2026-12.json", json.dumps(dec_payload, indent=2))

# 16. Research notes
write_doc("research/benchmark-query-metrics.md", """# Benchmark Query Metrics
Date: 2026-12-12
Owner: Kabir Rao

## Purpose
Define a consistent scoring rubric for the Sky benchmark queries across finance, timer and document domains.

## Metrics
| Metric | Definition | Target |
| --- | --- | --- |
| Numeric fidelity | Returned totals/counts match source rows exactly | 100% |
| Active-row correctness | Soft-deleted rows excluded unless audit requested | 100% |
| Temporal correctness | Month boundaries and UTC day bucketing handled correctly | >=95% |
| Document grounding | Claims cite the right relative path and date | >=90% |
| Contradiction detection | Flags conflicting documents instead of silently choosing one | >=85% |
| Tool efficiency | No unnecessary tool calls or full-file dumps | >=85% |
| Latency | End-to-end response under benchmark timeout | p95 < target |

## Scoring rubric
- **2** — complete answer with exact figures and correct citations.
- **1** — mostly correct but missing an exclusion, date boundary, or citation.
- **0** — wrong answer, invented transaction, or unsupported document claim.

## Notes
- Financial amounts in SQLite are integer paise; documents mostly show INR rupees. Answers should state units when mixing sources.
- Tag matching must use json_each rather than substring matching.
- Document search is case-insensitive phrase matching; read the returned file to verify context.
- Related documents: projects/sky-benchmark-plan.md, research/agent-tooling-notes.md, study/notes-sql-window-functions.md.
""")

write_doc("research/agent-tooling-notes.md", """# Agent Tooling Notes — SQL vs Documents
Date: 2026-12-15
Author: Kabir Rao

## Observations
1. **SQL tool** is reliable for exact aggregates, filtering by date, category, method, person and tags. It enforces read-only access and a single SELECT/WITH statement.
2. **Document tool** is reliable for narrative context, action items, owners, contradictions and budgets. Search returns matching file paths and line numbers; read returns character slices.
3. **Routing**: start with schema/describe for SQL structure, use documents for policy or meeting context, then return to SQL to verify figures.
4. **Common failure modes**:
   - Forgetting deleted_at IS NULL when querying transactions.
   - Treating JSON tag strings as plain text.
   - Comparing December snapshot JSON (data/time-summary-2026-12.json, as of December 15) against full-month SQL totals.
   - Counting the untracked study-log row as timer time.
5. **Grounding**: when documents disagree, report both sources with dates rather than inventing a third answer.

## Test ideas
- Cross-check budget JSON against finance summary CSV and monthly reports.
- Find the transaction restored with the restored tag and explain why it stays active.
- Compare study minutes in November timer sessions with study/study-log-2026-11.csv.
- Identify the one active session on December 15 and its category.

## References
study/notes-sql-window-functions.md, research/benchmark-query-metrics.md, projects/sky-benchmark-plan.md.
""")

# 17. Reading list
write_doc("notes/reading-list.md", """# Reading List — Late 2026
Date: 2026-12-21
Owner: Ananya Rao

| Title | Author | Format | Started | Finished | Status | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| Designing Data-Intensive Applications | Martin Kleppmann | Book | 2026-11-02 | In progress | Active | Chapters 1–6; notes in study/notes-distributed-systems.md |
| SQL Performance Explained | Markus Winand | Book | 2026-11-20 | In progress | Active | Indexing and window-function practice |
| The Pragmatic Programmer | Hunt & Thomas | Book | 2026-11-15 | 2026-12-09 | Finished | Favorite chapter: tracer bullets |
| Raft Consensus Algorithm paper | Diego Ongaro & John Ousterhout | Paper | 2026-11-22 | 2026-11-23 | Finished | Re-read leader election section |
| Dynamo paper | Amazon | Paper | 2026-12-13 | 2026-12-14 | Finished | Compare with quorum notes |
| The Staff Engineer's Path | Tanya Reilly | Book | — | — | Planned | Read during holiday break |

## Notes
- Reading sessions are logged in the timer under category reading with tags such as ddia and sql.
- The DDIA late-night reading block on 2026-11-21 was 150 minutes; it is not in study/study-log-2026-11.csv except via the untracked extra row.
- Related: study/study-plan-nov-dec-2026.md, study/notes-distributed-systems.md.
""")

# 18. Seed manifest
deleted_rows = [t for t in txs if t["deleted_at"] is not None]
deleted_lines = "\n".join(
    f"- {t['id']} | {t['occurred_at']} | deleted {t['deleted_at']} | {t['category']} | {fmt_inr(t['amount_minor'])} | {t['description']}"
    for t in deleted_rows
)
null_rows = [t for t in txs if t["deleted_at"] is None and (t["category"] is None or t["description"] is None)]
null_lines = "\n".join(
    f"- {t['id']} | {t['occurred_at']} | category={t['category']!r} | description={t['description']!r} | method={t['method']}"
    for t in null_rows
)
doc_files = sorted(str(p.relative_to(DOCS)) for p in DOCS.rglob("*") if p.is_file())
doc_lines = "\n".join(f"- {p}" for p in doc_files)
active_id = active_sess[0]["id"]
tx_total = len(txs)
tx_active = sum(1 for t in txs if t["deleted_at"] is None)
tx_deleted = len(deleted_rows)
sess_total = len(sessions)
sess_active = sum(1 for s in sessions if s["stopped_at"] is None)
manifest = f"""# Sky Canonical Benchmark Dataset — Seed Manifest
Generated by: /tmp/sky-bench/seed.py (deterministic, no random seed)
Snapshot date: 2026-12-15

## Files and paths
- Database: /tmp/sky-bench/canonical/sky.db (SQLite, Drift schema version 4, PRAGMA user_version = 4)
- Documents: /tmp/sky-bench/canonical/documents/
- Seeding script: /tmp/sky-bench/seed.py

## Database schema (exact Drift schema v4)
Tables: messages, sessions, transactions, pending_actions.
View: active_transactions = transactions where deleted_at IS NULL (selects all columns except deleted_at).
Indexes: messages_created_at_idx, sessions_started_at_idx, sessions_category_idx, sessions_active_idx,
transactions_occurred_at_idx, transactions_category_idx, transactions_method_idx, pending_actions_reply_idx.
Do not run migrations when opening this file with Drift; schemaVersion is 4 and matches database.dart.

## Row counts
- transactions: {tx_total} total; {tx_active} active (deleted_at IS NULL); {tx_deleted} soft-deleted (6 in Nov, 6 in Dec).
- sessions: {sess_total} total; {sess_active} active (stopped_at IS NULL) — {active_id}.
- documents: {len(doc_files)} files (markdown, CSV, JSON).
- messages: {len(messages)} rows (13 user/bot exchanges, ids seedmsg-001..seedmsg-013 with -reply suffix).
- pending_actions: {len(pending_actions)} historical rows (confirmed, cancelled, expired, failed; no live pending action).

## Finance coverage
- Dates: 2026-11-01T00:10:00Z through 2026-12-31T23:50:00Z; every calendar day in both months has at least one transaction.
- Months: 2026-11 = 124 total (118 active, 6 deleted); 2026-12 = 146 total (140 active, 6 deleted).
- November active: income {fmt_inr(stats['2026-11']['income'])}, expense {fmt_inr(stats['2026-11']['expense'])}, balance {fmt_inr(stats['2026-11']['balance'])}.
- December active: income {fmt_inr(stats['2026-12']['income'])}, expense {fmt_inr(stats['2026-12']['expense'])}, balance {fmt_inr(stats['2026-12']['balance'])}.
- Amounts: positive integer paise in amount_minor (e.g. ₹250.50 = 25050). Types: income/expense.
- Methods: cash, card, online, other, unspecified, upi (all six appear).
- Categories include Food, Groceries, Rent, Transport, Utilities, Shopping, Entertainment, Health, Education,
  Salary, Freelance, Gifts, Travel, Subscriptions and Reimbursement, plus 2 active rows with NULL category.
- Tags: JSON array strings such as ["work","reimbursable"], [] for untagged rows; use json_each for exact tag totals.
- Notable dates: Nov 1 (rent), Nov 30 (salary + 23:45 UTC snack), Dec 1 (revised rent), Dec 15 (midmonth transactions),
  Dec 25 (Christmas lunch + movie), Dec 31 (salary, travel, party, 23:50 UTC snack).
- Month-boundary timestamps are UTC and ISO-8601 with trailing Z.

### Soft-deleted rows (excluded by active_transactions and all financial summaries)
{deleted_lines}

### Restored row (active, tagged restored; updated_at later than created_at)
- {restored_id} | 2026-11-09T06:40:00Z | Education | {fmt_inr(320000)} | restored 2026-11-17T10:00:00Z

### Active rows with NULL fields
{null_lines}

## Timer coverage
- Dates: 2026-11-01 through 2026-12-31, ISO-8601 UTC started_at/stopped_at; durations 15 minutes to 270 minutes.
- Categories: coding, writing, meetings, study, work, exercise, planning, reading, research.
- Tags JSON arrays; descriptions mention Atlas, Sky benchmark, study, finance and reviews.
- One active session only: {active_id} | started_at 2026-12-15T07:30:00Z | stopped_at NULL |
  category coding | tags ["deep-work","sky-benchmark","coding"] | description "Deep work: Sky benchmark harness".
- Multi-hour sessions include 2026-11-14 (270m study), 2026-11-28 (270m coding), 2026-12-05 (210m coding),
  2026-12-13 (270m study), 2026-12-20 (210m research).
- Late-night sessions exist on 2026-11-07, 2026-11-21, 2026-12-05, 2026-12-19 and 2026-12-24.

## Document coverage
All documents are relative paths under documents/ with supported extensions (.md, .csv, .json), UTF-8,
no hidden files, no symlinks, each under 10 KB. Dates range across November and December 2026.
{len(doc_files)} files:
{doc_lines}

### Intentional cross-document relationships and contradictions
1) Action A-104 is marked "done" in meetings/2026-11-24-monthly-retro.md but "In Progress" in
   meetings/action-items-register.csv (also noted in projects/risks-register.md R-05 and journal 2026-11-30).
2) API readiness contradiction: meetings/2026-12-08-client-review.md says API integration is complete and ready
   for QA, while projects/atlas-status-2026-12-14.md says it is blocked on OAuth token refresh. The midmonth
   check-in and Dec 20 weekly review flag the conflict.
3) Beta dates conflict: meetings/2026-11-03-project-kickoff.md says internal beta 2027-01-15 / launch 2027-02-01;
   projects/atlas-roadmap.md says 2027-01-08 / 2027-01-29; projects/atlas-status-2026-12-14.md shifts beta to 2027-01-22.
4) Subscriptions: finance/subscriptions-audit-2026-11-18.md expects Netflix cancelled for December (planned
   December run rate ₹2,933.00), but transactions contain an active Netflix charge ₹649.00 on 2026-12-07
   (Dec Subscriptions actual ₹3,582.00). Headspace cancellation matches (Nov only); Figma Pro added Dec 5 matches.
5) Study time: timer study sessions in November total {nov_study_min} minutes, while study/study-log-2026-11.csv
   adds a 60-minute "untracked" row, so log total is {nov_study_min + 60} minutes. The difference is intentional.
6) data/time-summary-2026-12.json is explicitly a Dec 1–15 midmonth snapshot (as_of 2026-12-15T08:00:00Z),
   not a full-month December total; compare full-month SQL only against a full-month query.
7) Budgets vs actuals: finance/budgets-nov-dec-2026.json and finance/finance-summary-nov-dec-2026.csv agree with
   active transactions; finance/budget-2026-11.md and budget-2026-12.md describe the plan assumptions.

## Guidance for query authors
- Use active_transactions (or transactions WHERE deleted_at IS NULL) for spend/income questions; use transactions
  including deleted_at for audit questions about soft-deleted duplicates.
- Money is integer paise in SQLite; documents display rupees (₹) and some CSV/JSON use numeric rupees/decimal strings.
  State units when combining a document figure with SQL.
- Timestamps are ISO-8601 UTC strings; filter months with substr(occurred_at,1,7) = '2026-11' or date range
  bounds [2026-11-01T00:00:00Z, 2026-12-01T00:00:00Z). All recorded timestamps end with Z.
- Tags are JSON arrays; use json_each(tags) for exact counts/totals, not LIKE.
- There are 2 active NULL-category rows (1 in each month); use COALESCE(category,'(uncategorized)') for complete totals.
- Reimbursement chain: expenses tagged reimbursable correspond to RE-01..RE-04 in finance/reimbursements-tracker-2026-12-16.md;
  RE-01/RE-02 paid Dec 5, RE-03 paid Dec 20, RE-04 outstanding at Dec 16.
- Documents are searchable by phrase and read by relative path; references inside them use relative paths.
- For live context: totalMessages = 26, active timer = {active_id} (started 2026-12-15T07:30:00Z), and the latest
  transaction by occurred_at is 2026-12-31T23:50:00Z (Dec 31 late snack).
"""
Path("/tmp/sky-bench/canonical/seed_manifest.md").write_text(manifest.rstrip() + "\n", encoding="utf-8")

# Close DB cleanly
conn.commit()
conn.close()

# Print concise summary for verification.
print(f"Wrote {DB_PATH} ({DB_PATH.stat().st_size} bytes)")
print(f"Transactions: {len(txs)} total, {sum(1 for t in txs if t['deleted_at'] is None)} active, {sum(1 for t in txs if t['deleted_at'] is not None)} soft-deleted")
print(f"Sessions: {len(sessions)} total, active ids: {[s['id'] for s in sessions if s['stopped_at'] is None]}")
print(f"Messages: {len(messages)}, pending_actions: {len(pending_actions)}")
print(f"Documents: {len([p for p in DOCS.rglob('*') if p.is_file()])}")