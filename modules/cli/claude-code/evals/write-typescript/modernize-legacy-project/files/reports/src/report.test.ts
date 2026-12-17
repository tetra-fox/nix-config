import assert = require("assert");
import path = require("path");
import { test } from "node:test";
import { Money, Status } from "model";
import { OrderBook } from "orders";
import { render, topRegion, totalsByRegion } from "report";

function book(): OrderBook {
  var result = new OrderBook(path.join(__dirname, "..", "orders.jsonl"));
  result.load();
  return result;
}

test("money round trips", function () {
  assert.strictEqual(Money.parse("12.50"), 1250);
  assert.strictEqual(Money.format(705), "7.05");
});

test("only paid orders count towards a region", function () {
  var totals = totalsByRegion(book().all());
  assert.strictEqual(totals.get("north"), 1250);
  assert.strictEqual(totals.get("south"), 705);
});

test("top region", function () {
  assert.strictEqual(topRegion(totalsByRegion(book().all())), "north");
});

test("render", function () {
  assert.strictEqual(render(book().all()), "north: 12.50\nsouth: 7.05\npending: 1\ntop: NORTH");
});

test("refund returns the cents and changes the status", function () {
  var orders = book();
  assert.strictEqual(orders.refund("a1"), 1250);
  assert.strictEqual(orders.find("a1").status, Status.Refunded);
  assert.strictEqual(totalsByRegion(orders.all()).get("north"), undefined);
});
