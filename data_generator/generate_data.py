"""
Generate realistic sample data for a multi-warehouse inventory business.

The script simulates day-by-day operations so the numbers hang together:
customers place orders, stock is allocated and shipped, inventory drops,
purchase orders go out when stock falls below the reorder point, and
suppliers deliver after a lead time (sometimes short-shipped or late).

It also injects a few deliberate data-quality problems, the kind that real
warehouse exports have, so the dbt tests have something real to catch:
  * exact duplicate order lines (a re-sent export)
  * SKU codes with stray spaces and lower-case letters
  * shipments with a missing carrier
  * order lines with a quantity of 0

Output: one CSV per source table in data/raw/.

Usage:
    python data_generator/generate_data.py --days 180 --seed 42
"""

from __future__ import annotations

import argparse
import csv
import random
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path

OUT_DIR = Path(__file__).resolve().parent.parent / "data" / "raw"

WAREHOUSES = [
    # code, name, city, state
    ("WH-DAL", "Dallas Fulfillment Center", "Dallas", "TX"),
    ("WH-ATL", "Atlanta Fulfillment Center", "Atlanta", "GA"),
    ("WH-PHX", "Phoenix Fulfillment Center", "Phoenix", "AZ"),
]

CATEGORIES = {
    # category: (min cost, max cost, typical markup)
    "Electronics": (15, 180, 1.45),
    "Home & Kitchen": (4, 60, 1.80),
    "Sports & Outdoors": (6, 90, 1.70),
    "Health & Beauty": (2, 35, 2.10),
    "Office Supplies": (1, 25, 1.90),
    "Toys & Games": (5, 50, 1.85),
    "Pet Supplies": (3, 45, 1.75),
}

CARRIERS = ["UPS", "FedEx", "USPS", "OnTrac"]
CARRIER_TRANSIT_DAYS = {"UPS": (2, 5), "FedEx": (1, 4), "USPS": (2, 7), "OnTrac": (1, 3)}
ADJUSTMENT_REASONS = ["damaged", "cycle_count", "expired", "found"]


@dataclass
class Product:
    sku: str
    name: str
    category: str
    supplier_id: str
    unit_cost: float
    unit_price: float
    popularity: float          # relative chance of appearing on an order
    reorder_point: int
    order_up_to: int
    is_active: bool


def money(x: float) -> float:
    return round(x, 2)


def write_csv(name: str, header: list[str], rows: list[list]) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / f"{name}.csv"
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"  {name:<22} {len(rows):>7,} rows")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--start", default="2026-06-01", help="first day of history (YYYY-MM-DD)")
    parser.add_argument("--days", type=int, default=180, help="number of days to simulate")
    parser.add_argument("--products", type=int, default=200, help="number of SKUs")
    parser.add_argument("--orders-per-day", type=int, default=40, help="average orders per warehouse per day")
    parser.add_argument("--seed", type=int, default=42, help="random seed, for repeatable data")
    args = parser.parse_args()

    rng = random.Random(args.seed)
    start = date.fromisoformat(args.start)
    days = [start + timedelta(days=i) for i in range(args.days)]

    print(f"Simulating {args.days} days from {start} with seed {args.seed}...")

    # ── Suppliers ────────────────────────────────────────────────────────────
    suppliers = []
    for i in range(1, 13):
        lead = rng.randint(4, 14)
        suppliers.append({
            "supplier_id": f"SUP-{i:03d}",
            "name": f"Supplier {chr(64 + i)} Trading Co.",
            "country": rng.choice(["USA", "USA", "USA", "Mexico", "China", "Vietnam", "India"]),
            "lead_time_days": lead,
            "on_time_rate": rng.uniform(0.70, 0.98),   # hidden: used to make some deliveries late
        })

    # ── Products ─────────────────────────────────────────────────────────────
    products: list[Product] = []
    for i in range(1, args.products + 1):
        cat = rng.choice(list(CATEGORIES))
        lo, hi, markup = CATEGORIES[cat]
        cost = money(rng.uniform(lo, hi))
        price = money(cost * rng.uniform(markup * 0.85, markup * 1.15))
        popularity = rng.paretovariate(1.6)        # a few best-sellers, a long tail
        # Some SKUs are planned too tightly on purpose, so stockouts happen.
        tight = rng.random() < 0.25
        rop = max(5, int(popularity * (6 if tight else 14)))
        products.append(Product(
            sku=f"SKU-{i:04d}",
            name=f"{cat.split(' ')[0]} item {i:04d}",
            category=cat,
            supplier_id=rng.choice(suppliers)["supplier_id"],
            unit_cost=cost,
            unit_price=price,
            popularity=popularity,
            reorder_point=rop,
            order_up_to=rop * 3,
            is_active=rng.random() > 0.03,
        ))
    sup_by_id = {s["supplier_id"]: s for s in suppliers}
    active = [p for p in products if p.is_active]
    weights = [p.popularity for p in active]

    # ── State ────────────────────────────────────────────────────────────────
    on_hand = {(w[0], p.sku): p.order_up_to for w in WAREHOUSES for p in products}
    on_order = {(w[0], p.sku): 0 for w in WAREHOUSES for p in products}
    pending_receipts: dict[date, list[dict]] = {}

    orders, order_lines, shipments = [], [], []
    pos, po_lines, receipts, movements = [], [], [], []
    order_n = po_n = receipt_n = ship_n = move_n = 0
    customer_ids = [f"CUST-{i:05d}" for i in range(1, 4001)]

    def add_movement(d: date, wh: str, sku: str, qty: int, mtype: str, ref: str, reason: str = "") -> None:
        nonlocal move_n
        move_n += 1
        movements.append([f"MV-{move_n:07d}", d.isoformat(), wh, sku, qty, mtype, ref, reason])

    # Opening balances
    for (wh, sku), qty in on_hand.items():
        add_movement(start - timedelta(days=1), wh, sku, qty, "opening_balance", "OPENING")

    for d in days:
        weekday_factor = [1.05, 1.0, 0.98, 1.0, 1.1, 0.85, 0.75][d.weekday()]
        # gentle ramp into the holiday season
        season_factor = 1.0 + 0.6 * max(0.0, (d - date(d.year, 10, 15)).days) / 45

        # 1) Receive purchase orders due today
        for rec in pending_receipts.pop(d, []):
            receipt_n += 1
            rid = f"RCV-{receipt_n:06d}"
            key = (rec["wh"], rec["sku"])
            on_hand[key] += rec["qty_received"]
            on_order[key] -= rec["qty_ordered"]
            receipts.append([rid, rec["po_id"], rec["sku"], d.isoformat(), rec["qty_received"]])
            add_movement(d, rec["wh"], rec["sku"], rec["qty_received"], "receipt", rid)

        for wh, *_ in WAREHOUSES:
            # 2) Customer orders
            n_orders = max(0, int(rng.gauss(args.orders_per_day * weekday_factor * season_factor, 6)))
            for _ in range(n_orders):
                order_n += 1
                oid = f"SO-{order_n:07d}"
                placed = datetime.combine(d, datetime.min.time()) + timedelta(minutes=rng.randint(0, 1439))
                channel = rng.choices(["web", "marketplace", "wholesale"], [0.6, 0.3, 0.1])[0]
                orders.append([oid, rng.choice(customer_ids), wh, placed.isoformat(sep=" "), channel])

                n_lines = rng.choices([1, 2, 3, 4], [0.55, 0.25, 0.13, 0.07])[0]
                chosen = {p.sku: p for p in rng.choices(active, weights, k=n_lines)}.values()
                shipped_any = False
                for ln, p in enumerate(chosen, start=1):
                    qty = rng.choices([1, 2, 3, 5, 10], [0.6, 0.2, 0.1, 0.06, 0.04])[0]
                    if channel == "wholesale":
                        qty *= rng.randint(3, 8)
                    key = (wh, p.sku)
                    shipped = min(qty, on_hand[key])
                    on_hand[key] -= shipped
                    if shipped:
                        shipped_any = True
                        add_movement(d, wh, p.sku, -shipped, "shipment", oid)
                    sku_raw = p.sku
                    if rng.random() < 0.01:                     # messy export: spaces / lower case
                        sku_raw = f" {p.sku.lower()} "
                    qty_raw = 0 if rng.random() < 0.002 else qty  # bad rows with 0 quantity
                    row = [oid, ln, sku_raw, qty_raw, shipped if qty_raw else 0, p.unit_price]
                    order_lines.append(row)
                    if rng.random() < 0.005:                    # duplicate export rows
                        order_lines.append(list(row))

                # 3) Shipment for the order (one per order, if anything shipped)
                if shipped_any:
                    ship_n += 1
                    carrier = rng.choices(CARRIERS, [0.4, 0.3, 0.2, 0.1])[0]
                    ship_date = d + timedelta(days=rng.choices([0, 1, 2, 3], [0.55, 0.3, 0.1, 0.05])[0])
                    lo, hi = CARRIER_TRANSIT_DAYS[carrier]
                    promised = ship_date + timedelta(days=hi)
                    delivered = ship_date + timedelta(days=rng.randint(lo, hi + 2))
                    last_day = days[-1]
                    delivered_s = delivered.isoformat() if delivered <= last_day else ""   # still in transit
                    carrier_s = "" if rng.random() < 0.01 else carrier                      # missing carrier
                    shipments.append([f"SHP-{ship_n:07d}", oid, carrier_s, ship_date.isoformat(),
                                      promised.isoformat(), delivered_s])

            # 4) Inventory adjustments (damage, cycle counts)
            for _ in range(rng.randint(0, 3)):
                p = rng.choice(products)
                key = (wh, p.sku)
                reason = rng.choice(ADJUSTMENT_REASONS)
                delta = rng.randint(1, 4) if reason == "found" else -min(on_hand[key], rng.randint(1, 4))
                if delta:
                    on_hand[key] += delta
                    add_movement(d, wh, p.sku, delta, "adjustment", f"ADJ-{d:%Y%m%d}-{wh}", reason)

            # 5) Replenishment: reorder when on-hand + on-order falls to the reorder point
            due_lines: dict[str, list[tuple[Product, int]]] = {}
            for p in products:
                if not p.is_active:
                    continue
                key = (wh, p.sku)
                position = on_hand[key] + on_order[key]
                if position <= p.reorder_point:
                    qty = p.order_up_to - position
                    due_lines.setdefault(p.supplier_id, []).append((p, qty))
            for sup_id, lines in due_lines.items():
                sup = sup_by_id[sup_id]
                po_n += 1
                po_id = f"PO-{po_n:06d}"
                expected = d + timedelta(days=sup["lead_time_days"])
                late = rng.random() > sup["on_time_rate"]
                arrival = expected + timedelta(days=rng.randint(1, 6) if late else rng.randint(-1, 0))
                pos.append([po_id, sup_id, wh, d.isoformat(), expected.isoformat()])
                for ln, (p, qty) in enumerate(lines, start=1):
                    on_order[(wh, p.sku)] += qty
                    received = qty if rng.random() > 0.08 else int(qty * rng.uniform(0.7, 0.95))
                    po_lines.append([po_id, ln, p.sku, qty, p.unit_cost])
                    pending_receipts.setdefault(arrival, []).append(
                        {"po_id": po_id, "wh": wh, "sku": p.sku, "qty_ordered": qty, "qty_received": received})

    # ── Write files ──────────────────────────────────────────────────────────
    print("Writing CSV files to data/raw/:")
    write_csv("warehouses", ["warehouse_code", "warehouse_name", "city", "state"], [list(w) for w in WAREHOUSES])
    write_csv("suppliers", ["supplier_id", "supplier_name", "country", "lead_time_days"],
              [[s["supplier_id"], s["name"], s["country"], s["lead_time_days"]] for s in suppliers])
    write_csv("products", ["sku", "product_name", "category", "supplier_id", "unit_cost", "unit_price",
                           "reorder_point", "order_up_to_level", "is_active"],
              [[p.sku, p.name, p.category, p.supplier_id, p.unit_cost, p.unit_price,
                p.reorder_point, p.order_up_to, str(p.is_active).lower()] for p in products])
    write_csv("sales_orders", ["order_id", "customer_id", "warehouse_code", "order_ts", "channel"], orders)
    write_csv("sales_order_lines", ["order_id", "line_number", "sku", "qty_ordered", "qty_shipped", "unit_price"],
              order_lines)
    write_csv("shipments", ["shipment_id", "order_id", "carrier", "ship_date", "promised_date", "delivered_date"],
              shipments)
    write_csv("purchase_orders", ["po_id", "supplier_id", "warehouse_code", "order_date", "expected_date"], pos)
    write_csv("purchase_order_lines", ["po_id", "line_number", "sku", "qty_ordered", "unit_cost"], po_lines)
    write_csv("po_receipts", ["receipt_id", "po_id", "sku", "received_date", "qty_received"], receipts)
    write_csv("inventory_movements", ["movement_id", "movement_date", "warehouse_code", "sku", "quantity",
                                      "movement_type", "reference_id", "reason"], movements)
    print("Done.")


if __name__ == "__main__":
    main()
