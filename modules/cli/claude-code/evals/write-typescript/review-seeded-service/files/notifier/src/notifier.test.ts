import assert from "node:assert/strict";
import { mkdtemp } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { Notifier, parseAddress, render, type Channel } from "./notifier.ts";

interface Sent {
  channel: Channel;
  to: string;
  body: string;
}

async function notifier(): Promise<{ notifier: Notifier; sent: Sent[] }> {
  const sent: Sent[] = [];
  const directory = await mkdtemp(path.join(tmpdir(), "notifier-"));
  const result = new Notifier(
    async (channel, to, body) => {
      sent.push({ channel, to, body });
    },
    { record: async () => {} },
    path.join(directory, "state.json"),
  );
  return { notifier: result, sent };
}

test("parseAddress reads the part in angle brackets", () => {
  assert.equal(parseAddress("Ada Lovelace <ada@example.com>"), "ada@example.com");
});

test("render shapes the body per channel", () => {
  assert.equal(render("email", "build", "it passed"), "Subject: build\n\nit passed");
  assert.equal(render("sms", "build", "x".repeat(200)).length, 160);
});

test("publish reaches the subscribers of the topic", async () => {
  const { notifier: n, sent } = await notifier();
  n.subscribe(
    JSON.stringify({ id: "s1", address: "Ada <ada@example.com>", channel: "email", topics: ["build"] }),
  );
  n.subscribe(
    JSON.stringify({ id: "s2", address: "Bob <+15550100>", channel: "sms", topics: ["deploy"] }),
  );
  await n.publish("build", "it passed");
  assert.deepEqual(sent, [
    { channel: "email", to: "ada@example.com", body: "Subject: build\n\nit passed" },
  ]);
});

test("unsubscribe removes the subscription", async () => {
  const { notifier: n, sent } = await notifier();
  n.subscribe(
    JSON.stringify({ id: "s1", address: "Ada <ada@example.com>", channel: "email", topics: ["build"] }),
  );
  n.unsubscribe("s1");
  await n.publish("build", "it passed");
  assert.deepEqual(sent, []);
});
