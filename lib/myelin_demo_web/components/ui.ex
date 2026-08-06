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
  A switch row: a checkbox that switches, and a name that opens something.

  Two targets, not one. Switching a thing on and looking at what it can be told
  are different intentions, and a row that did both from anywhere would do the
  wrong one about half the time.

  The checkbox keeps its own column so it can be hit without aiming — a real
  checkbox, and the control itself rather than a picture of one: `@rest` goes on
  the input. A label around it makes the whole column the target without putting
  a second one under the name. The name between them is text and nothing else:
  the two things this row can do both have a control of their own, and a third
  target hiding under the label would only be found by accident.
  """
  attr :label, :string, required: true
  attr :description, :string, default: nil
  attr :note, :string, default: nil
  attr :selected, :boolean, default: false
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled), doc: "on the checkbox — what switches it"
  slot :trailing

  def switch_row(assigns) do
    ~H"""
    <div class={["flex min-h-14 items-stretch border-b border-border last:border-b-0", @class]}>
      <label class="flex shrink-0 cursor-pointer items-center px-4 active:bg-bg-subtle">
        <input
          type="checkbox"
          checked={@selected}
          aria-label={@label}
          class="size-4"
          {@rest}
        />
      </label>

      <%!--
        The note rides the description line rather than the right edge. Sat out
        there beside a control it read as that control's label, which is the one
        thing it is not.
      --%>
      <div class="flex min-w-0 flex-1 items-center py-2">
        <span class="min-w-0 flex-1">
          <span class={["block truncate text-sm", @selected && "font-medium"]}>{@label}</span>
          <span :if={@description || @note} class="block truncate text-xs text-fg-muted">
            {@description}<span :if={@description && @note}> · </span>{@note}
          </span>
        </span>
      </div>

      {render_slot(@trailing)}
    </div>
    """
  end

  @doc """
  A row of shortcuts for the field above it.

  Buttons, and buttons on purpose: these fill in a value rather than *being* the
  value. A choice belongs in `radio_group/1` or `checkbox_field/1`, where the
  browser owns the state — two buttons with one of them filled is a picture of a
  choice, not a control. What is left here is the other thing: a field takes any
  value, and these are the two or three worth one tap.

  The one matching what the field holds is filled the way a primary button is —
  the same vocabulary, so "filled" goes on meaning "this is the one".
  """
  attr :value, :any, default: nil
  attr :options, :list, required: true, doc: "list of {label, value}, as select/1 takes"
  attr :label, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global, doc: "goes on every chip — the click and the values they share"

  def chip_group(assigns) do
    ~H"""
    <div class={["flex flex-col gap-1.5", @class]}>
      <span :if={@label} class="text-xs text-fg-muted">{@label}</span>
      <div class="flex flex-wrap gap-1.5" role="group" aria-label={@label}>
        <%!--
          type=button matters: these sit inside a phx-change form.

          The value rides the button's own `value` attribute, not phx-value-value:
          LiveView merges the element's value *property* into the click payload,
          and on a button without the attribute that property is "" — which then
          wins over any phx-value-value, so the server saw every chip as empty.
        --%>
        <button
          :for={{label, value} <- @options}
          type="button"
          aria-pressed={to_string(value == @value)}
          value={to_string(value)}
          class={[
            "inline-flex h-11 min-w-11 items-center justify-center rounded-control border px-3 text-sm",
            "transition active:translate-y-px",
            "focus:outline-none focus-visible:ring-2 focus-visible:ring-fg focus-visible:ring-offset-1",
            button_variant(if value == @value, do: :primary, else: :secondary)
          ]}
          {@rest}
        >
          {label}
        </button>
      </div>
    </div>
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

  @doc """
  One of several, as radios.

  Real inputs rather than a row of buttons with one of them filled. A filled
  button is a rendering of a choice that only the server knows about: nothing in
  it answers "which one is on" to anything but an eye, and a tap that lands in
  the gap between two of them does nothing at all. Radios carry the state
  themselves, and the browser handles the grouping, the arrow keys and the
  exactly-one rule without being asked.

  Stacked, not wrapped: side by side, three 16 px discs a few pixels apart are
  the one thing a finger cannot aim at. Each row is a label around its own input,
  so the whole 44 px line is the target.

  Boxed and hairlined, the way `switch_row/1` lists the scripts — that is this
  page's word for "a set of rows you operate", and reusing it is what makes four
  answers read as one control rather than as four unrelated lines adrift in
  white. The chosen row carries a wash, from `:has()` rather than from the
  server, so it lands under the finger instead of after the round trip.
  """
  attr :name, :string, required: true
  attr :value, :any, default: nil, doc: "the one that is current"
  attr :options, :list, required: true, doc: "list of {label, value}, as select/1 takes"
  attr :label, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form), doc: "goes on every radio"

  slot :custom,
    doc: "an extra answer whose value is typed rather than picked — holds the field" do
    attr :label, :string
    attr :checked, :boolean
  end

  def radio_group(assigns) do
    ~H"""
    <div class={["flex flex-col gap-1.5", @class]}>
      <span :if={@label} class="text-xs text-fg-muted">{@label}</span>
      <div
        class="flex flex-col overflow-hidden rounded-control border border-border bg-bg-raised"
        role="radiogroup"
        aria-label={@label}
      >
        <label
          :for={{label, value} <- @options}
          class={[
            "flex min-h-11 cursor-pointer items-center gap-2.5 px-3 text-sm",
            "border-b border-border last:border-b-0",
            "transition-colors has-[:checked]:bg-bg-subtle active:bg-bg-sunken"
          ]}
        >
          <input
            type="radio"
            name={@name}
            value={to_string(value)}
            checked={value == @value}
            class="size-4"
            {@rest}
          />
          <span class="min-w-0 truncate">{label}</span>
        </label>

        <%!--
          The custom row's radio carries no name on purpose: its state is not a
          form value but a derivation — "the current value is one nobody picked
          from the list" — so the server computes `checked` and the browser must
          not treat it as part of the group. What the row *sends* is whatever
          the field inside the slot sends. A div rather than a label, because
          the slot brings its own label around the field.
        --%>
        <div
          :for={custom <- @custom}
          class={[
            "flex min-h-11 items-center gap-2.5 px-3 py-2 text-sm",
            "border-t border-border",
            "transition-colors has-[:checked]:bg-bg-subtle"
          ]}
        >
          <input type="radio" checked={custom[:checked]} class="size-4 shrink-0" readonly />
          <span class="shrink-0">{custom[:label] || "custom"}</span>
          <span class="min-w-0 flex-1">{render_slot(custom)}</span>
        </div>
      </div>
    </div>
    """
  end

  @doc """
  A yes or no, as a checkbox.

  The hidden field beside it is what makes "no" a value rather than a silence: an
  unchecked box sends nothing at all, and nothing on the wire reads here as "this
  key was never touched" — so a flag whose default is on could be switched off on
  screen and go on being on in the configuration.

  The same bordered box as a field, at the same 44 px, because that is the rule
  this form runs on: every control is a surface you can see the edge of. A
  checkbox left floating in the white beside two framed fields reads as a stray
  mark rather than as the third setting.

  Its own name is the label, so nothing goes above it.
  """
  attr :name, :string, required: true
  attr :label, :string, required: true
  attr :checked, :boolean, default: false
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form)

  def checkbox_field(assigns) do
    ~H"""
    <div class={["flex flex-col", @class]}>
      <input type="hidden" name={@name} value="false" />
      <label class={[
        "flex min-h-11 cursor-pointer items-center gap-2.5 px-3 text-sm",
        "rounded-control border border-border bg-bg-raised",
        "transition-colors has-[:checked]:bg-bg-subtle active:bg-bg-sunken"
      ]}>
        <input type="checkbox" name={@name} value="true" checked={@checked} class="size-4" {@rest} />
        <span class="min-w-0 truncate">{@label}</span>
      </label>
    </div>
    """
  end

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
