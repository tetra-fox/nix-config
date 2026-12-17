import assert from "node:assert/strict";
import { test } from "node:test";
import { Mirror, type Fetcher } from "./mirror.ts";

function origin(documents: Record<string, string>): { fetcher: Fetcher; asked: string[] } {
  const asked: string[] = [];
  const fetcher: Fetcher = async (url) => {
    asked.push(url);
    const body = documents[url];
    if (body === undefined) {
      throw new Error(`404 ${url}`);
    }
    return body;
  };
  return { fetcher, asked };
}

test("a url is fetched the first time only", async () => {
  const { fetcher, asked } = origin({ "/a": "alpha" });
  const mirror = new Mirror(fetcher);
  assert.equal(await mirror.load("/a"), "alpha");
  assert.equal(await mirror.load("/a"), "alpha");
  assert.deepEqual(asked, ["/a"]);
});

test("loadOr returns the copy when there is one", async () => {
  const mirror = new Mirror(origin({ "/a": "alpha" }).fetcher);
  assert.equal(await mirror.loadOr("/a", "none"), "alpha");
});

test("loadSite returns both documents", async () => {
  const mirror = new Mirror(origin({ "/s/index.json": "[]", "/s/manifest.json": "{}" }).fetcher);
  assert.deepEqual(await mirror.loadSite("/s"), { index: "[]", manifest: "{}" });
});

test("probe returns the body of a fast origin", async () => {
  const mirror = new Mirror(origin({ "/a": "alpha" }).fetcher);
  assert.equal(await mirror.probe("/a", 50), "alpha");
});

test("loadAll counts what it could fetch", async () => {
  const mirror = new Mirror(origin({ "/a": "alpha", "/b": "beta" }).fetcher);
  assert.equal(await mirror.loadAll(["/a", "/b", "/missing"]), 2);
});

test("journal lists the copies in the order given", async () => {
  const mirror = new Mirror(origin({ "/a": "alpha", "/b": "beta" }).fetcher);
  await mirror.loadAll(["/a", "/b"]);
  const lines: string[] = [];
  await mirror.journal(["/b", "/missing", "/a"], async (line) => {
    lines.push(line);
  });
  assert.deepEqual(lines, ["/b\t4", "/a\t5"]);
});
