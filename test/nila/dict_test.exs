defmodule Olam.DictTest do
  use ExUnit.Case, async: true

  @moduledoc """
  Characterization tests for the public search contract.

  These describe what `Olam.Dict.search/1` does today, so the storage layer
  underneath it can be rewritten without changing what callers see.
  Two callers depend on this shape: `home_live.html.heex` destructures
  `{english_entry, meanings_list}`, and `OlamWeb.HomeLive.assign_seo_data/3`
  pattern matches `[{english_word, meanings_list} | _]`.
  """

  # "Tiger" has several entries in priv/csv/enml, so it covers grouping too.
  @word "tiger"
  @headword "Tiger"

  describe "search/1 return shape" do
    test "an empty query returns an empty list" do
      assert Olam.Dict.search(%{"query" => ""}) == []
    end

    test "a known word returns a non-empty list" do
      assert [_ | _] = Olam.Dict.search(%{"query" => @word})
    end

    test "every element is a {headword, entries} tuple" do
      for result <- Olam.Dict.search(%{"query" => @word}) do
        assert {headword, entries} = result
        assert is_binary(headword)
        assert is_list(entries)
        assert entries != []
      end
    end

    test "every entry carries all three fields, non-nil" do
      for {_headword, entries} <- Olam.Dict.search(%{"query" => @word}),
          entry <- entries do
        assert is_binary(entry.english_entry)
        assert is_binary(entry.part_of_speech)
        assert is_binary(entry.malayalam_definition)
      end
    end

    test "entries are grouped under their own headword" do
      for {headword, entries} <- Olam.Dict.search(%{"query" => @word}),
          entry <- entries do
        assert entry.english_entry == headword
      end
    end

    test "returns at most 5 headwords" do
      # A single letter matches thousands of rows; the cap still holds.
      assert length(Olam.Dict.search(%{"query" => "a"})) <= 5
      assert length(Olam.Dict.search(%{"query" => @word})) <= 5
    end
  end

  describe "search/1 matching" do
    test "finds an exact headword" do
      results = Olam.Dict.search(%{"query" => @word})

      assert Enum.any?(results, fn {headword, _} -> headword == @headword end)
    end

    test "is case insensitive" do
      lower = Olam.Dict.search(%{"query" => "tiger"})
      upper = Olam.Dict.search(%{"query" => "TIGER"})
      mixed = Olam.Dict.search(%{"query" => "TiGeR"})

      assert lower == upper
      assert lower == mixed
    end

    test "matches on prefix, not just whole words" do
      results = Olam.Dict.search(%{"query" => "tige"})

      assert Enum.any?(results, fn {headword, _} -> headword == @headword end)
    end

    test "a query with no prefix match returns an empty list" do
      assert Olam.Dict.search(%{"query" => "zzzzzqqqqqxxxxx"}) == []
    end

    test "once a prefix is specific enough, narrowing it further keeps the match" do
      # "Tiger" enters the top 5 at three characters and stays.
      for prefix <- ["tig", "tige", "tiger"] do
        results = Olam.Dict.search(%{"query" => prefix})
        headwords = Enum.map(results, fn {headword, _} -> headword end)

        assert @headword in headwords,
               "expected #{@headword} in results for prefix #{inspect(prefix)}, got #{inspect(headwords)}"
      end
    end

    test "short prefixes rank shorter headwords first" do
      # Ranking is by fuzzy closeness, so a 1-2 character prefix fills all 5
      # slots with short words and a longer match like "Tiger" does not appear.
      # This is intentional current behaviour, pinned so a rewrite preserves it.
      headwords =
        %{"query" => "t"}
        |> Olam.Dict.search()
        |> Enum.map(fn {headword, _} -> headword end)

      assert length(headwords) == 5
      assert Enum.all?(headwords, &(String.length(&1) <= 3))
      refute @headword in headwords
    end
  end
end
