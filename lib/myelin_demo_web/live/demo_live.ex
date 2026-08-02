defmodule MyelinDemoWeb.DemoLive do
  @moduledoc """
  The harness. Four panels, each aimed at one thing myelin claims to do.

  Nothing here is decoration: the input fields are what a keyboard is tested
  against, the event log is the receiving end of `ctx.emit`, the buttons are the
  sending end of `push_event`, and the status panel shows what the firmware
  actually handed to Cog rather than what the configuration says.

  Laid out for the panel it runs on — 1280x800 after rotation, touched rather
  than clicked. The page itself never scrolls; the two panels that can grow do.
  """
  use Phoenix.LiveView

  import MyelinDemoWeb.UI

  alias MyelinDemo.{EventLog, Kiosk, Scripts}

  # Cog reloads the page when it restarts, so the update announcing the change
  # has to be on the wire before the restart begins.
  @restart_delay 200

  # Not a module attribute: inside a function component `@name` resolves against
  # assigns, so it would silently be nil there.
  defp pushable, do: ~w(screensaver:show screensaver:hide branding:refresh)

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: EventLog.subscribe()

    {:ok,
     socket
     |> assign(entries: EventLog.entries(), restarting: false, typed: %{})
     |> assign_scripts()}
  end

  @impl true
  def handle_event("toggle", %{"id" => id}, socket) do
    Scripts.toggle(id)
    {:noreply, socket |> assign_scripts() |> schedule_restart()}
  end

  def handle_event("restart_cog", _params, socket) do
    {:noreply, schedule_restart(socket)}
  end

  def handle_event("set_idle", %{"idle" => idle}, socket) do
    case Integer.parse(idle) do
      {seconds, _rest} when seconds > 0 ->
        Scripts.put_setting("screensaver", :idle, seconds)
        {:noreply, socket |> assign_scripts() |> schedule_restart()}

      _other ->
        {:noreply, socket}
    end
  end

  def handle_event("set_label", %{"label" => label}, socket) do
    Scripts.put_setting("branding", :label, label)
    {:noreply, socket |> assign_scripts() |> schedule_restart()}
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
    {:noreply, assign(socket, restarting: false)}
  end

  defp schedule_restart(socket) do
    Process.send_after(self(), :restart_cog, @restart_delay)
    assign(socket, restarting: true)
  end

  defp assign_scripts(socket) do
    scripts =
      Enum.map(Scripts.available(), fn script ->
        Map.put(script, :enabled, Scripts.enabled?(script.id))
      end)

    assign(socket,
      scripts: scripts,
      enabled_count: Enum.count(scripts, & &1.enabled),
      idle: Scripts.settings("screensaver")["idle"] || 120,
      label: Scripts.settings("branding")["label"] || "myelin"
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex h-screen flex-col overflow-hidden">
      <header class="flex h-14 shrink-0 items-center justify-between gap-4 border-b border-border bg-bg-raised px-4">
        <div class="flex items-baseline gap-3">
          <h1 class="text-base font-semibold">myelin demo</h1>
          <span class="text-sm text-fg-muted">reterminal dm</span>
        </div>

        <.button variant={:primary} phx-click="restart_cog" id="restart-cog" disabled={@restarting}>
          {if @restarting, do: "restarting cog…", else: "restart cog"}
        </.button>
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

      <div class="grid min-h-0 flex-1 grid-cols-[320px_1fr_380px] gap-3 p-3">
        <.scripts_lane scripts={@scripts} enabled_count={@enabled_count} />
        <.events_lane entries={@entries} />
        <.state_lane typed={@typed} idle={@idle} label={@label} />
      </div>
    </div>
    """
  end

  attr :scripts, :list, required: true
  attr :enabled_count, :integer, required: true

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
        note={stability_note(script.stability)}
        selected={script.enabled}
        phx-click="toggle"
        phx-value-id={script.id}
      />
    </.lane>
    """
  end

  # "stable" is the default and needs no saying; the other three are worth a word.
  defp stability_note(:stable), do: nil
  defp stability_note(:beta), do: "beta"
  defp stability_note(:app), do: "this app"
  defp stability_note(:data), do: "/data"
  defp stability_note(_other), do: nil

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
        <.button
          :for={event <- pushable()}
          phx-click="push"
          phx-value-event={event}
          class="font-mono"
        >
          {event}
        </.button>
        <.button variant={:ghost} phx-click="clear_log" id="clear-log" class="ml-auto">
          clear
        </.button>
      </:footer>
    </.lane>
    """
  end

  attr :typed, :map, required: true
  attr :idle, :any, required: true
  attr :label, :string, required: true

  defp state_lane(assigns) do
    assigns = assign(assigns, available: Myelin.available?(), path: Scripts.search_path())

    ~H"""
    <.lane id="lane-state" name="handed to cog" body_class="space-y-5 overflow-y-auto p-3">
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

      <div class="grid grid-cols-2 gap-2">
        <form id="screensaver-idle" phx-change="set_idle">
          <.text_input
            type="number"
            name="idle"
            value={@idle}
            label="screensaver idle, seconds"
            min="1"
            inputmode="numeric"
          />
        </form>
        <form id="branding-label" phx-change="set_label">
          <.text_input name="label" value={@label} label="branding label" />
        </form>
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
        <:item label="foreign page">
          <a
            href="http://localhost:4001/"
            class="inline-flex min-h-11 items-center text-fg underline underline-offset-2"
          >
            localhost:4001, not trusted
          </a>
        </:item>
      </.kv_list>
    </.lane>
    """
  end

  defp path_tail(dir) do
    dir |> Path.split() |> Enum.take(-2) |> Path.join()
  end
end
