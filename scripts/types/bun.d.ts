// The Bun APIs the scripts use, so `tsc` runs with no packages installed.
// Add a line here when a script needs another Bun API.

interface ImportMeta {
  /** Folder of this file. */
  readonly dir: string;
  /** True when this file is the entry point (`bun file.ts`). */
  readonly main: boolean;
}

declare const Bun: {
  readonly argv: string[];
  readonly env: Record<string, string | undefined>;
  file(path: string): { text(): Promise<string>; exists(): Promise<boolean> };
  /** Creates missing parent folders. */
  write(path: string, data: string): Promise<number>;
  which(cmd: string): string | null;
  spawnSync(
    cmd: string[],
    options?: { cwd?: string; stdin?: Blob },
  ): { exitCode: number; stdout: Uint8Array; stderr: Uint8Array };
};

declare const process: { exitCode: number | undefined };

declare module "bun:test" {
  interface Matchers {
    readonly not: Matchers;
    toBe(expected: unknown): void;
    toEqual(expected: unknown): void;
    toContain(expected: unknown): void;
    toBeNull(): void;
    toHaveLength(length: number): void;
    toThrow(expected?: string | RegExp | (abstract new (...args: never[]) => unknown)): void;
  }
  export function expect(actual: unknown): Matchers;
  export function describe(name: string, fn: () => void): void;
  export function test(name: string, fn: () => void | Promise<void>): void;
  export function beforeAll(fn: () => void | Promise<void>): void;
}
