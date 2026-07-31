// Plain JavaScript next to two TypeScript files, so the bundle is a mixed one.
// esbuild picks the loader from the extension, which is the thing being tested
// here — nothing about this function needs a build step of its own.

export function formatTime(date) {
  const hh = String(date.getHours()).padStart(2, "0")
  const mm = String(date.getMinutes()).padStart(2, "0")

  return hh + ":" + mm
}
