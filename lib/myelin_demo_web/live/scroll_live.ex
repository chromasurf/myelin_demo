defmodule MyelinDemoWeb.ScrollLive do
  @moduledoc """
  A long page to feel the touch physics on.

  The harness itself never scrolls — its lanes do — so everything touch-feel
  claims about the *document* can only be felt somewhere the document actually
  moves: rubber band at both ends, pull-to-refresh, the top-edge tap. The two
  boxes at the top are inner scrollers, for the container-level rubber band —
  watch their frames stay put while the content inside them travels. Numbered
  blocks rather than prose, so a flick's distance is legible.

  What to check while the branding badge is on: it must *not* move with the
  bounce. Neither must a status bar. The only thing that rides the sheet is the
  refresh ring, and it comes down under its own steam.
  """
  use Phoenix.LiveView

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto max-w-2xl space-y-6 p-4 pb-24">
      <header class="flex items-baseline justify-between pt-2">
        <h1 class="text-base font-semibold">scroll playground</h1>
        <a href="/" class="inline-flex min-h-11 items-center text-sm text-fg underline underline-offset-2">
          back to the harness
        </a>
      </header>

      <p class="text-sm text-fg-muted">
        This page is here to be flung. The document scrolls a long way down;
        the two boxes below scroll on their own and should feel like little
        pages of their own.
      </p>

      <div class="grid grid-cols-2 gap-3">
        <section
          :for={{title, tint} <- [{"inner scroller a", "bg-bg-raised"}, {"inner scroller b", "bg-bg-sunken"}]}
          class="rounded-card border border-border"
        >
          <h2 class="border-b border-border px-3 py-2 text-xs font-semibold text-fg-muted">
            {title}
          </h2>
          <div class={["h-64 overflow-y-auto p-2", tint]}>
            <div
              :for={n <- 1..40}
              class="mb-2 rounded-control border border-border bg-bg px-3 py-2 font-mono text-sm"
            >
              item {n}
            </div>
          </div>
        </section>
      </div>

      <div
        :for={n <- 1..60}
        class="flex min-h-20 items-center justify-between rounded-card border border-border bg-bg-raised px-4"
      >
        <span class="font-mono text-2xl text-fg-muted">{n}</span>
        <span class="text-xs text-fg-subtle">of 60</span>
      </div>

      <p class="pt-4 text-center text-sm text-fg-muted">
        The end. Fling upward to feel the bottom rubber band.
      </p>
    </div>
    """
  end
end
