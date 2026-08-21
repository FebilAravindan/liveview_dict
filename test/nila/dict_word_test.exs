defmodule Olam.DictWordTest do
  use ExUnit.Case, async: true

  @moduledoc """
  Contract for the word-detail reads behind `/word/:word` (SPEC.md §10).

  `search/1` is pinned separately in `dict_test.exs`; these two functions are
  additive and must not change it. `OlamWeb.WordLive` depends on the shapes here.
  """

  # "Love" is the reference word in the Pencil design (node KEWU6). It has 25
  # rows in priv/csv/enml: 18 {n} and 7 {v}.
  @word "love"
  @headword "Love"

  describe "get_word/1 return shape" do
    test "a known word returns {:ok, entry}" do
      assert {:ok, %{}} = Olam.Dict.get_word(@word)
    end

    test "the headword carries the casing from the data file, not the query" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      assert entry.headword == @headword
    end

    test "total is the number of rows for the headword" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      assert entry.total == 25
    end

    test "total equals the sum of the sense counts" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      assert entry.total == Enum.sum(Enum.map(entry.senses, & &1.count))
    end

    test "each sense count equals the number of glosses it carries" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      for sense <- entry.senses do
        assert sense.count == length(sense.glosses)
      end
    end

    test "each sense carries both script labels and a non-empty gloss list" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      for sense <- entry.senses do
        assert is_binary(sense.code)
        assert is_binary(sense.label_ml)
        assert is_binary(sense.label_en)
        assert sense.glosses != []
        assert Enum.all?(sense.glosses, &is_binary/1)
      end
    end
  end

  describe "get_word/1 grouping" do
    test "groups Love into 18 nouns and 7 verbs" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      by_code = Map.new(entry.senses, &{&1.code, &1.count})

      assert by_code == %{"{n}" => 18, "{v}" => 7}
    end

    test "labels the noun and verb senses in both scripts" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      noun = Enum.find(entry.senses, &(&1.code == "{n}"))
      verb = Enum.find(entry.senses, &(&1.code == "{v}"))

      assert noun.label_ml == "നാമം"
      assert noun.label_en == "NOUN"
      assert verb.label_ml == "ക്രിയ"
      assert verb.label_en == "VERB"
    end

    test "orders nouns ahead of verbs" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      assert Enum.map(entry.senses, & &1.code) == ["{n}", "{v}"]
    end

    test "no gloss is repeated across senses of the same word" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      all = Enum.flat_map(entry.senses, & &1.glosses)

      assert length(all) == length(Enum.uniq(all))
    end
  end

  describe "get_word/1 gloss ordering" do
    test "glosses run shortest first within a sense" do
      {:ok, entry} = Olam.Dict.get_word(@word)

      for sense <- entry.senses do
        lengths = Enum.map(sense.glosses, &String.length/1)

        assert lengths == Enum.sort(lengths),
               "expected non-decreasing lengths in #{sense.code}, got #{inspect(sense.glosses)}"
      end
    end

    test "a direct equivalent outranks a descriptive phrase" do
      # Raw file order puts the sentence-length gloss mid-list. Shortest-first
      # is what keeps സ്നേഹം above it.
      {:ok, entry} = Olam.Dict.get_word(@word)

      noun = Enum.find(entry.senses, &(&1.code == "{n}"))
      phrase = "ചില കളികളിൽ സ്കോർ ഒന്നും കിട്ടാത്ത അവസ്ഥ"

      assert "സ്നേഹം" in noun.glosses
      assert phrase in noun.glosses

      assert Enum.find_index(noun.glosses, &(&1 == "സ്നേഹം")) <
               Enum.find_index(noun.glosses, &(&1 == phrase))
    end
  end

  describe "get_word/1 lookup" do
    test "is case insensitive and returns the same entry" do
      assert Olam.Dict.get_word("love") == Olam.Dict.get_word("LOVE")
      assert Olam.Dict.get_word("love") == Olam.Dict.get_word("LoVe")
    end

    test "an unknown word returns :not_found" do
      assert Olam.Dict.get_word("zzzzzqqqqqxxxxx") == :not_found
    end

    test "an empty query returns :not_found" do
      assert Olam.Dict.get_word("") == :not_found
    end

    test "a prefix of a real word is not a match" do
      # "lov" is not a headword; only exact headwords resolve.
      assert Olam.Dict.get_word("lov") == :not_found
    end

    test "does not bleed rows from a longer headword" do
      # "Love birds" sits directly after "Love" in the ordered index.
      {:ok, entry} = Olam.Dict.get_word(@word)

      refute "ഇണക്കുരിവികൾ" in Enum.flat_map(entry.senses, & &1.glosses)
    end
  end

  describe "related/2" do
    test "returns the four prefix siblings shown in the design" do
      assert Olam.Dict.related(@word, 4) == ["Loved", "Lover", "Lovely", "Lovers"]
    end

    test "excludes the word itself" do
      refute @headword in Olam.Dict.related(@word, 10)
    end

    test "returns display casing from the data file" do
      for related <- Olam.Dict.related(@word, 4) do
        assert {:ok, _} = Olam.Dict.get_word(related)
      end
    end

    test "returns no duplicates even though headwords repeat across rows" do
      results = Olam.Dict.related(@word, 10)

      assert results == Enum.uniq(results)
    end

    test "honours the limit" do
      assert length(Olam.Dict.related(@word, 2)) == 2
      assert length(Olam.Dict.related(@word, 4)) == 4
    end

    test "orders by ascending length, then alphabetically" do
      results = Olam.Dict.related(@word, 10)
      keys = Enum.map(results, &{String.length(&1), &1})

      assert keys == Enum.sort(keys)
    end

    test "a word with no prefix siblings returns an empty list" do
      assert Olam.Dict.related("zzzzzqqqqqxxxxx", 4) == []
    end
  end
end
