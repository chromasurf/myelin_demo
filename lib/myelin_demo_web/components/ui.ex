defmodule MyelinDemoWeb.UI do
  @moduledoc """
  The subset of the Chromasurf UI kit this firmware uses, scaled for touch.

  Taken from `chromasurf/design` (`chromasurf_ui/lib/chromasurf_ui_web/components/ui.ex`),
  which is where the design lives — token names, variants and markup are
  unchanged so a component copied back stays recognisable.

  What is different, and only this: **hit targets**. The design system is built
  for a desk — buttons `h-7` (28 px), inputs `h-8`, checkboxes 14 px. This runs on
  a 1280x800 panel that is touched, so the interactive sizes are raised to 44 px
  and the script row, the most-tapped element on the page, to 56 px. Type scale,
  palette, radii and the caps labels are untouched: an 11 px caps label is a mark,
  not a target.

  The second consequence of touch: `hover:` never carries a state on its own.
  A finger leaves no cursor behind, and on a touchscreen a `:hover` style sticks
  after the tap — so anything that means something is also in the border or the
  fill.
  """
  use Phoenix.Component
  use PhxIcons

  ## ─── Buttons ──────────────────────────────────────────────────────────

  @doc """
  Renders a button.

  Variants as in the design system: `:primary`, `:secondary`, `:ghost`,
  `:danger`, `:cta`, `:cta_solid`. The accent is a signal, not a default — at
  most one `:cta_solid` per view.

  Sizes: `:xs`, `:sm`, `:md` are the originals; `:touch` (44 px) is the one to
  use here.
  """
  attr :type, :string, default: "button"

  attr :variant, :atom,
    default: :secondary,
    values: [:primary, :secondary, :ghost, :danger, :cta, :cta_solid]

  attr :size, :atom, default: :touch, values: [:xs, :sm, :md, :touch]
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form name value href)
  slot :inner_block, required: true

  def button(assigns) do
    ~H"""
    <button
      type={@type}
      class={[
        "inline-flex items-center justify-center gap-2 font-medium border transition",
        "focus:outline-none focus-visible:ring-2 focus-visible:ring-accent focus-visible:ring-offset-1 focus-visible:ring-offset-bg",
        "active:translate-y-px disabled:opacity-40 disabled:cursor-not-allowed",
        button_size(@size),
        button_variant(@variant),
        @class
      ]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp button_size(:xs), do: "h-6 px-2 text-xs rounded-[3px]"
  defp button_size(:sm), do: "h-7 px-2.5 text-sm rounded-[4px]"
  defp button_size(:md), do: "h-9 px-3 text-sm rounded-[5px]"
  defp button_size(:touch), do: "h-11 px-4 text-sm rounded-control"

  defp button_variant(:primary),
    do: "bg-fg text-fg-inverse border-fg active:bg-gray-700"

  defp button_variant(:secondary),
    do: "bg-bg-raised text-fg border-border active:bg-bg-sunken"

  defp button_variant(:ghost),
    do: "bg-transparent text-fg-muted border-transparent active:bg-bg-sunken"

  defp button_variant(:danger),
    do: "bg-retro-red text-white border-retro-red active:brightness-95"

  defp button_variant(:cta),
    do:
      "bg-bg-raised text-accent border-accent/60 font-medium active:bg-accent active:text-accent-fg"

  defp button_variant(:cta_solid),
    do: "bg-accent text-accent-fg border-accent font-semibold active:brightness-95"

  @doc "Square icon-only button, 44 px so it is reachable."
  attr :icon, :string, required: true
  attr :label, :string, required: true, doc: "accessible name — the glyph alone is not one"
  attr :class, :string, default: nil
  attr :rest, :global

  def icon_button(assigns) do
    ~H"""
    <button
      type="button"
      aria-label={@label}
      class={[
        "inline-flex size-11 items-center justify-center rounded-control border border-transparent",
        "text-fg-muted active:bg-bg-sunken active:text-fg",
        "focus:outline-none focus-visible:ring-2 focus-visible:ring-accent",
        @class
      ]}
      {@rest}
    >
      <.icon name={@icon} class="size-5" />
    </button>
    """
  end

  ## ─── Typography ───────────────────────────────────────────────────────

  @doc "Mono caps label — section marks and metadata. A mark, not a target."
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def caps_label(assigns) do
    ~H"""
    <span class={["caps", @class]}>{render_slot(@inner_block)}</span>
    """
  end

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def overline(assigns) do
    ~H"""
    <span class={["overline", @class]}>{render_slot(@inner_block)}</span>
    """
  end

  @doc """
  Display headline with the accent underline.

  The one piece of brand on the page, and used once.
  """
  attr :class, :string, default: nil
  attr :accent, :string, default: nil, doc: "the word carrying the underline"
  slot :inner_block, required: true

  def display_heading(assigns) do
    ~H"""
    <h1 class={["headline-display text-lg text-fg", @class]}>
      {render_slot(@inner_block)}<span
        :if={@accent}
        class="relative whitespace-pre"
      >{" "}{@accent}<span class="absolute inset-x-0 -bottom-0.5 h-px bg-accent" /></span>
    </h1>
    """
  end

  ## ─── Badges and status ────────────────────────────────────────────────

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 px-1.5 h-5 text-xs font-medium rounded-[3px]",
      "bg-bg-sunken text-fg-muted border border-border",
      @class
    ]}>
      {render_slot(@inner_block)}
    </span>
    """
  end

  attr :variant, :atom,
    default: :neutral,
    values: [:default, :open, :action, :failed, :merged, :modified, :neutral]

  attr :icon, :string, default: nil
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def status_pill(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 px-1.5 h-5 text-2xs font-mono uppercase rounded-[3px]",
      pill_variant(@variant),
      @class
    ]}>
      <.icon :if={@icon} name={@icon} class="size-3" />
      {render_slot(@inner_block)}
    </span>
    """
  end

  defp pill_variant(:default), do: "bg-status-default-bg text-status-default-fg"
  defp pill_variant(:open), do: "bg-status-open-bg text-status-open-fg"
  defp pill_variant(:action), do: "bg-status-action-bg text-status-action-fg"
  defp pill_variant(:failed), do: "bg-status-failed-bg text-status-failed-fg"
  defp pill_variant(:merged), do: "bg-status-merged-bg text-status-merged-fg"
  defp pill_variant(:modified), do: "bg-status-modified-bg text-status-modified-fg"
  defp pill_variant(:neutral), do: "bg-status-neutral-bg text-status-neutral-fg"

  attr :variant, :atom, default: :neutral, values: [:online, :offline, :warning, :neutral]
  attr :class, :string, default: nil

  def status_dot(assigns) do
    ~H"""
    <span class={["inline-block size-2 rounded-full shrink-0", dot_variant(@variant), @class]} />
    """
  end

  defp dot_variant(:online), do: "bg-retro-green"
  defp dot_variant(:offline), do: "bg-gray-400"
  defp dot_variant(:warning), do: "bg-retro-amber"
  defp dot_variant(:neutral), do: "bg-gray-300"

  ## ─── Surfaces ─────────────────────────────────────────────────────────

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def card(assigns) do
    ~H"""
    <div class={["bg-bg-raised border border-border rounded-card", @class]}>
      {render_slot(@inner_block)}
    </div>
    """
  end

  @doc """
  A panel with a caps header and a body.

  The header slot takes actions on the right; the body is whatever the panel is
  for. Panels sit on the dot-grid page background — that is the "page paper"
  pattern the design system uses.
  """
  attr :label, :string, required: true
  attr :id, :string, default: nil
  attr :class, :string, default: nil
  attr :body_class, :string, default: "p-3"
  slot :actions
  slot :inner_block, required: true

  def panel(assigns) do
    ~H"""
    <section id={@id} class={["bg-bg-raised border border-border rounded-card flex flex-col", @class]}>
      <header class="flex items-center justify-between gap-2 border-b border-border px-3 h-11 shrink-0">
        <.caps_label>{@label}</.caps_label>
        <div :if={@actions != []} class="flex items-center gap-1.5">{render_slot(@actions)}</div>
      </header>
      <div class={["min-h-0", @body_class]}>{render_slot(@inner_block)}</div>
    </section>
    """
  end

  attr :class, :string, default: nil
  slot :inner_block
  slot :actions
  slot :meta
  slot :title, required: true

  def page_header(assigns) do
    ~H"""
    <header class={[
      "flex items-center justify-between gap-4 px-4 h-14 border-b border-border bg-bg-raised shrink-0",
      @class
    ]}>
      <div class="flex items-center gap-3 min-w-0">
        {render_slot(@title)}
        <div :if={@meta != []} class="flex items-center gap-2 min-w-0">{render_slot(@meta)}</div>
      </div>
      <div :if={@actions != []} class="flex items-center gap-2 shrink-0">
        {render_slot(@actions)}
      </div>
    </header>
    """
  end

  ## ─── Rows and lists ───────────────────────────────────────────────────

  @doc """
  A tappable list row: leading slot, label and description, action on the right.

  56 px, because on this page it is the script switch — the element that gets
  tapped more than anything else.
  """
  attr :label, :string, required: true
  attr :description, :string, default: nil
  attr :selected, :boolean, default: false
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled)
  slot :leading
  slot :action

  def action_row(assigns) do
    ~H"""
    <button
      type="button"
      aria-pressed={to_string(@selected)}
      class={
        [
          "w-full flex items-center gap-3 px-3 h-14 text-left border-b border-border last:border-b-0",
          "focus:outline-none focus-visible:ring-2 focus-visible:ring-accent focus-visible:-ring-offset-2",
          # State lives in the fill and the left edge, not in a hover.
          @selected && "bg-accent/6 shadow-[inset_2px_0_0_var(--color-accent)]",
          !@selected && "active:bg-bg-sunken",
          @class
        ]
      }
      {@rest}
    >
      <div :if={@leading != []} class="shrink-0">{render_slot(@leading)}</div>
      <div class="flex-1 min-w-0">
        <div class={[
          "text-sm truncate",
          @selected && "font-medium text-fg",
          !@selected && "text-fg-muted"
        ]}>
          {@label}
        </div>
        <div :if={@description} class="font-mono text-2xs text-fg-subtle truncate">
          {@description}
        </div>
      </div>
      <div :if={@action != []} class="shrink-0">{render_slot(@action)}</div>
    </button>
    """
  end

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def event_list(assigns) do
    ~H"""
    <ul class={["divide-y divide-border", @class]}>{render_slot(@inner_block)}</ul>
    """
  end

  @doc "One event: dot, content, time on the right."
  attr :dot, :atom,
    default: nil,
    values: [nil, :online, :warning, :offline, :neutral, :info, :success, :danger]

  attr :time, :string, default: nil
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def event_item(assigns) do
    ~H"""
    <li class={["flex items-center gap-2.5 py-2 text-xs", @class]}>
      <span class={["size-2 rounded-full shrink-0", event_dot_bg(@dot)]} aria-hidden="true" />
      <span class="flex-1 min-w-0 flex items-center gap-2 truncate">
        {render_slot(@inner_block)}
      </span>
      <span :if={@time} class="shrink-0 font-mono text-2xs text-fg-subtle tabular-nums">
        {@time}
      </span>
    </li>
    """
  end

  defp event_dot_bg(:online), do: "bg-retro-green"
  defp event_dot_bg(:success), do: "bg-retro-green"
  defp event_dot_bg(:warning), do: "bg-retro-amber"
  defp event_dot_bg(:offline), do: "bg-gray-400"
  defp event_dot_bg(:info), do: "bg-retro-blue"
  defp event_dot_bg(:danger), do: "bg-retro-red"
  defp event_dot_bg(_), do: "bg-gray-300"

  slot :item, required: true do
    attr :label, :string, required: true
  end

  attr :class, :string, default: nil

  def kv_list(assigns) do
    ~H"""
    <dl class={[
      "grid grid-cols-[8rem_1fr] text-sm border border-border rounded-card overflow-hidden",
      @class
    ]}>
      <div :for={{item, idx} <- Enum.with_index(@item)} class="contents">
        <dt class={[
          "px-3 py-2 flex items-center caps bg-bg-subtle border-r border-border",
          idx > 0 && "border-t border-border"
        ]}>
          {item.label}
        </dt>
        <dd class={[
          "px-3 py-2 flex items-center min-w-0 text-fg font-mono text-xs",
          idx > 0 && "border-t border-border"
        ]}>
          {render_slot(item)}
        </dd>
      </div>
    </dl>
    """
  end

  ## ─── Inputs ───────────────────────────────────────────────────────────

  attr :type, :string, default: "text"
  attr :name, :string, default: nil
  attr :value, :string, default: nil
  attr :placeholder, :string, default: nil
  attr :label, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled readonly required form min max step inputmode)

  def text_input(assigns) do
    ~H"""
    <label class="flex flex-col gap-1">
      <span :if={@label} class="caps">{@label}</span>
      <input
        type={@type}
        name={@name}
        value={@value}
        placeholder={@placeholder}
        class={[
          "w-full h-11 px-3 text-sm bg-bg-raised border border-border rounded-control",
          "text-fg placeholder:text-fg-subtle font-mono",
          "focus:outline-none focus:border-accent focus:ring-1 focus:ring-accent",
          @class
        ]}
        {@rest}
      />
    </label>
    """
  end

  attr :name, :string, default: nil
  attr :value, :string, default: ""
  attr :placeholder, :string, default: nil
  attr :label, :string, default: nil
  attr :rows, :integer, default: 2
  attr :class, :string, default: nil
  attr :rest, :global

  def textarea(assigns) do
    ~H"""
    <label class="flex flex-col gap-1">
      <span :if={@label} class="caps">{@label}</span>
      <textarea
        name={@name}
        placeholder={@placeholder}
        rows={@rows}
        class={[
          "w-full min-h-11 px-3 py-2.5 text-sm bg-bg-raised border border-border rounded-control",
          "text-fg placeholder:text-fg-subtle font-mono",
          "focus:outline-none focus:border-accent focus:ring-1 focus:ring-accent",
          @class
        ]}
        {@rest}
      >{@value}</textarea>
    </label>
    """
  end

  attr :name, :string, default: nil
  attr :value, :string, default: nil
  attr :label, :string, default: nil
  attr :options, :list, required: true, doc: "list of {label, value}"
  attr :prompt, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global

  def select(assigns) do
    ~H"""
    <label class="flex flex-col gap-1">
      <span :if={@label} class="caps">{@label}</span>
      <select
        name={@name}
        class={[
          "w-full h-11 px-3 text-sm bg-bg-raised border border-border rounded-control",
          "text-fg font-mono appearance-none",
          "focus:outline-none focus:border-accent focus:ring-1 focus:ring-accent",
          @class
        ]}
        {@rest}
      >
        <option :if={@prompt} value="">{@prompt}</option>
        <option :for={{label, value} <- @options} value={value} selected={value == @value}>
          {label}
        </option>
      </select>
    </label>
    """
  end

  @doc """
  Checkbox with a label.

  The box keeps the design system's optical weight; the whole label is the
  target, and it is 44 px tall.
  """
  attr :name, :string, default: nil
  attr :checked, :boolean, default: false
  attr :label, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global

  def checkbox(assigns) do
    ~H"""
    <label class={[
      "inline-flex items-center gap-2.5 min-h-11 px-1 text-sm cursor-pointer select-none",
      @class
    ]}>
      <input type="checkbox" name={@name} checked={@checked} class="size-[18px]" {@rest} />
      <span :if={@label}>{@label}</span>
    </label>
    """
  end

  ## ─── Feedback ─────────────────────────────────────────────────────────

  attr :variant, :atom, default: :info, values: [:info, :warning, :danger, :success]
  attr :title, :string, default: nil
  attr :icon, :string, default: nil
  attr :id, :string, default: nil
  attr :class, :string, default: nil
  slot :inner_block
  slot :actions

  def alert_banner(assigns) do
    ~H"""
    <div
      id={@id}
      class={[
        "flex items-start gap-3 p-3 border rounded-card",
        alert_variant(@variant),
        @class
      ]}
    >
      <.icon
        name={@icon || alert_icon(@variant)}
        class={["size-4 shrink-0 mt-0.5", alert_icon_color(@variant)]}
      />
      <div class="flex-1 min-w-0 space-y-1">
        <div :if={@title} class="text-sm font-medium leading-tight">{@title}</div>
        <div :if={@inner_block != []} class="text-xs text-fg-muted leading-relaxed">
          {render_slot(@inner_block)}
        </div>
      </div>
      <div :if={@actions != []} class="shrink-0 flex items-center gap-2">
        {render_slot(@actions)}
      </div>
    </div>
    """
  end

  defp alert_variant(:info), do: "bg-retro-blue/10 border-retro-blue/30"
  defp alert_variant(:warning), do: "bg-retro-amber/10 border-retro-amber/30"
  defp alert_variant(:danger), do: "bg-retro-red/8 border-retro-red/30"
  defp alert_variant(:success), do: "bg-retro-green/12 border-retro-green/30"

  defp alert_icon(:info), do: "lucide:info"
  defp alert_icon(:warning), do: "lucide:triangle-alert"
  defp alert_icon(:danger), do: "lucide:octagon-alert"
  defp alert_icon(:success), do: "lucide:circle-check"

  defp alert_icon_color(:info), do: "text-retro-blue"
  defp alert_icon_color(:warning), do: "text-retro-amber"
  defp alert_icon_color(:danger), do: "text-retro-red"
  defp alert_icon_color(:success), do: "text-retro-green"

  attr :title, :string, required: true
  attr :class, :string, default: nil
  slot :inner_block

  def empty_state(assigns) do
    ~H"""
    <div class={[
      "flex flex-col items-center justify-center text-center px-6 py-8 dot-grid rounded-card",
      @class
    ]}>
      <h3 class="text-sm font-medium text-fg">{@title}</h3>
      <p :if={@inner_block != []} class="mt-1.5 text-xs text-fg-muted leading-relaxed max-w-xs">
        {render_slot(@inner_block)}
      </p>
    </div>
    """
  end

  attr :variant, :atom, default: :default, values: [:default, :dashed]
  attr :class, :string, default: nil

  def divider(assigns) do
    ~H"""
    <hr class={[
      "border-0 border-t",
      @variant == :default && "border-border",
      @variant == :dashed && "divider-dashed",
      @class
    ]} />
    """
  end
end
