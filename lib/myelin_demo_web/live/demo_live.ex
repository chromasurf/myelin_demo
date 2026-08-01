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
      <.page_header>
        <:title>
          <.display_heading accent="demo">myelin</.display_heading>
        </:title>
        <:meta>
          <.overline>reterminal dm</.overline>
        </:meta>
        <:actions>
          <span :if={@restarting} class="caps text-accent">restarting cog</span>
          <.button
            :if={!@restarting}
            variant={:cta_solid}
            phx-click="restart_cog"
            id="restart-cog"
          >
            <.icon name="lucide:rotate-cw" class="size-4" /> restart cog
          </.button>
        </:actions>
      </.page_header>

      <%!--
        flex-col rather than a bare block: the banner is a sibling of the grid, so
        giving the grid h-full would make it the full height *plus* the banner and
        push the bottom panels off a screen that does not scroll.
      --%>
      <div class="flex min-h-0 flex-1 flex-col gap-4 overflow-hidden p-4">
        <.alert_banner
          :if={!Myelin.available?()}
          id="no-extension"
          variant={:warning}
          title="No script is running on this page"
          class="shrink-0"
        >
          myelin's loader is a WPE WebKit web process extension — cross-compiled
          against a Nerves system's headers and <code>dlopen</code>ed by Cog. On
          <code>MIX_TARGET=host</code>
          neither exists, so the onscreen keyboard, the screensaver and the
          branding badge appear on the device and nowhere else. The switches below
          still write the configuration Cog is handed.
        </.alert_banner>

        <div class="grid min-h-0 flex-1 grid-cols-2 gap-4">
          <div class="flex min-h-0 flex-col gap-4">
            <.scripts_panel scripts={@scripts} enabled_count={@enabled_count} />
            <.settings_panel idle={@idle} label={@label} />
          </div>

          <div class="flex min-h-0 flex-col gap-4">
            <.events_panel entries={@entries} />
            <.input_panel typed={@typed} />
            <.status_panel />
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :scripts, :list, required: true
  attr :enabled_count, :integer, required: true

  defp scripts_panel(assigns) do
    ~H"""
    <.panel id="panel-scripts" label="scripts" body_class="overflow-y-auto" class="min-h-0 flex-1">
      <:actions>
        <.badge>{@enabled_count} / {length(@scripts)} on</.badge>
      </:actions>

      <.action_row
        :for={script <- @scripts}
        label={script.id}
        description={script.name}
        selected={script.enabled}
        phx-click="toggle"
        phx-value-id={script.id}
      >
        <:leading>
          <.status_dot variant={if script.enabled, do: :online, else: :neutral} />
        </:leading>
        <:action>
          <.status_pill variant={stability_variant(script.stability)}>
            {script.stability}
          </.status_pill>
        </:action>
      </.action_row>
    </.panel>
    """
  end

  # Last two segments — "myelin-0.2.0/priv/scripts" reads; the release prefix in
  # front of it does not.
  defp path_tail(dir) do
    dir |> Path.split() |> Enum.take(-2) |> Path.join()
  end

  defp stability_variant(:stable), do: :default
  defp stability_variant(:beta), do: :modified
  defp stability_variant(:app), do: :open
  defp stability_variant(_other), do: :neutral

  attr :idle, :any, required: true
  attr :label, :string, required: true

  defp settings_panel(assigns) do
    ~H"""
    <.panel id="panel-settings" label="settings · restart cog to apply" class="shrink-0">
      <div class="grid grid-cols-2 gap-3">
        <form id="screensaver-idle" phx-change="set_idle">
          <.text_input
            type="number"
            name="idle"
            value={@idle}
            label="screensaver idle · s"
            min="1"
            inputmode="numeric"
          />
        </form>
        <form id="branding-label" phx-change="set_label">
          <.text_input name="label" value={@label} label="branding label" />
        </form>
      </div>
    </.panel>
    """
  end

  attr :typed, :map, required: true

  defp input_panel(assigns) do
    ~H"""
    <.panel id="panel-input" label="input · what the keyboard writes into" class="shrink-0">
      <%!--
        The id matters: a Cog restart reconnects the LiveView, and form recovery
        is what keeps whatever was typed from vanishing at the moment you were
        testing it.
      --%>
      <form id="probe-fields" phx-change="typed" class="grid grid-cols-4 gap-3">
        <.text_input name="text" placeholder="letters" label="text" />
        <.text_input
          type="number"
          name="number"
          placeholder="123"
          label="number · keypad"
          inputmode="numeric"
        />
        <.text_input type="email" name="email" placeholder="a@b.c" label="email" />
        <.select
          name="choice"
          label="select"
          prompt="pick one"
          options={[{"de", "de"}, {"en", "en"}]}
        />
      </form>

      <div class="mt-3 flex items-center gap-2 border-t border-border pt-3">
        <.caps_label>received</.caps_label>
        <span class="truncate font-mono text-xs text-fg-muted">
          {if @typed == %{}, do: "—", else: inspect(@typed)}
        </span>
      </div>
    </.panel>
    """
  end

  attr :entries, :list, required: true

  defp events_panel(assigns) do
    ~H"""
    <.panel
      id="panel-events"
      label="events from scripts"
      class="min-h-0 flex-1"
      body_class="flex flex-col min-h-0 p-3"
    >
      <:actions>
        <.button variant={:ghost} phx-click="clear_log" id="clear-log">clear</.button>
      </:actions>

      <div class="mb-3 flex shrink-0 flex-wrap gap-2">
        <.button
          :for={event <- pushable()}
          size={:touch}
          variant={:cta}
          phx-click="push"
          phx-value-event={event}
          class="text-xs"
        >
          {event}
        </.button>
      </div>

      <div class="min-h-0 flex-1 overflow-y-auto">
        <.empty_state :if={@entries == []} title="nothing yet">
          Switch a script on, or wait for the screensaver. What a script announces
          with <code>ctx.emit</code> arrives here.
        </.empty_state>

        <.event_list :if={@entries != []}>
          <.event_item
            :for={entry <- @entries}
            dot={:success}
            time={Calendar.strftime(entry.at, "%H:%M:%S")}
          >
            <span class="font-mono text-xs text-fg">{entry.name}</span>
            <span :if={entry.params != %{}} class="truncate font-mono text-2xs text-fg-subtle">
              {inspect(entry.params)}
            </span>
          </.event_item>
        </.event_list>
      </div>
    </.panel>
    """
  end

  defp status_panel(assigns) do
    assigns =
      assign(assigns,
        available: Myelin.available?(),
        path: Scripts.search_path()
      )

    ~H"""
    <.panel id="panel-status" label="handed to cog" class="shrink-0">
      <.kv_list>
        <:item label="extension">
          <.status_dot variant={if @available, do: :online, else: :warning} />
          <span class="ml-2">{if @available, do: "loaded", else: "not built · host"}</span>
        </:item>
        <:item label="myelin_path">
          <%!--
            Tail only. The full path is 80 characters of release directory that
            tells you nothing, and the part that matters — which directory wins —
            is at the end. The whole thing is in the title attribute.
          --%>
          <div class="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-0.5">
            <span
              :for={{dir, index} <- Enum.with_index(@path)}
              title={dir}
              class="whitespace-nowrap"
            >
              <span class="text-fg-subtle">{index}</span> {path_tail(dir)}
            </span>
          </div>
        </:item>
        <:item label="foreign page">
          <%!-- inline-flex + min-h-11: a link is a tap target like any other. --%>
          <%!--
            Text in fg, not in accent: #ff3300 on white measures 3.67:1, under AA
            for 12 px, and this panel is read under workshop lighting. The accent
            stays on the icon, where contrast is not a legibility question.
          --%>
          <a
            href="http://localhost:4001/"
            class="inline-flex min-h-11 items-center gap-1.5 text-fg underline decoration-accent decoration-2 underline-offset-2"
          >
            <.icon name="lucide:external-link" class="size-3.5" /> localhost:4001 · not trusted
          </a>
        </:item>
      </.kv_list>
    </.panel>
    """
  end
end
