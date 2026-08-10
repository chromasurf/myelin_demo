defmodule MyelinDemo.Scripts do
  @exclusive [["navbar", "statusbar"]]
  @stable ~w(keyboard screensaver)

  @doc """
  Every script on the search path, as `%{id:, name:, description:, dir:, from:}`.
  """
  def available do
    search_path()
    |> Enum.flat_map(&scripts_in/1)
    |> Map.new(fn script -> {script.id, script} end)
    |> Map.values()
    |> Enum.sort_by(&sort_key/1)
  end

  def search_path do
    Myelin.script_path(extra: extra_dirs())
  end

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

  def snapshot do
    Map.new(configured(), fn {id, settings} -> {to_string(id), normalize_keys(settings)} end)
  end

  def settings(id) do
    Map.get(snapshot(), to_string(id), %{})
  end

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

  defp stability(id, :bundled) when id in @stable, do: :stable
  defp stability(_id, :bundled), do: :beta
  defp stability(_id, origin), do: origin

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
