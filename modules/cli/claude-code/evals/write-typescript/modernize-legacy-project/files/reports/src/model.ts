export enum Status {
  Paid,
  Refunded,
  Pending,
}

export interface Order {
  id: string;
  region: string;
  cents: number;
  status: Status;
  note?: string;
}

export module Money {
  /** Formats a number of cents as dollars, "12.50". */
  export function format(cents: number): string {
    var dollars = Math.floor(cents / 100);
    var rest = String(cents % 100);
    return dollars + "." + (rest.length < 2 ? "0" + rest : rest);
  }

  /** Reads a dollar amount like "12.50" as a number of cents. */
  export function parse(text): number {
    var cents = Math.round(parseFloat(text) * 100);
    if (!Number.isInteger(cents)) {
      throw new Error("not an amount: " + text);
    }
    return cents;
  }
}
