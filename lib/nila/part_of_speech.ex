defmodule Olam.PartOfSpeech do
  @moduledoc """
  Maps the part-of-speech codes in `priv/csv/enml` to display labels.

  The file stores codes like `{n}` and `{adv}` in its `types` column. Those are
  storage detail, not something to show a reader, so every code resolves to a
  Malayalam and an English label. Codes outside this list, along with the
  file's `{-}` and `{}` placeholders, fall back to a neutral label rather than
  leaking braces into the page.
  """

  @labels %{
    "{n}" => {"നാമം", "NOUN"},
    "{v}" => {"ക്രിയ", "VERB"},
    "{a}" => {"വിശേഷണം", "ADJECTIVE"},
    "{adv}" => {"ക്രിയാവിശേഷണം", "ADVERB"},
    "{pron}" => {"സർവനാമം", "PRONOUN"},
    "{prep}" => {"ഉപസർഗ്ഗം", "PREPOSITION"},
    "{conj}" => {"സംയോജകം", "CONJUNCTION"},
    "{interj}" => {"വ്യാക്ഷേപകം", "INTERJECTION"},
    "{idm}" => {"ശൈലി", "IDIOM"},
    "{phr}" => {"പ്രയോഗം", "PHRASE"},
    "{phrv}" => {"ക്രിയാപ്രയോഗം", "PHRASAL VERB"},
    "{abbr}" => {"ചുരുക്കെഴുത്ത്", "ABBREVIATION"},
    "{propn}" => {"സംജ്ഞാനാമം", "PROPER NOUN"},
    "{pfx}" => {"പൂർവ്വപ്രത്യയം", "PREFIX"},
    "{sfx}" => {"പ്രത്യയം", "SUFFIX"},
    "{auxv}" => {"സഹായക്രിയ", "AUXILIARY VERB"}
  }

  @fallback {"മറ്റുള്ളവ", "OTHER"}

  @doc """
  Returns the Malayalam label for a part-of-speech code.
  """
  def label_ml(code), do: code |> labels() |> elem(0)

  @doc """
  Returns the English label for a part-of-speech code.
  """
  def label_en(code), do: code |> labels() |> elem(1)

  defp labels(code), do: Map.get(@labels, code, @fallback)
end
