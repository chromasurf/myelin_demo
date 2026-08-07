defmodule MyelinDemo.Scripts do
  @moduledoc """
  What is on the search path, and switching one on or off.

  The list is read from the same directories the extension scans — `Myelin.script_path/1`
  is the source of truth, not a hard-coded roster — so a script dropped into
  `/data/myelin` over `scp` shows up here without a rebuild.

  Switching is `Application.put_env/3` plus a Cog restart, because myelin reads
  its configuration once when the web process starts. That is a documented
  limitation, not a shortcoming to work around: this module is the shape a
  device-side switch has to take because of it.
  """

  # Both claim the top edge of the screen. Running them together is not an error
  # myelin will catch — the two bars simply sit on top of each other — so the
  # harness prevents it here.
  @exclusive [["navbar", "statusbar"]]

  # The two myelin calls stable; the other seven bundled ones say "Beta" in their
  # own header.
  @stable ~w(keyboard screensaver)

  @doc """
  Every script on the search path, as `%{id:, name:, description:, dir:, from:}`.

  Sorted so the two stable ones lead, then the app's own, then the rest
  alphabetically. Later directories on the search path win, matching the
  extension's own rule.
  """
  def available do
    search_path()
    |> Enum.flat_map(&scripts_in/1)
    # Later wins, so a script copied into this app replaces the bundled one.
    |> Map.new(fn script -> {script.id, script} end)
    |> Map.values()
    |> Enum.sort_by(&sort_key/1)
  end

  @doc "The search path handed to Cog, in order."
  def search_path do
    Myelin.script_path(extra: extra_dirs())
  end

  @doc """
  Directories beyond the bundled ones, in the order the extension should scan them.

  This app's own scripts first, then the writable partition — later wins, so a
  file dropped into `/data/myelin` over `scp` overrides the one built into the
  firmware, which is the point of having it on the path at all.

  Note this does not go through `config :myelin, extra_dirs:`. That list is
  consulted *before* `:extra`, so `/data/myelin` configured there would land
  ahead of this app's `priv/myelin` rather than behind it — the wrong way round
  for iterating on a device.
  """
  def extra_dirs do
    [Application.app_dir(:myelin_demo, "priv/myelin"), "/data/myelin"]
  end

  @doc "The `scripts` map as myelin will read it."
  def configured do
    Application.get_env(:myelin, :scripts, %{})
  end

  def enabled?(id) do
    case Map.get(configured(), id) do
      %{enabled: enabled} -> !!enabled
      %{"enabled" => enabled} -> !!enabled
      _other -> false
    end
  end

  @doc """
  Flip one script. Returns the new `scripts` map.

  Restarting Cog is deliberately *not* part of this — the caller decides when,
  because the restart tears down the very page that asked for it. The LiveView
  schedules it a moment later so its own update reaches the browser first.
  """
  def toggle(id) do
    enable(id, not enabled?(id))
  end

  def enable(id, enabled?) do
    scripts =
      configured()
      |> Map.put_new(id, %{})
      |> Map.update!(id, &put_enabled(&1, enabled?))
      |> disable_conflicts(id, enabled?)

    Application.put_env(:myelin, :scripts, scripts)

    scripts
  end

  @doc """
  The whole map with both key levels as strings — what myelin will read.

  `configured/0` may hold either spelling at either level, and comparing two of
  those to see what has changed since the last restart needs one shape.
  """
  def snapshot do
    Map.new(configured(), fn {id, settings} -> {to_string(id), normalize_keys(settings)} end)
  end

  @doc "Settings of one script, for showing what a script will be handed."
  def settings(id) do
    Map.get(snapshot(), to_string(id), %{})
  end

  @doc "Change a single setting of a script. Restarting Cog is the caller's call."
  def put_setting(id, key, value) do
    scripts =
      configured()
      |> Map.put_new(id, %{})
      |> Map.update!(id, fn settings ->
        settings |> normalize_keys() |> Map.put(to_string(key), value)
      end)

    Application.put_env(:myelin, :scripts, scripts)

    scripts
  end

  @doc """
  Drop one setting, so the script's own default applies again.

  Not the same as writing that default: what this page shows is the
  configuration myelin will read, and it should carry what was chosen and
  nothing else.
  """
  def delete_setting(id, key) do
    scripts =
      case Map.fetch(configured(), id) do
        {:ok, settings} ->
          Map.put(configured(), id, settings |> normalize_keys() |> Map.delete(to_string(key)))

        :error ->
          configured()
      end

    Application.put_env(:myelin, :scripts, scripts)

    scripts
  end

  defp put_enabled(settings, enabled?) do
    settings |> normalize_keys() |> Map.put("enabled", enabled?)
  end

  # `config :myelin` accepts atom or string keys and myelin normalizes both. Here
  # they have to be one thing, or toggling a script configured with atom keys
  # would add a second, string-keyed "enabled" beside the first.
  defp normalize_keys(settings) when is_map(settings) do
    Map.new(settings, fn {key, value} -> {to_string(key), value} end)
  end

  defp normalize_keys(settings) when is_list(settings) do
    Map.new(settings, fn {key, value} -> {to_string(key), value} end)
  end

  defp disable_conflicts(scripts, _id, false), do: scripts

  defp disable_conflicts(scripts, id, true) do
    @exclusive
    |> Enum.filter(&(id in &1))
    |> Enum.flat_map(& &1)
    |> Enum.reject(&(&1 == id))
    |> Enum.reduce(scripts, fn other, acc ->
      if Map.has_key?(acc, other) do
        Map.update!(acc, other, &put_enabled(&1, false))
      else
        acc
      end
    end)
  end

  defp scripts_in(dir) do
    case File.ls(dir) do
      {:ok, entries} ->
        entries
        |> Enum.sort()
        |> Enum.map(&{&1, Path.join(dir, &1)})
        |> Enum.filter(fn {_id, path} -> File.dir?(path) end)
        |> Enum.flat_map(fn {id, path} -> read_manifest(id, path, dir) end)

      {:error, _reason} ->
        # A search path entry that does not exist is normal: /data/myelin is only
        # there once someone has copied a script onto the device.
        []
    end
  end

  defp read_manifest(id, path, dir) do
    with {:ok, body} <- File.read(Path.join(path, "manifest.json")),
         {:ok, manifest} <- decode(body) do
      [
        %{
          id: id,
          name: Map.get(manifest, "name", id),
          description: Map.get(manifest, "description", ""),
          dir: path,
          from: origin(dir),
          stability: stability(id, origin(dir))
        }
      ]
    else
      _error -> []
    end
  end

  # Two of the bundled scripts are stable; the other seven say "Beta" in their own
  # header. Anything from this app or from /data is ours, not myelin's, so it
  # gets its origin as the label instead.
  defp stability(id, :bundled) when id in @stable, do: :stable
  defp stability(_id, :bundled), do: :beta
  defp stability(_id, origin), do: origin

  # myelin encodes its configuration with :json for the same reason it is used
  # here: it arrived in OTP 27 and needs no dependency.
  defp decode(body) do
    {:ok, :json.decode(body)}
  rescue
    _error -> :error
  end

  defp origin(dir) do
    cond do
      dir == Myelin.bundled_dir() -> :bundled
      String.starts_with?(dir, "/data/") -> :data
      true -> :app
    end
  end

  defp sort_key(%{id: id, from: from}) do
    rank =
      cond do
        id in @stable -> 0
        from == :app -> 1
        from == :data -> 2
        true -> 3
      end

    {rank, id}
  end
end
