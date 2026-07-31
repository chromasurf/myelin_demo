// Imported by branding.ts — its only job is to prove `--bundle` actually
// bundles: if esbuild were not running, this file would never reach the device
// and the script would throw on `createBadge`.

export interface BadgeOptions {
  label: string
  corner: string
}

export interface Badge {
  root: HTMLElement
  label: HTMLElement
  clock: HTMLElement
}

// Every utility carries the prefix Tailwind was configured with. Unprefixed
// `fixed` or `px-3` would collide in both directions with whatever the visited
// page defines — which is the entire reason a script's CSS needs one.
const CORNERS: Record<string, string> = {
  "bottom-right": "myelin:bottom-3 myelin:right-3",
  "bottom-left": "myelin:bottom-3 myelin:left-3",
  "top-right": "myelin:top-3 myelin:right-3",
  "top-left": "myelin:top-3 myelin:left-3"
}

const BASE =
  "myelin:fixed myelin:z-2147483000 myelin:flex myelin:items-center myelin:gap-2 " +
  "myelin:rounded-lg myelin:bg-black/70 myelin:px-3 myelin:py-1.5 " +
  "myelin:font-mono myelin:text-xs myelin:text-white myelin:shadow-lg " +
  "myelin:pointer-events-none myelin:select-none"

export function createBadge(options: BadgeOptions): Badge {
  const root = document.createElement("div")
  root.className = BASE + " " + (CORNERS[options.corner] ?? CORNERS["bottom-right"])

  // A class of our own alongside the utilities, so the element is findable from
  // the inspector and from a test without depending on any utility staying put.
  root.classList.add("myelin-branding")

  const label = document.createElement("span")
  label.textContent = options.label

  const clock = document.createElement("span")
  clock.className = "myelin:opacity-60"

  root.append(label, clock)

  return { root, label, clock }
}
