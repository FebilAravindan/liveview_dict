defmodule Olam.FastDictCache do
  @moduledoc """
  In-memory dictionary index, loaded once at boot and read concurrently.

  Entries live in a single `:ordered_set` keyed by `{downcased_headword, row_index}`,
  one object per row of `priv/csv/enml`. The row index keeps keys unique for
  headwords that appear more than once, and preserves file order within a headword.

  Ordering is what makes prefix search cheap: every key sharing a prefix is
  contiguous, so a search walks forward from the prefix and stops at the first key
  that no longer matches, touching only the rows it returns rather than the whole
  table.
  """

  use GenServer

  @table_name :nila_dict_cache
  @default_limit 5

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, [], name: __MODULE__)
  end

  @doc """
  Looks up the first entry whose headword matches exactly, ignoring case.
  """
  def get_exact(english_word) do
    word = String.downcase(english_word)

    case :ets.next(@table_name, {word, -1}) do
      {^word, _index} = key ->
        [{_, entry}] = :ets.lookup(@table_name, key)
        {:ok, entry}

      _ ->
        {:not_found}
    end
  end

  @doc """
  Returns every entry whose headword matches exactly, ignoring case, in file order.

  Returns `{:error, :cache_not_ready}` if the table does not exist yet, and `[]`
  if the word is not in the dictionary.
  """
  def get_all(english_word) do
    if :ets.whereis(@table_name) == :undefined do
      {:error, :cache_not_ready}
    else
      english_word
      |> String.downcase()
      |> walk_exact()
    end
  end

  @doc """
  Returns the distinct headwords whose downcased form starts with `prefix`,
  in file order, with the casing they carry in the data file.

  Returns `{:error, :cache_not_ready}` if the table does not exist yet.
  """
  def prefix_headwords(prefix) do
    if :ets.whereis(@table_name) == :undefined do
      {:error, :cache_not_ready}
    else
      prefix
      |> String.downcase()
      |> walk_prefix()
      |> Enum.map(& &1.english_entry)
      |> Enum.uniq()
    end
  end

  @doc """
  Returns up to `limit` headwords whose downcased form starts with `prefix`,
  each paired with all of its entries, ranked by fuzzy closeness to the query.

  Returns `{:error, :cache_not_ready}` if the table does not exist yet.
  """
  def search_prefix(prefix, limit \\ @default_limit) do
    if :ets.whereis(@table_name) == :undefined do
      {:error, :cache_not_ready}
    else
      prefix
      |> String.downcase()
      |> walk_prefix()
      |> Enum.group_by(& &1.english_entry)
      |> Seqfuzz.filter(prefix, fn {english_entry, _entries} -> english_entry end)
      |> Enum.take(limit)
    end
  end

  # Walks forward from the first key that could match, stopping at the first key
  # whose headword no longer starts with the prefix. Because the table is ordered,
  # everything in between is a match and nothing after it can be.
  defp walk_prefix(prefix) do
    @table_name
    |> :ets.next({prefix, -1})
    |> collect(prefix, [])
  end

  defp collect(:"$end_of_table", _prefix, acc), do: Enum.reverse(acc)

  defp collect({word, _index} = key, prefix, acc) do
    if String.starts_with?(word, prefix) do
      [{_, entry}] = :ets.lookup(@table_name, key)
      collect(:ets.next(@table_name, key), prefix, [entry | acc])
    else
      Enum.reverse(acc)
    end
  end

  # Walks the run of keys sharing one exact headword. Same trick as
  # `walk_prefix/1`: the ordered table keeps a headword's rows contiguous, so the
  # walk stops at the first key that is a different word.
  defp walk_exact(word) do
    @table_name
    |> :ets.next({word, -1})
    |> collect_exact(word, [])
  end

  defp collect_exact(:"$end_of_table", _word, acc), do: Enum.reverse(acc)

  defp collect_exact({word, _index} = key, word, acc) do
    [{_, entry}] = :ets.lookup(@table_name, key)
    collect_exact(:ets.next(@table_name, key), word, [entry | acc])
  end

  defp collect_exact(_key, _word, acc), do: Enum.reverse(acc)

  @impl true
  def init(_) do
    :ets.new(@table_name, [
      :named_table,
      :ordered_set,
      :protected,
      read_concurrency: true,
      write_concurrency: false
    ])

    load_index()

    {:ok, %{}}
  end

  defp load_index do
    csv_path()
    |> File.stream!()
    |> Olam.DictCSV.parse_stream()
    |> Stream.with_index()
    |> Enum.each(fn {[english, pos, malayalam], index} ->
      entry = %{
        english_entry: english,
        part_of_speech: pos,
        malayalam_definition: malayalam
      }

      :ets.insert(@table_name, {{String.downcase(english), index}, entry})
    end)
  end

  defp csv_path, do: Application.app_dir(:nila, "priv/csv/enml")
end
