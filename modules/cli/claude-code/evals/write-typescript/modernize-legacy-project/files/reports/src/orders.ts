import "polyfill";
import fs = require("fs");
import { Money, Order, Status } from "model";

function parseLine(line): Order {
  var raw = JSON.parse(line);
  return {
    id: raw.id,
    region: raw.region,
    cents: Money.parse(raw.amount),
    status: Status[raw.status as string],
    note: raw.note,
  };
}

/** The orders of one file, one JSON object per line. */
export class OrderBook {
  private orders: Order[];
  private byId: Map<string, Order>;
  skipped: number;

  constructor(private readonly path: string) {}

  load() {
    this.orders = [];
    this.byId = new Map();
    this.skipped = 0;
    var lines = fs.readFileSync(this.path, "utf8").split("\n");
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].trim() === "") continue;
      try {
        var order = parseLine(lines[i]);
        this.orders.push(order);
        this.byId.set(order.id, order);
      } catch (e) {
        this.skipped++;
        console.error("line " + (i + 1) + " skipped: " + e.message);
      }
    }
  }

  all(): Order[] {
    return this.orders;
  }

  find(id) {
    return this.byId.get(id);
  }

  /** Marks an order as refunded and returns the cents to give back. */
  refund(id: string): number {
    var order = this.find(id);
    order.status = Status.Refunded;
    return order.cents;
  }
}
