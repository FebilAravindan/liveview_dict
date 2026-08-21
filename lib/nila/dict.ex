defmodule Olam.Dict do
  @moduledoc """
  Dictionary search interface.

  Returns `{headword, entries}` tuples, at most five, ranked by fuzzy closeness
  to the query. `OlamWeb.HomeLive` and `home_live.html.heex` both depend on that
  shape; `test/nila/dict_test.exs` pins it.
  """

  @doc """
  Searches English headwords by prefix, with fuzzy ranking.
  """
  def search(%{"query" => ""}), do: []

  def search(%{"query" => word}) do
    case Olam.FastDictCache.search_prefix(word) do
      {:error, :cache_not_ready} -> []
      results -> results
    end
  end

  # Senses a reader expects first, in this order. Any other code sorts after
  # these, most meanings first.
  @sense_order ~w({n} {v} {a} {adv})

  @default_related 4

  @doc """
  Returns every meaning of one exact headword, grouped by part of speech.

  `OlamWeb.WordLive` and the word page template depend on this shape;
  `test/nila/dict_word_test.exs` pins it. Matching ignores case, and the
  returned `:headword` carries the casing from the data file rather than the
  caller's, so `/word/LOVE` still renders "Love".
  """
  def get_word(word) when is_binary(word) do
    case Olam.FastDictCache.get_all(word) do
      {:error, :cache_not_ready} -> :not_found
      [] -> :not_found
      entries -> {:ok, build_entry(entries)}
    end
  end

  @doc """
  Returns up to `limit` other headwords starting with `word`.

  Shorter headwords first, then alphabetical, so the nearest inflections lead.
  Returns `[]` when the word has no prefix siblings, which is the signal for the
  related-words section to hide rather than render empty.
  """
  def related(word, limit \\ @default_related) when is_binary(word) do
    case Olam.FastDictCache.prefix_headwords(word) do
      {:error, :cache_not_ready} ->
        []

      headwords ->
        target = String.downcase(word)

        headwords
        |> Enum.reject(&(String.downcase(&1) == target))
        |> Enum.sort_by(&{String.length(&1), &1})
        |> Enum.take(limit)
    end
  end

  defp build_entry([first | _] = entries) do
    senses =
      entries
      |> Enum.group_by(& &1.part_of_speech, & &1.malayalam_definition)
      |> Enum.map(&build_sense/1)
      |> Enum.sort_by(&sense_rank/1)

    %{headword: first.english_entry, total: length(entries), senses: senses}
  end

  defp build_sense({code, glosses}) do
    # The data carries no sense ranking and file order is effectively random, so
    # shortest first is what puts single-word equivalents above descriptions.
    ordered = Enum.sort_by(glosses, &String.length/1)

    %{
      code: code,
      label_ml: Olam.PartOfSpeech.label_ml(code),
      label_en: Olam.PartOfSpeech.label_en(code),
      count: length(ordered),
      glosses: ordered
    }
  end

  defp sense_rank(%{code: code, count: count}) do
    case Enum.find_index(@sense_order, &(&1 == code)) do
      nil -> {1, -count, code}
      index -> {0, index, code}
    end
  end
end
