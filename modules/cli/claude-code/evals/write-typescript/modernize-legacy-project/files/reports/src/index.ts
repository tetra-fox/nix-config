import { OrderBook } from "orders";
import { render } from "report";

var path = process.argv[2];
if (!path) {
  console.error("usage: reports <orders.jsonl>");
  process.exit(2);
}

var book = new OrderBook(path);
book.load();
console.log(render(book.all()));
if (book.skipped > 0) {
  process.exitCode = 1;
}
