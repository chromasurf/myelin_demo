defmodule MyelinDemoWeb.UI do
  @moduledoc """
  The components this firmware uses.

  Derived from the Chromasurf UI kit (`chromasurf/design`), with the parts left
  out that make an interface look generated rather than built: a coloured badge
  on every row, an icon standing in for every heading, a caps label over every
  section, a subtitle explaining what the control above it obviously does.

  What remains follows two rules.

  **Colour means something or it is grey.** Status colours stay, because a failed
  thing being red is information. Everything else — buttons, markers, list state
  — is neutral.

  **Nothing is mono unless it is machine text.** Paths, payloads and event names
  are mono; labels, titles and buttons are not. UI set in mono reads as terminal
  output rather than as something you operate.

  Sizes are for touch: 44 px is the floor for anything you press, and the switch
  row is taller because it carries two lines.
  """
  use Phoenix.Component

  ## ─── Buttons ──────────────────────────────────────────────────────────

  @doc """
  A button.

  `:primary` is ink on white and is what a real action looks like here. The kit's
  accent variants exist but this page does not use them — an orange button for
  "restart cog" is decoration, not emphasis.
  """
  attr :type, :string, default: "button"
  attr :variant, :atom, default: :secondary, values: [:primary, :secondary, :ghost, :danger]
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form name value href)
  slot :inner_block, required: true

  def button(assigns) do
    ~H"""
    <button
      type={@type}
      class={[
        "inline-flex items-center justify-center gap-2 rounded-control border font-medium transition",
        "focus:outline-none focus-visible:ring-2 focus-visible:ring-fg focus-visible:ring-offset-1",
        "active:translate-y-px disabled:cursor-not-allowed disabled:opacity-40",
        "h-11 px-4 text-sm",
        button_variant(@variant),
        @class
      ]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  defp button_variant(:primary), do: "border-fg bg-fg text-fg-inverse active:bg-gray-700"
  defp button_variant(:secondary), do: "border-border bg-bg-raised text-fg active:bg-bg-sunken"

  defp button_variant(:ghost),
    do: "border-transparent bg-transparent text-fg-muted active:bg-bg-sunken"

  defp button_variant(:danger),
    do: "border-retro-red bg-retro-red text-white active:brightness-95"

  ## ─── Surfaces ─────────────────────────────────────────────────────────

  @doc """
  A lane: a title, a body, an optional footer.

  No border — white on the grey ground separates it well enough, and a 1 px grey
  outline around every card is the most reliable sign of an interface nobody
  looked at twice. No icon and no subtitle either: the title is the label.
  """
  attr :name, :string, required: true
  attr :id, :string, default: nil
  attr :class, :string, default: nil
  attr :body_class, :string, default: nil
  slot :actions
  slot :inner_block, required: true
  slot :footer

  def lane(assigns) do
    ~H"""
    <article
      id={@id}
      class={["flex min-h-0 flex-col overflow-hidden rounded-card bg-bg-raised", @class]}
    >
      <header class="flex h-12 shrink-0 items-center gap-3 border-b border-border px-3">
        <h2 class="min-w-0 flex-1 truncate text-sm font-semibold">{@name}</h2>
        <div :if={@actions != []} class="flex shrink-0 items-center gap-2">
          {render_slot(@actions)}
        </div>
      </header>

      <div class={["min-h-0 flex-1", @body_class]}>{render_slot(@inner_block)}</div>

      <footer
        :if={@footer != []}
        class="flex shrink-0 flex-wrap items-center gap-2 border-t border-border px-3 py-2.5"
      >
        {render_slot(@footer)}
      </footer>
    </article>
    """
  end

  ## ─── Rows ─────────────────────────────────────────────────────────────

  @doc """
  A switch row: checkbox, name over description, quiet note at the end.

  A checkbox rather than a coloured marker, because that is what it is. The
  selected row carries no left bar and no fill — the box says it.
  """
  attr :label, :string, required: true
  attr :description, :string, default: nil
  attr :note, :string, default: nil
  attr :selected, :boolean, default: false
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled)

  def switch_row(assigns) do
    ~H"""
    <button
      type="button"
      role="switch"
      aria-checked={to_string(@selected)}
      class={[
        "flex min-h-14 w-full items-center gap-3 border-b border-border px-3 py-2 text-left last:border-b-0",
        "focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-fg",
        "active:bg-bg-subtle",
        @class
      ]}
      {@rest}
    >
      <%!--
        A real checkbox, driven by the row. pointer-events-none so the tap always
        belongs to the button and never lands between the two.
      --%>
      <input type="checkbox" checked={@selected} tabindex="-1" class="pointer-events-none size-4" />

      <span class="min-w-0 flex-1">
        <span class={["block truncate text-sm", @selected && "font-medium"]}>{@label}</span>
        <span :if={@description} class="block truncate text-xs text-fg-muted">
          {@description}
        </span>
      </span>

      <span :if={@note} class="shrink-0 text-xs text-fg-muted">{@note}</span>
    </button>
    """
  end

  ## ─── Event stack ──────────────────────────────────────────────────────

  @doc "Vertical rail with a node per entry — the commit graph, borrowed."
  attr :class, :string, default: nil
  slot :inner_block, required: true

  def stack_rail(assigns) do
    ~H"""
    <div class={["relative pl-4", @class]}>
      <span class="absolute bottom-2 left-[3px] top-2 w-px bg-border" aria-hidden="true" />
      <div>{render_slot(@inner_block)}</div>
    </div>
    """
  end

  @doc "One entry on the rail: a title line and a quiet meta line."
  attr :class, :string, default: nil
  slot :title, required: true
  slot :meta

  def stack_item(assigns) do
    ~H"""
    <div class={["relative py-2", @class]}>
      <span
        class="absolute -left-4 top-[13px] size-[7px] rounded-full bg-gray-400 ring-2 ring-bg-raised"
        aria-hidden="true"
      />
      <div class="truncate font-mono text-sm">{render_slot(@title)}</div>
      <div :if={@meta != []} class="flex items-baseline gap-2 text-xs text-fg-muted">
        {render_slot(@meta)}
      </div>
    </div>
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
    <label class="flex flex-col gap-1.5">
      <span :if={@label} class="text-xs text-fg-muted">{@label}</span>
      <input
        type={@type}
        name={@name}
        value={@value}
        placeholder={@placeholder}
        class={[
          "h-11 w-full rounded-control border border-border bg-bg-raised px-3 text-sm",
          "text-fg placeholder:text-fg-subtle",
          "focus:border-fg focus:outline-none",
          @class
        ]}
        {@rest}
      />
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
    <label class="flex flex-col gap-1.5">
      <span :if={@label} class="text-xs text-fg-muted">{@label}</span>
      <select
        name={@name}
        class={[
          "h-11 w-full appearance-none rounded-control border border-border bg-bg-raised px-3 text-sm",
          "text-fg focus:border-fg focus:outline-none",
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

  ## ─── Key/value ────────────────────────────────────────────────────────

  slot :item, required: true do
    attr :label, :string, required: true
  end

  attr :class, :string, default: nil

  def kv_list(assigns) do
    ~H"""
    <dl class={["grid grid-cols-[7rem_1fr] gap-x-3 gap-y-2", @class]}>
      <div :for={item <- @item} class="contents">
        <dt class="text-xs text-fg-muted">{item.label}</dt>
        <dd class="min-w-0 text-sm">{render_slot(item)}</dd>
      </div>
    </dl>
    """
  end

  ## ─── Misc ─────────────────────────────────────────────────────────────

  attr :variant, :atom, default: :neutral, values: [:online, :offline, :warning, :neutral]
  attr :class, :string, default: nil

  def status_dot(assigns) do
    ~H"""
    <span class={["inline-block size-2 shrink-0 rounded-full", dot_variant(@variant), @class]} />
    """
  end

  defp dot_variant(:online), do: "bg-retro-green"
  defp dot_variant(:offline), do: "bg-gray-400"
  defp dot_variant(:warning), do: "bg-retro-amber"
  defp dot_variant(:neutral), do: "bg-gray-300"

  attr :class, :string, default: nil
  slot :inner_block, required: true

  def empty_state(assigns) do
    ~H"""
    <p class={["px-3 py-6 text-sm text-fg-muted", @class]}>{render_slot(@inner_block)}</p>
    """
  end
end
