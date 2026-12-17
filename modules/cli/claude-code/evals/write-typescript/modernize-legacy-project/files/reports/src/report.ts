import { Money, Order, Status } from "model";

export function totalsByRegion(orders: Order[]): Map<string, number> {
  var totals = new Map<string, number>();
  for (const order of orders) {
    if (order.status !== Status.Paid) continue;
    totals.set(order.region, (totals.get(order.region) || 0) + order.cents);
  }
  return totals;
}

/** The region with the highest paid total, or null when nothing is paid. */
export function topRegion(totals: Map<string, number>): string {
  var best: string = null;
  for (const [region, cents] of totals) {
    if (best === null || cents > totals.get(best)) {
      best = region;
    }
  }
  return best;
}

export function render(orders: Order[]): string {
  var totals = totalsByRegion(orders);
  var lines: string[] = [];
  for (const [region, cents] of totals) {
    lines.push(region + ": " + Money.format(cents));
  }
  var pending = orders.filter(function (order) {
    return order.status === Status.Pending;
  });
  lines.push("pending: " + pending.length);
  lines.push("top: " + topRegion(totals).toUpperCase());
  return lines.join("\n");
}
