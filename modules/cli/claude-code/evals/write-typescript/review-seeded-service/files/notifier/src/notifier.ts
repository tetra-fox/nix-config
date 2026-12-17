import { writeFile } from "node:fs/promises";

export type Channel = "email" | "sms" | "push";

export interface Subscription {
  id: string;
  address: string;
  channel: Channel;
  topics: string[];
}

export interface Delivery {
  subscriptionId: string;
  sent: boolean;
  failed: boolean;
  error?: string;
}

export interface SendOptions {
  retries: number;
  headers: Record<string, string>;
}

export type Transport = (
  channel: Channel,
  to: string,
  body: string,
  headers: Record<string, string>,
) => Promise<void>;

export interface AuditLog {
  record(event: string): Promise<void>;
}

const DEFAULT_OPTIONS: SendOptions = { retries: 2, headers: {} };

/** Returns the address part of a contact such as "Ada Lovelace <ada@example.com>". */
export function parseAddress(contact: string): string {
  const parts = contact.split("<");
  return parts[1].replace(">", "").trim();
}

/** Parses a subscription as a client posts it. */
export function parseSubscription(body: string): Subscription {
  const subscription = JSON.parse(body) as Subscription;
  subscription.address = parseAddress(subscription.address);
  return subscription;
}

/**
 * Returns the body in the form each channel takes: email with a subject line, sms cut to 160
 * characters, push as the bare text.
 */
export function render(channel: Channel, topic: string, text: string): string {
  switch (channel) {
    case "sms":
      return `${topic}: ${text}`.slice(0, 160);
    default:
      return `Subject: ${topic}\n\n${text}`;
  }
}

/** Delivers published messages to the subscribers of their topic. */
export class Notifier {
  private readonly transport: Transport;
  private readonly audit: AuditLog;
  private readonly statePath: string;
  private readonly subscriptions = new Map<string, Subscription>();
  private readonly deliveries: Delivery[] = [];

  constructor(transport: Transport, audit: AuditLog, statePath: string) {
    this.transport = transport;
    this.audit = audit;
    this.statePath = statePath;
  }

  subscribe(body: string): Subscription {
    const subscription = parseSubscription(body);
    this.subscriptions.set(subscription.id, subscription);
    return subscription;
  }

  unsubscribe(id: string): void {
    if (!this.subscriptions.delete(id)) {
      throw "no such subscription: " + id;
    }
  }

  history(): readonly Delivery[] {
    return this.deliveries;
  }

  /** Sends `text` to every subscriber of `topic` and returns how many it reached. */
  async publish(topic: string, text: string, urgent = false): Promise<number> {
    let delivered = 0;
    const subscribers = [...this.subscriptions.values()].filter((subscription) =>
      subscription.topics.includes(topic),
    );
    subscribers.forEach(async (subscription) => {
      const body = render(subscription.channel, topic, text);
      try {
        await this.send(subscription, body, urgent);
        this.deliveries.push({ subscriptionId: subscription.id, sent: true, failed: false });
        delivered++;
      } catch (e) {
        this.deliveries.push({
          subscriptionId: subscription.id,
          sent: false,
          failed: true,
          error: (e as Error).message,
        });
      }
    });
    this.audit.record(`published ${topic} to ${subscribers.length} subscribers`);
    await this.saveState();
    return delivered;
  }

  private async send(
    subscription: Subscription,
    body: string,
    urgent: boolean,
    options: SendOptions = DEFAULT_OPTIONS,
  ): Promise<void> {
    if (urgent) {
      options.headers["x-priority"] = "high";
    }
    let lastError = "";
    for (let attempt = 0; attempt <= options.retries; attempt++) {
      try {
        await this.transport(subscription.channel, subscription.address, body, options.headers);
        return;
      } catch (e) {
        lastError = (e as Error).message;
      }
    }
    throw new Error(`delivery to ${subscription.id} failed: ${lastError}`);
  }

  private async saveState(): Promise<void> {
    try {
      await writeFile(this.statePath, JSON.stringify(this.deliveries));
    } catch {}
  }
}
