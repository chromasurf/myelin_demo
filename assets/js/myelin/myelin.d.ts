// The `ctx` surface a myelin script is called with, copied verbatim from
// myelin's README (the "Building scripts with the asset pipeline" section).
//
// esbuild strips types without checking them, so the firmware build never needs
// `tsc`. Running `npx tsc --noEmit` over assets/js/myelin is therefore an
// optional, separate step — and the only thing that actually verifies this
// declaration matches c_src/prelude.js.
declare const ctx: {
  config<T>(name: string, fallback: T): T
  on(name: string, handler: (event: CustomEvent) => void): void
  emit(name: string, detail?: unknown): boolean
  css: string
}
