defmodule MyelinDemoWeb.DemoLive do
  @moduledoc """
  The harness. Three lanes, each aimed at one thing myelin claims to do.

  `scripts` switches them on and opens what each can be told. The middle lane is
  those settings while one is open and the event log otherwise — the receiving
  end of `ctx.emit`. `playground` is where you provoke something: fields for a
  keyboard to type into, buttons for the sending end of `push_event`, and what
  the firmware really hands to Cog rather than what the configuration says.

  Nothing here is decoration. Laid out for the panel it runs on — 1280x800 after
  rotation, touched rather than clicked. The page itself never scrolls; the lanes
  that can grow do.
  """
  use Phoenix.LiveView

  import MyelinDemoWeb.UI

  alias MyelinDemo.{EventLog, Kiosk, Scripts, ScriptOptions}

  # Cog reloads the page when it restarts, so the update announcing the change
  # has to be on the wire before the restart begins.
  @restart_delay 200

  # Every event the scripts on the path listen for, as `{name, anyone_listening?}`
  # — rather than a list kept by hand, so a script dropped into /data/myelin
  # brings its own buttons and one that is not installed leaves none behind.
  #
  # Live only while a script that listens is switched on. Two do listen for
  # screensaver:show, so the button stays live while either of them is.
  defp pushable(scripts) do
    scripts
    |> Enum.flat_map(fn script ->
      Enum.map(ScriptOptions.listens(script.id), &{&1, script.enabled})
    end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {event, enabled} -> {event, Enum.any?(enabled)} end)
    |> Enum.sort()
  end

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: EventLog.subscribe()

    {:ok,
     socket
     |> assign(entries: EventLog.entries(), restarting: false, typed: %{}, selected: nil)
     # Cog reloads the page when it restarts, so a fresh mount is the moment the
     # running Cog and the configuration agree. On the host there is no Cog to
     # restart, and "waiting" there means "changed since this page loaded".
     |> assign(applied: Scripts.snapshot())
     |> assign_scripts()
     |> assign_settings()}
  end

  @impl true
  def handle_event("toggle", %{"id" => id}, socket) do
    Scripts.toggle(id)
    {:noreply, socket |> assign_scripts() |> assign_settings()}
  end

  def handle_event("restart_cog", _params, socket) do
    {:noreply, schedule_restart(socket)}
  end

  # The same button both ways: the one that opened it is where the hand already
  # is, so it is also where closing it belongs.
  def handle_event("select_script", %{"script" => id}, socket) do
    {:noreply, assign(socket, selected: if(socket.assigns.selected == id, do: nil, else: id))}
  end

  def handle_event("close_script", _params, socket) do
    {:noreply, assign(socket, selected: nil)}
  end

  # The settings form. Only the field that changed is written — writing the whole
  # form would turn every rendered default into configuration the moment one
  # field is touched. The "-custom" suffix marks the free field of an
  # enum_or_text control; the option it writes is the one without the suffix.
  def handle_event("set_option", %{"_target" => [target]} = params, socket) do
    key = String.replace_suffix(target, "-custom", "")

    {:noreply, write(socket, key, Map.get(params, target, ""))}
  end

  # A shortcut chip beside a field. Its value goes on the wire as a string
  # exactly like the field's own, so it takes the same path.
  def handle_event("pick_option", %{"key" => key, "value" => value}, socket) do
    {:noreply, write(socket, key, value)}
  end

  # The other direction of the bridge: push_event arrives in a script as a window
  # event named `phx:` plus this name, which ctx.on listens for alongside the
  # plain one.
  def handle_event("push", %{"event" => name}, socket) do
    {:noreply, push_event(socket, "myelin:" <> name, %{})}
  end

  def handle_event("clear_log", _params, socket) do
    EventLog.clear()
    {:noreply, assign(socket, entries: [])}
  end

  # Typing is only tracked so the keyboard can be seen writing through the native
  # value setter — LiveView receiving the change is the assertion.
  def handle_event("typed", params, socket) do
    {:noreply, assign(socket, typed: Map.take(params, ~w(text number email area choice)))}
  end

  # Everything a script announces. This clause is last of the `myelin:` ones and
  # exists because an unmatched handle_event/3 is a FunctionClauseError in the
  # view process, not an ignored message — a script announcing something nobody
  # asked for would otherwise take the page down.
  #
  # It is not a blanket catch-all: the shared prefix means a typo in one of our
  # own event names still crashes, which is what we want.
  def handle_event("myelin:" <> name, params, socket) do
    EventLog.record(name, params)
    {:noreply, socket}
  end

  @impl true
  def handle_info({:myelin_event, entry}, socket) do
    {:noreply, assign(socket, entries: Enum.take([entry | socket.assigns.entries], 60))}
  end

  def handle_info(:myelin_events_cleared, socket) do
    {:noreply, assign(socket, entries: [])}
  end

  def handle_info(:restart_cog, socket) do
    Kiosk.restart_cog()

    {:noreply,
     socket |> assign(restarting: false, applied: Scripts.snapshot()) |> assign_settings()}
  end

  defp schedule_restart(socket) do
    Process.send_after(self(), :restart_cog, @restart_delay)
    assign(socket, restarting: true)
  end

  # Which script is being edited is server state, not something the client hands
  # over, and only a key the table knows may be written — otherwise this form
  # would be a way to set "enabled", or anything else, from a crafted payload.
  defp write(socket, key, raw) do
    id = socket.assigns.selected

    case id && ScriptOptions.fetch(id, key) do
      nil ->
        socket

      option ->
        case ScriptOptions.cast(option, raw) do
          {:ok, value} ->
            Scripts.put_setting(id, key, value)
            assign_settings(socket)

          :default ->
            Scripts.delete_setting(id, key)
            assign_settings(socket)

          # No assign at all. A diff here would patch the field the finger is
          # still in back to the last value that parsed.
          :error ->
            socket
        end
    end
  end

  defp assign_scripts(socket) do
    scripts =
      Enum.map(Scripts.available(), fn script ->
        Map.put(script, :enabled, Scripts.enabled?(script.id))
      end)

    assign(socket, scripts: scripts, enabled_count: Enum.count(scripts, & &1.enabled))
  end

  defp assign_settings(socket) do
    settings = Scripts.snapshot()

    assign(socket, settings: settings, waiting: waiting(socket.assigns.applied, settings))
  end

  # Everything that differs from what Cog was started with. Derived rather than
  # tallied, so putting a value back by hand clears its mark instead of leaving
  # a counter one too high.
  defp waiting(applied, current) do
    applied
    |> flatten()
    |> MapSet.symmetric_difference(flatten(current))
    |> Enum.map(fn {id, key, _value} -> {id, key} end)
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp flatten(config) do
    for {id, settings} <- config,
        {key, value} <- settings,
        into: MapSet.new(),
        do: {id, key, value}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex h-screen flex-col overflow-hidden">
      <%!--
        `pr-24` rather than `px-4`, and it is the debug-overlay script that decides
        that. It toggles on three taps inside an 80×80 box in the top-right corner
        (CORNER_PX in priv/scripts/debug-overlay/debug-overlay.js), and this header
        is 56px tall — so a button flush to the right edge sits inside that box, and
        restarting Cog three times in a row opens the overlay instead. 96px of
        padding keeps the button clear of it and leaves the corner to the script.

        Which is the right way round for this page: the whole point of the harness
        is that every bundled script can be switched on, so the harness is the one
        that has to stay out of their way.
      --%>
      <header class="flex h-14 shrink-0 items-center justify-between gap-4 border-b border-border bg-bg-raised pl-4 pr-24">
        <div class="flex items-baseline gap-3">
          <h1 class="text-base font-semibold">myelin demo</h1>
          <span class="text-sm text-fg-muted">reterminal dm</span>
        </div>

        <%!--
          Settings are read once, when the web process starts, so a change is not
          live until Cog is restarted. One apply point rather than a restart per
          keystroke — the sentence carries the news, the variant the emphasis.
          Never disabled: restarting by hand is a legitimate move on a panel.
        --%>
        <div class="flex items-center gap-3">
          <span :if={@waiting != []} id="waiting-changes" class="text-sm text-fg-muted">
            {waiting_note(@waiting)}
          </span>

          <.button
            variant={if @waiting == [], do: :secondary, else: :primary}
            phx-click="restart_cog"
            id="restart-cog"
            disabled={@restarting}
          >
            {if @restarting, do: "restarting cog…", else: "restart cog"}
          </.button>
        </div>
      </header>

      <%!--
        One sentence, in the place it applies to: the whole page. Not a dashed
        box with a caps heading — that is a decoration pretending to be a warning.
      --%>
      <p
        :if={!Myelin.available?()}
        id="no-extension"
        class="shrink-0 border-b border-border bg-bg-raised px-4 py-2.5 text-sm text-fg-muted"
      >
        No script is running here. The loader is a WPE WebKit extension that Cog
        loads, and there is no Cog on this host — the keyboard, the screensaver and
        the badge appear on the device. The switches below still write the
        configuration it will be handed.
      </p>

      <%!--
        The settings take the middle lane while one is open, so they sit against
        the list they belong to. The playground keeps the right lane in both
        states — it belongs to the firmware, not to the script under the finger.
      --%>
      <div class="grid min-h-0 flex-1 grid-cols-[320px_1fr_380px] gap-3 p-3">
        <.scripts_lane
          scripts={@scripts}
          enabled_count={@enabled_count}
          selected={@selected}
          waiting={@waiting}
        />
        <.settings_lane
          :if={selected_script(@scripts, @selected)}
          script={selected_script(@scripts, @selected)}
          settings={@settings}
        />
        <.events_lane :if={is_nil(selected_script(@scripts, @selected))} entries={@entries} />
        <.state_lane typed={@typed} scripts={@scripts} />
      </div>
    </div>
    """
  end

  attr :scripts, :list, required: true
  attr :enabled_count, :integer, required: true
  attr :selected, :any, required: true
  attr :waiting, :list, required: true

  defp scripts_lane(assigns) do
    ~H"""
    <.lane id="lane-scripts" name="scripts" body_class="overflow-y-auto">
      <:actions>
        <span class="text-xs text-fg-muted">{@enabled_count} of {length(@scripts)} on</span>
      </:actions>

      <.switch_row
        :for={script <- @scripts}
        label={script.id}
        description={script.name}
        note={row_note(script, @waiting)}
        selected={script.enabled}
        phx-click="toggle"
        phx-value-id={script.id}
      >
        <:trailing>
          <%!--
            phx-value-script, not phx-value-id: the checkbox in the same row
            already carries that one, and a selector matching both controls is a
            trap for anything driving the page.

            A small badge, but the button around it is the full height of the
            row — the thing you see is quiet, the thing you hit is not.
          --%>
          <button
            type="button"
            phx-click="select_script"
            phx-value-script={script.id}
            aria-label={"settings for " <> script.id}
            aria-expanded={to_string(@selected == script.id)}
            class={[
              "flex shrink-0 items-center pl-2 pr-3",
              "focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-fg",
              "active:bg-bg-subtle"
            ]}
          >
            <span class={[
              "inline-flex items-center gap-1.5 rounded-pill border px-2.5 py-1 text-2xs",
              if(@selected == script.id,
                do: "border-fg bg-fg text-fg-inverse",
                else: "border-border text-fg-muted"
              )
            ]}>
              settings
              <%!--
              Drawn rather than typed: the kiosk font stack has no chevron, so a ›
              in the markup is a box on the panel — the same reason navbar draws
              its own icons.

              It points down while closed and to the right while open, because
              that is where the settings are — the lane beside this one, not
              underneath the row.
            --%>
              <svg
                viewBox="0 0 12 12"
                aria-hidden="true"
                class={[
                  "size-2.5 shrink-0 transition-transform",
                  @selected == script.id && "-rotate-90"
                ]}
              >
                <path
                  d="M3 5l3 3 3-3"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="1.75"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                />
              </svg>
            </span>
          </button>
        </:trailing>
      </.switch_row>
    </.lane>
    """
  end

  # Where the unapplied changes are matters more than the stability of a script
  # you are in the middle of changing.
  defp row_note(script, waiting) do
    if Enum.any?(waiting, fn {id, _key} -> id == script.id end) do
      "changed"
    else
      stability_note(script.stability)
    end
  end

  # "stable" is the default and needs no saying; the other three are worth a word.
  defp stability_note(:stable), do: nil
  defp stability_note(:beta), do: "beta"
  defp stability_note(:app), do: "this app"
  defp stability_note(:data), do: "/data"
  defp stability_note(_other), do: nil

  defp waiting_note([_one]), do: "1 change waiting"
  defp waiting_note(waiting), do: "#{length(waiting)} changes waiting"

  attr :entries, :list, required: true

  defp events_lane(assigns) do
    ~H"""
    <.lane
      id="lane-events"
      name="events from scripts"
      body_class="min-h-0 overflow-y-auto px-3 py-1"
    >
      <.empty_state :if={@entries == []}>
        Nothing announced yet. What a script emits with <code class="font-mono">ctx.emit</code>
        arrives here.
      </.empty_state>

      <.stack_rail :if={@entries != []}>
        <.stack_item :for={entry <- @entries}>
          <:title>{entry.name}</:title>
          <:meta>
            <span>{Calendar.strftime(entry.at, "%H:%M:%S")}</span>
            <span :if={entry.params != %{}} class="truncate font-mono">
              {inspect(entry.params)}
            </span>
          </:meta>
        </.stack_item>
      </.stack_rail>

      <:footer>
        <.button variant={:ghost} phx-click="clear_log" id="clear-log" class="ml-auto">
          clear
        </.button>
      </:footer>
    </.lane>
    """
  end

  attr :script, :map, required: true
  attr :settings, :map, required: true

  defp settings_lane(assigns) do
    assigns =
      assign(assigns,
        options: ScriptOptions.for_script(assigns.script.id),
        set: Map.get(assigns.settings, assigns.script.id, %{})
      )

    ~H"""
    <.lane id="lane-settings" name={@script.id} body_class="space-y-4 overflow-y-auto p-3">
      <:actions>
        <.button variant={:ghost} phx-click="close_script" id="close-script">close</.button>
      </:actions>

      <p class="text-sm text-fg-muted">{@script.description}</p>

      <%!--
        The id carries the script, or LiveView patches the form of the one before
        it instead of replacing it, and stale values stay on screen.

        Two columns: at this width a stack of single fields is a long scroll for
        six settings, and every one of them is short.

        Columns rather than a grid, because these are no longer all one height. A
        grid aligns rows, so a four-answer radio group beside a single field
        leaves a hole the height of three answers next to it — and the hole reads
        as a missing setting. Columns pack instead of align, and each setting asks
        not to be broken across the two.
      --%>
      <form
        :if={@options != []}
        id={"settings-" <> @script.id}
        phx-change="set_option"
        class="columns-2 gap-x-4"
      >
        <.option_row :for={option <- @options} option={option} set={Map.get(@set, option.key)} />
      </form>

      <%!--
        Nothing to offer, and the two reasons differ. A script this build knows
        that reads no configuration is not the same as one copied onto the device
        that this build has never heard of — for the second, what it will be
        handed is still worth showing.
      --%>
      <.empty_state :if={@options == [] and ScriptOptions.known?(@script.id)}>
        Nothing to set. This one reads no configuration.
      </.empty_state>

      <div :if={!ScriptOptions.known?(@script.id)} class="space-y-2">
        <p class="text-sm text-fg-muted">
          This build has no option list for this script. What myelin will hand it is below.
        </p>
        <.empty_state :if={@set == %{}}>Nothing configured.</.empty_state>
        <.kv_list :if={@set != %{}}>
          <:item :for={{key, value} <- @set} label={key}>
            <span class="font-mono text-xs">{inspect(value)}</span>
          </:item>
        </.kv_list>
      </div>
    </.lane>
    """
  end

  attr :typed, :map, required: true
  attr :scripts, :list, required: true

  defp state_lane(assigns) do
    assigns =
      assign(assigns,
        available: Myelin.available?(),
        path: Scripts.search_path(),
        pushable: pushable(assigns.scripts)
      )

    ~H"""
    <.lane id="lane-state" name="playground" body_class="space-y-5 overflow-y-auto p-3">
      <div class="space-y-2">
        <form id="probe-fields" phx-change="typed" class="grid grid-cols-2 gap-2">
          <.text_input name="text" placeholder="letters" />
          <.text_input type="number" name="number" placeholder="123" inputmode="numeric" />
          <.text_input type="email" name="email" placeholder="a@b.c" />
          <.select name="choice" prompt="select" options={[{"de", "de"}, {"en", "en"}]} />
        </form>
        <p class="truncate text-xs text-fg-muted">
          <span :if={@typed == %{}}>Type into a field to see what LiveView receives.</span>
          <span :if={@typed != %{}} class="font-mono">{inspect(@typed)}</span>
        </p>
      </div>

      <%!--
        The sending end of the bridge, beside the fields rather than under the
        log: both are things you do to a script from here. What comes back lands
        in the log on its own.
      --%>
      <div class="flex flex-wrap gap-2">
        <%!--
          Muted while nothing is listening. The kit's disabled state already says
          it, and a push into a page where the script is not running would look
          like the script ignoring it.
        --%>
        <.button
          :for={{event, live} <- @pushable}
          phx-click="push"
          phx-value-event={event}
          disabled={!live}
          title={!live && "nothing is listening for this — switch the script on"}
          class="font-mono"
        >
          {event}
        </.button>
      </div>

      <.kv_list>
        <:item label="extension">
          <span class="flex items-center gap-2">
            <.status_dot variant={if @available, do: :online, else: :warning} />
            {if @available, do: "loaded", else: "not built on this host"}
          </span>
        </:item>
        <:item label="search path">
          <%!--
          Tail only. The release prefix is 80 characters that say nothing, and
          what matters — which directory wins — is at the end.
        --%>
          <div class="flex flex-col gap-0.5 font-mono text-xs">
            <span :for={{dir, index} <- Enum.with_index(@path)} title={dir} class="truncate">
              <span class="text-fg-muted">{index}</span> {path_tail(dir)}
            </span>
          </div>
        </:item>
        <:item label="scroll page">
          <a
            href="/scroll"
            class="inline-flex min-h-11 items-center text-fg underline underline-offset-2"
          >
            long divs to fling around
          </a>
        </:item>
        <:item label="foreign page">
          <div class="flex flex-col">
            <a
              href="http://localhost:4001/"
              class="inline-flex min-h-11 items-center text-fg underline underline-offset-2"
            >
              localhost:4001, not trusted
            </a>
            <a
              href="https://nerves-project.org/"
              class="inline-flex min-h-11 items-center text-fg underline underline-offset-2"
            >
              nerves-project.org, the real internet
            </a>
            <a
              href="https://browserbench.org/"
              class="inline-flex min-h-11 items-center text-fg underline underline-offset-2"
            >
              browserbench.org, how fast is this thing
            </a>
          </div>
        </:item>
      </.kv_list>
    </.lane>
    """
  end

  attr :option, :map, required: true
  attr :set, :any, default: nil, doc: "what the configuration holds, or nil for the default"

  defp option_row(assigns) do
    ~H"""
    <div class="mb-4 space-y-1.5 break-inside-avoid">
      <%!--
        Both are plain inputs inside the form, so they take the same phx-change
        as the fields do and need no click of their own.
      --%>
      <.radio_group
        :if={@option.kind == :enum}
        label={@option.label}
        name={@option.key}
        value={ScriptOptions.current(@option, @set)}
        options={ScriptOptions.choices(@option)}
      />

      <%!--
        One of the named answers, or your own. The field cannot share the
        radios' name — the browser would send both under one key and the
        radios' value would lose to whichever sits later in the form — so it
        carries a suffix that set_option strips again.
      --%>
      <.radio_group
        :if={@option.kind == :enum_or_text}
        label={@option.label}
        name={@option.key}
        value={ScriptOptions.current(@option, @set)}
        options={ScriptOptions.choices(@option)}
      >
        <:custom
          label={@option[:custom] || "custom"}
          checked={ScriptOptions.custom?(@option, ScriptOptions.current(@option, @set))}
        >
          <.text_input
            name={@option.key <> "-custom"}
            value={custom_value(@option, @set)}
            placeholder="/path/to.png"
            phx-debounce="400"
          />
        </:custom>
      </.radio_group>

      <.checkbox_field
        :if={@option.kind == :flag}
        name={@option.key}
        label={@option.label}
        checked={ScriptOptions.current(@option, @set) == true}
      />

      <%!--
        A field shows only what was set, with the default as its placeholder —
        that is what makes "chosen" and "default" tell apart without a badge.
        Debounced rather than applied on Enter: the onscreen keyboard writes
        through the native value setter and fires input, but a synthesised Enter
        submits no form.
      --%>
      <.text_input
        :if={@option.kind == :number}
        type="number"
        inputmode="numeric"
        name={@option.key}
        value={@set}
        placeholder={to_string(@option.default)}
        label={field_label(@option)}
        phx-debounce="400"
      />

      <.text_input
        :if={@option.kind == :text}
        name={@option.key}
        value={display(@set)}
        placeholder={display(@option.default)}
        label={field_label(@option)}
        phx-debounce="400"
      />

      <.chip_group
        :if={@option.kind in [:number, :text] and @option[:quick]}
        value={@set}
        options={Enum.map(@option.quick, &{to_string(&1), &1})}
        phx-click="pick_option"
        phx-value-key={@option.key}
      />

      <p :if={@option[:note]} class="text-xs text-fg-muted">{@option.note}</p>
    </div>
    """
  end

  defp field_label(%{unit: unit} = option), do: "#{option.label} (#{unit})"
  defp field_label(option), do: option.label

  defp selected_script(_scripts, nil), do: nil
  defp selected_script(scripts, id), do: Enum.find(scripts, &(&1.id == id))

  # A list setting is typed as words and shown the same way round.
  defp display(value) when is_list(value), do: Enum.join(value, " ")
  defp display(value), do: value

  # The custom field shows only a value the named answers do not cover — a
  # picked answer in the field would read as two controls disagreeing.
  defp custom_value(option, set) do
    current = ScriptOptions.current(option, set)

    if ScriptOptions.custom?(option, current), do: display(current)
  end

  defp path_tail(dir) do
    dir |> Path.split() |> Enum.take(-2) |> Path.join()
  end
end
