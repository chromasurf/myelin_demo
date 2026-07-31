defmodule MyelinDemoWeb.DemoLive do
  @moduledoc """
  The harness. Four blocks, each aimed at one thing myelin claims to do.

  Nothing here is decoration: the input fields are what a keyboard is tested
  against, the event log is the receiving end of `ctx.emit`, the buttons are the
  sending end of `push_event`, and the status block shows what the firmware
  actually handed to Cog rather than what the configuration says.
  """
  use Phoenix.LiveView

  alias MyelinDemo.{EventLog, Kiosk, Scripts}

  # Cog reloads the page when it restarts, so the update announcing the change
  # has to be on the wire before the restart begins.
  @restart_delay 200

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
      idle: Scripts.settings("screensaver")["idle"] || 120,
      label: Scripts.settings("branding")["label"] || "myelin"
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto flex min-h-full max-w-[1280px] flex-col gap-4 p-4">
      <header class="flex items-baseline justify-between border-b border-zinc-800 pb-2">
        <h1 class="font-mono text-lg font-semibold">myelin demo</h1>
        <span class="font-mono text-xs text-zinc-500">
          {length(@scripts)} scripts on the search path
        </span>
      </header>

      <.no_extension_notice :if={!Myelin.available?()} />

      <div class="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <div class="flex flex-col gap-4">
          <.scripts_block scripts={@scripts} restarting={@restarting} idle={@idle} label={@label} />
          <.inputs_block typed={@typed} />
        </div>

        <div class="flex flex-col gap-4">
          <.events_block entries={@entries} />
          <.status_block scripts={@scripts} />
        </div>
      </div>
    </div>
    """
  end

  defp no_extension_notice(assigns) do
    ~H"""
    <section class="rounded-lg border border-amber-700/60 bg-amber-950/40 p-3">
      <h2 class="mb-1 font-mono text-sm font-semibold text-amber-300">
        No script is running on this page
      </h2>

      <p class="mb-2 font-mono text-[11px] leading-relaxed text-amber-100/80">
        Expected, and not fixable here. myelin's loader is a WPE WebKit web
        process extension: it is cross-compiled against a Nerves system's headers
        and <code>dlopen</code>ed by Cog. On <code>MIX_TARGET=host</code> the
        native build is skipped and there is no Cog to load it into, so the
        onscreen keyboard, the screensaver and the branding badge appear on the
        device and nowhere else. The switches below still write the configuration
        Cog will be handed — you can watch <code>MYELIN_CONFIG</code> change.
      </p>

      <div class="grid grid-cols-1 gap-2 font-mono text-[11px] sm:grid-cols-2">
        <div>
          <div class="mb-1 text-emerald-400">what this page does test</div>
          <ul class="space-y-0.5 text-zinc-400">
            <li>· the LiveView bridge, both directions</li>
            <li>· the search path and MYELIN_CONFIG</li>
            <li>· the asset pipeline — <code>mix assets.build</code></li>
            <li>· the script bundle — <code>mix test</code></li>
          </ul>
        </div>
        <div>
          <div class="mb-1 text-amber-400">what needs the device</div>
          <ul class="space-y-0.5 text-zinc-400">
            <li>· every script, all nine of them</li>
            <li>· injection, and myelin's own logging</li>
            <li>· the trust boundary on :4001</li>
            <li>· touch, rotation, the panel</li>
          </ul>
        </div>
      </div>

      <p class="mt-2 font-mono text-[11px] text-zinc-500">
        The bridge does work here. Paste this into the browser console and it
        appears in the event log — the same call <code>ctx.emit</code> makes:
      </p>
      <pre class="mt-1 overflow-x-auto rounded bg-zinc-950 p-2 font-mono text-[10px] text-zinc-300">{bridge_snippet()}</pre>
    </section>
    """
  end

  # Out of the template because HEEx reads `{` as interpolation, and this snippet
  # is mostly braces.
  defp bridge_snippet do
    ~S|liveSocket.js().push(document.querySelector("[data-phx-main]"), "myelin:hello:host", {value: {}})|
  end

  attr :scripts, :list, required: true
  attr :restarting, :boolean, required: true
  attr :idle, :any, required: true
  attr :label, :string, required: true

  defp scripts_block(assigns) do
    ~H"""
    <section class="rounded-lg border border-zinc-800 bg-zinc-900/50 p-3">
      <div class="mb-2 flex items-center justify-between">
        <h2 class="font-mono text-sm font-semibold text-zinc-300">Scripts</h2>
        <div class="flex items-center gap-2">
          <span :if={@restarting} class="font-mono text-xs text-amber-400">restarting cog…</span>
          <button
            phx-click="restart_cog"
            class="min-h-11 rounded border border-zinc-700 px-3 font-mono text-xs hover:bg-zinc-800"
          >
            restart cog
          </button>
        </div>
      </div>

      <p class="mb-2 font-mono text-[11px] leading-snug text-zinc-500">
        Manifests and configuration are read once, when Cog's web process starts —
        so every change here restarts the browser.
      </p>

      <ul class="grid grid-cols-1 gap-1 sm:grid-cols-2">
        <li :for={script <- @scripts}>
          <button
            phx-click="toggle"
            phx-value-id={script.id}
            class={[
              "flex min-h-11 w-full items-center gap-2 rounded px-2 text-left font-mono text-xs",
              script.enabled && "bg-emerald-500/15 text-emerald-300",
              !script.enabled && "text-zinc-400 hover:bg-zinc-800"
            ]}
            title={script.description}
          >
            <span class={[
              "inline-block size-3 shrink-0 rounded-sm border",
              script.enabled && "border-emerald-400 bg-emerald-400",
              !script.enabled && "border-zinc-600"
            ]} />
            <span class="truncate">{script.id}</span>
            <span :if={script.from != :bundled} class="ml-auto shrink-0 text-[10px] text-sky-400">
              {script.from}
            </span>
          </button>
        </li>
      </ul>

      <div class="mt-3 grid grid-cols-2 gap-2 border-t border-zinc-800 pt-3">
        <form id="screensaver-idle" phx-change="set_idle" class="flex flex-col gap-1">
          <label class="font-mono text-[11px] text-zinc-500">screensaver idle (s)</label>
          <input
            type="number"
            name="idle"
            value={@idle}
            min="1"
            class="min-h-11 rounded border border-zinc-700 bg-zinc-950 px-2 font-mono text-xs"
          />
        </form>
        <form id="branding-label" phx-change="set_label" class="flex flex-col gap-1">
          <label class="font-mono text-[11px] text-zinc-500">branding label</label>
          <input
            type="text"
            name="label"
            value={@label}
            class="min-h-11 rounded border border-zinc-700 bg-zinc-950 px-2 font-mono text-xs"
          />
        </form>
      </div>
    </section>
    """
  end

  attr :typed, :map, required: true

  defp inputs_block(assigns) do
    ~H"""
    <section class="rounded-lg border border-zinc-800 bg-zinc-900/50 p-3">
      <h2 class="mb-2 font-mono text-sm font-semibold text-zinc-300">Input</h2>
      <p class="mb-2 font-mono text-[11px] leading-snug text-zinc-500">
        A numeric field must bring up the keypad, the others the letters. What
        arrives below is proof the keyboard wrote through the native value setter.
      </p>

      <!--
        The id is not cosmetic here. A Cog restart reconnects the LiveView, and
        form recovery is what keeps whatever was typed with the onscreen keyboard
        from vanishing at exactly the moment you were testing it.
      -->
      <form id="probe-fields" phx-change="typed" class="grid grid-cols-2 gap-2">
        <input type="text" name="text" placeholder="text" class={input_class()} />
        <input type="number" name="number" placeholder="number" class={input_class()} />
        <input type="email" name="email" placeholder="email" class={input_class()} />
        <input type="password" name="password" placeholder="password" class={input_class()} />
        <select name="choice" class={input_class()}>
          <option value="">select…</option>
          <option value="de">de</option>
          <option value="en">en</option>
        </select>
        <textarea name="area" placeholder="textarea" rows="1" class={input_class()}></textarea>
      </form>

      <pre class="mt-2 overflow-x-auto rounded bg-zinc-950 p-2 font-mono text-[11px] text-zinc-400">{inspect(@typed, pretty: true)}</pre>

      <a
        href="http://localhost:4001/"
        class="mt-2 inline-block font-mono text-xs text-sky-400 underline"
      >
        → the foreign page on :4001 (not a trusted origin)
      </a>
    </section>
    """
  end

  attr :entries, :list, required: true

  defp events_block(assigns) do
    ~H"""
    <section class="rounded-lg border border-zinc-800 bg-zinc-900/50 p-3">
      <div class="mb-2 flex items-center justify-between">
        <h2 class="font-mono text-sm font-semibold text-zinc-300">
          Events from scripts
        </h2>
        <button
          phx-click="clear_log"
          class="min-h-11 rounded border border-zinc-700 px-3 font-mono text-xs hover:bg-zinc-800"
        >
          clear
        </button>
      </div>

      <div class="mb-2 flex flex-wrap gap-1">
        <button
          :for={event <- ~w(screensaver:show screensaver:hide branding:refresh)}
          phx-click="push"
          phx-value-event={event}
          class="min-h-11 rounded border border-sky-800 px-2 font-mono text-[11px] text-sky-300 hover:bg-sky-950"
        >
          push {event}
        </button>
      </div>

      <ol class="max-h-64 overflow-y-auto font-mono text-[11px]">
        <li :if={@entries == []} class="py-1 text-zinc-600">
          nothing yet — switch a script on, or wait for the screensaver
        </li>
        <li
          :for={entry <- @entries}
          class="flex gap-2 border-b border-zinc-800/60 py-1 last:border-0"
        >
          <span class="shrink-0 text-zinc-600">{time(entry.at)}</span>
          <span class="shrink-0 text-emerald-400">{entry.name}</span>
          <span :if={entry.params != %{}} class="truncate text-zinc-500">
            {inspect(entry.params)}
          </span>
        </li>
      </ol>
    </section>
    """
  end

  attr :scripts, :list, required: true

  defp status_block(assigns) do
    assigns =
      assign(assigns,
        available: Myelin.available?(),
        extension: Myelin.extension_path(),
        path: Scripts.search_path(),
        config: Myelin.config()
      )

    ~H"""
    <section class="rounded-lg border border-zinc-800 bg-zinc-900/50 p-3">
      <h2 class="mb-2 font-mono text-sm font-semibold text-zinc-300">
        What the firmware handed to Cog
      </h2>

      <dl class="grid grid-cols-[auto_1fr] gap-x-3 gap-y-1 font-mono text-[11px]">
        <dt class="text-zinc-500">available?</dt>
        <dd class={if @available, do: "text-emerald-400", else: "text-amber-400"}>
          {@available}
          <span :if={!@available} class="text-zinc-500">
            — expected on MIX_TARGET=host, the native build is skipped there
          </span>
        </dd>

        <dt class="text-zinc-500">extension</dt>
        <dd class="truncate text-zinc-400">{@extension}</dd>

        <dt class="text-zinc-500">MYELIN_PATH</dt>
        <dd class="text-zinc-400">
          <div :for={{dir, index} <- Enum.with_index(@path)} class="truncate">
            <span class="text-zinc-600">{index}</span>
            {dir}
          </div>
        </dd>

        <dt class="text-zinc-500">MYELIN_CONFIG</dt>
        <dd>
          <pre class="overflow-x-auto text-zinc-400">{inspect(@config, pretty: true)}</pre>
        </dd>
      </dl>
    </section>
    """
  end

  defp input_class do
    "min-h-11 rounded border border-zinc-700 bg-zinc-950 px-2 font-mono text-xs placeholder:text-zinc-600"
  end

  defp time(%DateTime{} = at) do
    Calendar.strftime(at, "%H:%M:%S")
  end
end
