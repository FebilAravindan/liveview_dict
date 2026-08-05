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
end
