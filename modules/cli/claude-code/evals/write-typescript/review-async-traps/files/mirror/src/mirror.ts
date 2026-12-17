/** Keeps local copies of remote documents for the build, so a slow origin is asked once. */

/** Fetches the body of a url. Rejects on any failure and stops early when `signal` aborts. */
export type Fetcher = (url: string, signal?: AbortSignal) => Promise<string>;

export interface Site {
  readonly index: string;
  readonly manifest: string;
}

export class Mirror {
  readonly #fetch: Fetcher;
  readonly #copies = new Map<string, string>();

  constructor(fetcher: Fetcher) {
    this.#fetch = fetcher;
  }

  /**
   * Returns the copy of `url`, fetching it the first time. A url is fetched once, however many
   * callers ask for it.
   */
  async load(url: string): Promise<string> {
    const copy = this.#copies.get(url);
    if (copy !== undefined) {
      return copy;
    }
    const body = await this.#fetch(url);
    this.#copies.set(url, body);
    return body;
  }

  /** Returns the copy of `url`, or `fallback` when it cannot be fetched. */
  async loadOr(url: string, fallback: string): Promise<string> {
    try {
      return this.load(url);
    } catch {
      // the origin is down or the document is gone, and the caller has a default
      return fallback;
    }
  }

  /** Loads the two documents every site has, both at once. */
  async loadSite(base: string): Promise<Site> {
    const index = this.load(`${base}/index.json`);
    const manifest = this.load(`${base}/manifest.json`);
    return { index: await index, manifest: await manifest };
  }

  /** Fetches `url` without keeping it, cancelling the request after `ms` milliseconds. */
  async probe(url: string, ms: number): Promise<string> {
    const timeout = new Promise<never>((_resolve, reject) => {
      setTimeout(() => {
        reject(new Error(`${url} timed out after ${ms} ms`));
      }, ms);
    });
    return await Promise.race([this.#fetch(url), timeout]);
  }

  /** Loads every url and returns how many could be fetched. */
  async loadAll(urls: readonly string[]): Promise<number> {
    const results = await Promise.allSettled(urls.map((url) => this.load(url)));
    return results.filter((result) => result.status === "fulfilled").length;
  }

  /** Appends one line per copied url to the build journal, in the order given. */
  async journal(urls: readonly string[], append: (line: string) => Promise<void>): Promise<void> {
    for (const url of urls) {
      const copy = this.#copies.get(url);
      if (copy === undefined) {
        continue;
      }
      // the journal is read back in order, so each append finishes before the next starts
      await append(`${url}\t${copy.length}`);
    }
  }
}
