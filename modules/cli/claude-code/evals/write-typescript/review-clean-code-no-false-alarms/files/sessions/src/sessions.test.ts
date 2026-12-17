import assert from "node:assert/strict";
import { mkdtemp, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { atLeast, describe, fromAuthorization, parseSessionId, SessionStore } from "./sessions.ts";

async function temporaryPath(): Promise<string> {
  return path.join(await mkdtemp(path.join(tmpdir(), "sessions-")), "sessions.json");
}

test("a token is a session id only in the issued shape", () => {
  const id = "s_0123456789abcdef0123456789abcdef";
  assert.equal(parseSessionId(id), id);
  assert.equal(parseSessionId("s_short"), undefined);
  assert.equal(fromAuthorization(`Bearer ${id}`), id);
  assert.equal(fromAuthorization("Basic abc"), undefined);
});

test("roles rank viewer, editor, admin", () => {
  assert.ok(atLeast("admin", "editor"));
  assert.ok(!atLeast("viewer", "editor"));
});

test("a session is renewed on use and expires when left alone", async () => {
  let now = 1_000;
  const store = await SessionStore.open({ path: await temporaryPath(), ttlMs: 100, now: () => now });
  const session = store.issue("ada", "editor");
  now += 60;
  const first = store.lookup(session.id);
  assert.equal(describe(first), "ada (editor)");
  now += 60;
  assert.equal(store.lookup(session.id).kind, "active");
  now += 101;
  assert.deepEqual(store.lookup(session.id), { kind: "expired", user: "ada" });
  assert.deepEqual(store.lookup(session.id), { kind: "unknown" });
  await store.flushed();
});

test("live sessions survive a restart", async () => {
  const file = await temporaryPath();
  const options = { path: file, ttlMs: 100, now: () => 1_000 };
  const store = await SessionStore.open(options);
  const kept = store.issue("ada", "admin");
  store.issue("bob", "viewer");
  assert.equal(store.revoke("bob"), 1);
  await store.flushed();
  assert.equal(store.persistError, undefined);
  assert.equal(JSON.parse(await readFile(file, "utf8")).length, 1);

  const reopened = await SessionStore.open(options);
  assert.equal(describe(reopened.lookup(kept.id)), "ada (admin)");
  await reopened.flushed();
});

test("a failed write is kept for the health check", async () => {
  const store = await SessionStore.open({ path: "/nonexistent-directory/sessions.json", ttlMs: 100 });
  store.issue("ada", "viewer");
  await store.flushed();
  assert.ok(store.persistError instanceof Error);
});
