defmodule Olam.SearchStats do
  @moduledoc """
  Aggregate, anonymous counters for committed dictionary searches.

  Counts live in a public ETS table so recording is a lock-free
  `:ets.update_counter/4` on the caller — never a call into this process.
  Counts are flushed to a DETS file (configured at `:nila, :search_stats_file`)
  every 5 minutes and on shutdown, and hydrated back into ETS on boot, so the
  trending list survives restarts and deploys.

  Only committed searches are recorded (a result selected, or a page load with
  `?q=` that found results) — never per-keystroke suggestion queries. No IPs,
  sessions, or any per-user data are stored.
  """

  use GenServer

  @table :nila_search_stats
  @dets :nila_search_stats_dets
  @flush_interval :timer.minutes(5)

  def start_link(opts) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Increments the counter for a resolved dictionary headword.
  Normalizes to trimmed lowercase; blank words are ignored.
  """
  def record(word) when is_binary(word) do
    word = word |> String.trim() |> String.downcase()

    if word != "" and :ets.whereis(@table) != :undefined do
      :ets.update_counter(@table, word, {2, 1}, {word, 0})
    end

    :ok
  end

  def record(_), do: :ok

  @doc "Returns the `n` most-searched words as `{word, count}`, highest first."
  def top(n \\ 8) when is_integer(n) and n > 0 do
    case :ets.whereis(@table) do
      :undefined ->
        []

      _ ->
        @table
        |> :ets.tab2list()
        |> Enum.sort_by(fn {word, count} -> {-count, word} end)
        |> Enum.take(n)
    end
  end

  @doc "Synchronously persists in-memory counts to disk."
  def flush, do: GenServer.call(__MODULE__, :flush)

  @doc "Clears all counts, in memory and on disk. Intended for tests."
  def reset, do: GenServer.call(__MODULE__, :reset)

  @impl true
  def init(_opts) do
    Process.flag(:trap_exit, true)
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])

    dets = open_dets!()
    :dets.foldl(fn entry, acc -> :ets.insert(@table, entry) && acc end, :ok, dets)

    schedule_flush()
    {:ok, %{dets: dets}}
  end

  @impl true
  def handle_call(:flush, _from, state) do
    {:reply, persist(state.dets), state}
  end

  def handle_call(:reset, _from, state) do
    :ets.delete_all_objects(@table)
    :dets.delete_all_objects(state.dets)
    :dets.sync(state.dets)
    {:reply, :ok, state}
  end

  @impl true
  def handle_info(:flush, state) do
    persist(state.dets)
    schedule_flush()
    {:noreply, state}
  end

  def handle_info(_msg, state), do: {:noreply, state}

  @impl true
  def terminate(_reason, state) do
    persist(state.dets)
    :dets.close(state.dets)
    :ok
  end

  defp persist(dets) do
    :ets.foldl(fn entry, acc -> :dets.insert(dets, entry) && acc end, :ok, @table)
    :dets.sync(dets)
  end

  defp open_dets! do
    path = Application.fetch_env!(:nila, :search_stats_file)
    File.mkdir_p!(Path.dirname(path))
    {:ok, dets} = :dets.open_file(@dets, file: String.to_charlist(path), type: :set)
    dets
  end

  defp schedule_flush, do: Process.send_after(self(), :flush, @flush_interval)
end
