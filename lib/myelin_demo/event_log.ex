defmodule MyelinDemo.EventLog do
  @moduledoc """
  A ring buffer of the `myelin:*` events scripts have pushed, kept outside the
  LiveView process.

  The reason it is not simply an assign: switching a script on restarts Cog, Cog
  reloads the page, and the LiveView process that held the log is gone. A log
  that empties itself every time you change something is no use to a harness
  whose whole job is changing things. Living here, it survives the reconnect and
  even records what arrived while the browser was restarting.
  """
  use GenServer

  @max_entries 60
  @topic "myelin:events"

  defstruct entries: [], seq: 0

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Subscribe to be told about new entries. The LiveView calls this on mount."
  def subscribe do
    Phoenix.PubSub.subscribe(MyelinDemo.PubSub, @topic)
  end

  @doc """
  Record an event a script pushed.

  A cast, because this sits on the path of every event a script emits and a
  script must never be able to block on the application being ready.
  """
  def record(name, params) do
    GenServer.cast(__MODULE__, {:record, name, params})
  end

  @doc "Newest first."
  def entries do
    GenServer.call(__MODULE__, :entries)
  end

  def clear do
    GenServer.call(__MODULE__, :clear)
  end

  @impl true
  def init(_opts), do: {:ok, %__MODULE__{}}

  @impl true
  def handle_cast({:record, name, params}, state) do
    entry = %{
      seq: state.seq + 1,
      name: name,
      params: unwrap(params),
      at: DateTime.utc_now()
    }

    entries = Enum.take([entry | state.entries], @max_entries)
    Phoenix.PubSub.broadcast(MyelinDemo.PubSub, @topic, {:myelin_event, entry})

    {:noreply, %{state | entries: entries, seq: entry.seq}}
  end

  @impl true
  def handle_call(:entries, _from, state), do: {:reply, state.entries, state}

  @impl true
  def handle_call(:clear, _from, state) do
    Phoenix.PubSub.broadcast(MyelinDemo.PubSub, @topic, :myelin_events_cleared)
    {:reply, :ok, %{state | entries: []}}
  end

  # `ctx.emit` pushes through liveSocket.js().push, which wraps the payload in
  # %{"value" => …}. Unwrapping it here keeps the display showing what the script
  # actually passed rather than the transport's envelope.
  defp unwrap(nil), do: %{}

  defp unwrap(%{"value" => value} = params) when is_map(value) do
    params |> Map.delete("value") |> Map.merge(value)
  end

  defp unwrap(params), do: params
end
