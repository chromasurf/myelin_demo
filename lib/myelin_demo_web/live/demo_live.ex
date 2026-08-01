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
      <.top_bar restarting={@restarting} enabled_count={@enabled_count} scripts={@scripts} />

      <%!--
        Three lanes, as in the GitButler layout the design system takes as its
        reference: what you can change, what happened, what the firmware handed
        over. Fixed outer columns, the event stack takes the slack.
      --%>
      <div class="grid min-h-0 flex-1 grid-cols-[340px_1fr_400px] gap-3 p-3">
        <.scripts_lane scripts={@scripts} enabled_count={@enabled_count} restarting={@restarting} />
        <.events_lane entries={@entries} available={Myelin.available?()} />
        <.state_lane typed={@typed} idle={@idle} label={@label} />
      </div>
    </div>
    """
  end

  ## ─── Top bar ──────────────────────────────────────────────────────────

  attr :restarting, :boolean, required: true
  attr :enabled_count, :integer, required: true
  attr :scripts, :list, required: true

  defp top_bar(assigns) do
    ~H"""
    <header class="flex h-14 shrink-0 items-center gap-3 border-b border-border bg-bg-raised px-3">
      <.display_heading accent="demo">myelin</.display_heading>

      <%!-- Pills, the way GitButler states where you are. --%>
      <div class="ml-2 flex items-center gap-1.5">
        <.chip icon="lucide:monitor">reterminal dm</.chip>
        <.chip icon="lucide:layers">{@enabled_count} of {length(@scripts)} on</.chip>
        <.chip :if={!@restarting} icon="lucide:check" variant={:quiet}>cog running</.chip>
        <.chip :if={@restarting} icon="lucide:rotate-cw" variant={:busy}>restarting cog</.chip>
      </div>

      <div class="ml-auto flex items-center gap-2">
        <.button variant={:cta_solid} phx-click="restart_cog" id="restart-cog">
          <.icon name="lucide:rotate-cw" class="size-4" /> restart cog
        </.button>
      </div>
    </header>
    """
  end

  ## ─── Lane 1 · scripts ─────────────────────────────────────────────────

  attr :scripts, :list, required: true
  attr :enabled_count, :integer, required: true
  attr :restarting, :boolean, required: true

  defp scripts_lane(assigns) do
    ~H"""
    <.lane
      id="lane-scripts"
      name="scripts"
      subtitle="tap to switch · cog restarts"
      icon="lucide:list"
      body_class="overflow-y-auto"
    >
      <:actions>
        <.badge>{@enabled_count}/{length(@scripts)}</.badge>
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
          <.type_badge kind={script.stability} />
        </:leading>
      </.action_row>

      <:footer>
        <span class="caps">search path</span>
        <span class="ml-auto font-mono text-2xs text-fg-muted">
          {length(Scripts.search_path())} dirs
        </span>
      </:footer>
    </.lane>
    """
  end

  ## ─── Lane 2 · events ──────────────────────────────────────────────────

  attr :entries, :list, required: true
  attr :available, :boolean, required: true

  defp events_lane(assigns) do
    ~H"""
    <.lane
      id="lane-events"
      name="events from scripts"
      subtitle="ctx.emit → liveSocket.js().push"
      icon="lucide:git-commit-horizontal"
      body_class="flex flex-col min-h-0 p-3 gap-3"
    >
      <:actions>
        <.button variant={:ghost} phx-click="clear_log" id="clear-log">clear</.button>
      </:actions>

      <.hint_strip :if={!@available} id="no-extension" class="shrink-0">
        no extension on this host · scripts run on the device
      </.hint_strip>

      <div class="min-h-0 flex-1 overflow-y-auto">
        <.empty_state :if={@entries == []} title="nothing announced yet">
          What a script emits arrives here, newest first.
        </.empty_state>

        <.stack_rail :if={@entries != []}>
          <.stack_card :for={entry <- @entries} variant={:pushed}>
            <:title>
              <span class="font-mono">{entry.name}</span>
            </:title>
            <:meta>
              <span>{Calendar.strftime(entry.at, "%H:%M:%S")}</span>
              <span :if={entry.params != %{}} class="truncate">{inspect(entry.params)}</span>
            </:meta>
          </.stack_card>
        </.stack_rail>
      </div>

      <:footer>
        <span class="caps shrink-0">push to scripts</span>
        <.button
          :for={event <- pushable()}
          variant={:cta}
          phx-click="push"
          phx-value-event={event}
          class="text-xs"
        >
          {event}
        </.button>
      </:footer>
    </.lane>
    """
  end

  ## ─── Lane 3 · state ───────────────────────────────────────────────────

  attr :typed, :map, required: true
  attr :idle, :any, required: true
  attr :label, :string, required: true

  defp state_lane(assigns) do
    assigns = assign(assigns, available: Myelin.available?(), path: Scripts.search_path())

    ~H"""
    <.lane
      id="lane-state"
      name="handed to cog"
      subtitle="what the firmware actually passed"
      icon="lucide:terminal"
      body_class="overflow-y-auto p-3 space-y-3"
    >
      <%!-- What the keyboard is tested against. --%>
      <div>
        <div class="mb-2 flex items-center gap-2">
          <.caps_label>input</.caps_label>
          <span class="truncate font-mono text-2xs text-fg-muted">
            {if @typed == %{}, do: "nothing typed", else: inspect(@typed)}
          </span>
        </div>
        <form id="probe-fields" phx-change="typed" class="grid grid-cols-2 gap-2">
          <.text_input name="text" placeholder="letters" />
          <.text_input type="number" name="number" placeholder="123" inputmode="numeric" />
          <.text_input type="email" name="email" placeholder="a@b.c" />
          <.select name="choice" prompt="select" options={[{"de", "de"}, {"en", "en"}]} />
        </form>
      </div>

      <.divider variant={:dashed} />

      <%!-- Settings that reach MYELIN_CONFIG. --%>
      <div class="grid grid-cols-2 gap-2">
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

      <.divider variant={:dashed} />

      <.kv_list>
        <:item label="extension">
          <.status_dot variant={if @available, do: :online, else: :warning} />
          <span class="ml-2">{if @available, do: "loaded", else: "not built · host"}</span>
        </:item>
        <:item label="myelin_path">
          <%!--
            Tail only. The full path is 80 characters of release directory that
            says nothing, and what matters — which directory wins — is the end.
            The whole thing is in the title attribute.
          --%>
          <div class="flex min-w-0 flex-col gap-0.5">
            <span :for={{dir, index} <- Enum.with_index(@path)} title={dir} class="truncate">
              <span class="text-fg-muted">{index}</span> {path_tail(dir)}
            </span>
          </div>
        </:item>
        <:item label="foreign page">
          <a
            href="http://localhost:4001/"
            class="inline-flex min-h-11 items-center gap-1.5 text-fg underline decoration-accent decoration-2 underline-offset-2"
          >
            <.icon name="lucide:external-link" class="size-3.5" /> :4001 · not trusted
          </a>
        </:item>
      </.kv_list>
    </.lane>
    """
  end

  # Last two segments — "myelin-0.2.0/priv/scripts" reads; the release prefix in
  # front of it does not.
  defp path_tail(dir) do
    dir |> Path.split() |> Enum.take(-2) |> Path.join()
  end
end
