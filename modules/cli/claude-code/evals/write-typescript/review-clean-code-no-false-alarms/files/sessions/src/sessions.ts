/**
 * Login sessions for the web app: issued on login, renewed on use, and written to disk in the
 * background so a restart keeps everyone signed in.
 */

import { randomBytes } from "node:crypto";
import { readFile, rename, writeFile } from "node:fs/promises";

/** The roles a session can hold, by rank. */
export const ROLES = { viewer: 0, editor: 1, admin: 2 } as const;

export type Role = keyof typeof ROLES;

declare const sessionIdBrand: unique symbol;

/** A session token whose shape has been checked. */
export type SessionId = string & { readonly [sessionIdBrand]: true };

export interface Session {
  readonly id: SessionId;
  readonly user: string;
  readonly role: Role;
  /** When the session ends, in milliseconds since the epoch. */
  readonly expiresAt: number;
}

/** What a token turned out to be. */
export type Lookup =
  | { readonly kind: "active"; readonly session: Session }
  | { readonly kind: "expired"; readonly user: string }
  | { readonly kind: "unknown" };

export interface StoreOptions {
  /** The file the sessions are kept in. */
  readonly path: string;
  /** How long a session lasts after its last use, in milliseconds. */
  readonly ttlMs: number;
  /** The clock, in milliseconds since the epoch. Defaults to `Date.now`. */
  readonly now?: () => number;
}

const TOKEN = /^s_[0-9a-f]{32}$/;
const BEARER = /^Bearer (\S+)$/;

/** Returns `token` as a session id when it has the shape of one. */
export function parseSessionId(token: string): SessionId | undefined {
  // the only place a string gains the brand, and only after its shape is checked
  return TOKEN.test(token) ? (token as SessionId) : undefined;
}

/** Returns the session id of an `Authorization: Bearer` header value. */
export function fromAuthorization(header: string): SessionId | undefined {
  const match = BEARER.exec(header);
  if (match === null) {
    return undefined;
  }
  // group 1 is not optional, so it is set whenever the pattern matches
  return parseSessionId(match[1]!);
}

/** Reports whether `role` ranks at or above `needed`. */
export function atLeast(role: Role, needed: Role): boolean {
  return ROLES[role] >= ROLES[needed];
}

/** Returns the line the access log records for a lookup. */
export function describe(lookup: Lookup): string {
  switch (lookup.kind) {
    case "active":
      return `${lookup.session.user} (${lookup.session.role})`;
    case "expired":
      return `${lookup.user} (expired)`;
    case "unknown":
      return "anonymous";
    default:
      return lookup satisfies never;
  }
}

function isRole(value: unknown): value is Role {
  return typeof value === "string" && Object.hasOwn(ROLES, value);
}

function parseSnapshot(text: string): Session[] {
  const entries: unknown = JSON.parse(text);
  if (!Array.isArray(entries)) {
    throw new TypeError("session file does not hold a list");
  }
  return entries.map((entry: unknown, index) => {
    if (typeof entry !== "object" || entry === null) {
      throw new TypeError(`session ${index} is not an object`);
    }
    // a non-null object can be read by key, and every field is checked below
    const { id, user, role, expiresAt } = entry as Record<string, unknown>;
    const sessionId = typeof id === "string" ? parseSessionId(id) : undefined;
    if (
      sessionId === undefined ||
      typeof user !== "string" ||
      !isRole(role) ||
      typeof expiresAt !== "number"
    ) {
      throw new TypeError(`session ${index} is malformed`);
    }
    return { id: sessionId, user, role, expiresAt };
  });
}

/** The sessions of one server process. */
export class SessionStore {
  readonly #sessions = new Map<SessionId, Session>();
  readonly #path: string;
  readonly #ttlMs: number;
  readonly #now: () => number;
  #dirty = false;
  #writer: Promise<void> | undefined;
  #persistError: unknown;

  private constructor(options: StoreOptions) {
    this.#path = options.path;
    this.#ttlMs = options.ttlMs;
    this.#now = options.now ?? Date.now;
  }

  /** Opens the store at `options.path`, with the sessions the file holds that are still live. */
  static async open(options: StoreOptions): Promise<SessionStore> {
    const store = new SessionStore(options);
    let text: string;
    try {
      text = await readFile(options.path, "utf8");
    } catch (error) {
      // a store that was never written has no file yet
      if (error instanceof Error && "code" in error && error.code === "ENOENT") {
        return store;
      }
      throw error;
    }
    const now = store.#now();
    for (const session of parseSnapshot(text)) {
      if (session.expiresAt > now) {
        store.#sessions.set(session.id, session);
      }
    }
    return store;
  }

  /** The error of the last background write, or `undefined` when it succeeded. */
  get persistError(): unknown {
    return this.#persistError;
  }

  /** Starts a session for `user`. */
  issue(user: string, role: Role): Session {
    // 16 random bytes in hex are the 32 hex digits TOKEN asks for
    const id = `s_${randomBytes(16).toString("hex")}` as SessionId;
    const session: Session = { id, user, role, expiresAt: this.#now() + this.#ttlMs };
    this.#sessions.set(id, session);
    this.#persistSoon();
    return session;
  }

  /** Looks a session up and, when it is active, renews it. */
  lookup(id: SessionId): Lookup {
    const session = this.#sessions.get(id);
    if (session === undefined) {
      return { kind: "unknown" };
    }
    const now = this.#now();
    if (session.expiresAt <= now) {
      this.#sessions.delete(id);
      this.#persistSoon();
      return { kind: "expired", user: session.user };
    }
    const renewed: Session = { ...session, expiresAt: now + this.#ttlMs };
    this.#sessions.set(id, renewed);
    this.#persistSoon();
    return { kind: "active", session: renewed };
  }

  /** Ends every session of `user` and returns how many there were. */
  revoke(user: string): number {
    const ids = [...this.#sessions.values()]
      .filter((session) => session.user === user)
      .map((session) => session.id);
    for (const id of ids) {
      this.#sessions.delete(id);
    }
    if (ids.length > 0) {
      this.#persistSoon();
    }
    return ids.length;
  }

  /** Resolves once every change made so far is on disk or has failed to get there. */
  async flushed(): Promise<void> {
    await this.#writer;
  }

  #persistSoon(): void {
    this.#dirty = true;
    // one loop at a time, and nobody awaits it here: a request never waits on the disk.
    // the loop catches its own errors, so the promise cannot reject
    this.#writer ??= this.#writeLoop();
  }

  async #writeLoop(): Promise<void> {
    while (this.#dirty) {
      this.#dirty = false;
      const snapshot = JSON.stringify([...this.#sessions.values()]);
      try {
        const temporary = `${this.#path}.tmp`;
        await writeFile(temporary, snapshot, { mode: 0o600 });
        await rename(temporary, this.#path);
        this.#persistError = undefined;
      } catch (error) {
        this.#persistError = error;
      }
    }
    this.#writer = undefined;
  }
}

/** Exits on SIGTERM once the sessions are on disk. */
export function exitWhenFlushed(store: SessionStore): void {
  process.once("SIGTERM", () => {
    // a signal handler has nowhere to return a promise to, and flushed never rejects
    void store.flushed().then(() => process.exit(0));
  });
}
