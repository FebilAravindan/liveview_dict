defmodule OlamWeb.WordLive do
  @moduledoc """
  The word detail page at `/word/:word` (SPEC.md §10).

  This is the page search engines can index: one stable URL per headword, with
  every meaning in the first render rather than behind a search interaction.
  The top bar reuses the `SearchBar` hook so a reader can search on from here
  without a page load.
  """

  use OlamWeb, :live_view
  alias OlamWeb.SeoHelpers

  @related_limit 4

  def mount(%{"word" => word}, _session, socket) do
    case Olam.Dict.get_word(word) do
      :not_found ->
        raise OlamWeb.WordNotFoundError, message: "no dictionary entry for #{inspect(word)}"

      {:ok, entry} ->
        socket =
          socket
          |> assign(:entry, entry)
          |> assign(:related, Olam.Dict.related(entry.headword, @related_limit))
          |> assign(:meanings, [])
          |> assign_seo_data(entry)

        {:ok, socket, layout: false}
    end
  end

  # The top bar searches in place rather than navigating, same contract as
  # `OlamWeb.HomeLive`. Results link out to their own word pages.
  def handle_event("get_suggestions", %{"search" => search}, socket) do
    {:noreply, assign(socket, :meanings, Olam.Dict.search(search))}
  end

  # Enter in the search box opens the first suggestion. Searches again so a
  # submit that beats the last get_suggestions round trip still lands right.
  def handle_event("open_first", %{"search" => search}, socket) do
    case Olam.Dict.search(search) do
      [{headword, _} | _] -> {:noreply, push_navigate(socket, to: OlamWeb.WordLive.word_path(headword))}
      _ -> {:noreply, socket}
    end
  end

  # Pushed by the SearchBar hook on Escape.
  def handle_event("clear_search", _params, socket) do
    {:noreply, assign(socket, :meanings, [])}
  end

  @doc """
  Path to a word page, downcased so one headword has exactly one URL.
  """
  def word_path(headword), do: "/word/#{URI.encode(String.downcase(headword))}"

  defp assign_seo_data(socket, entry) do
    # SeoHelpers takes the flat row list that FastDictCache stores, so flatten
    # the grouped senses back into it rather than teaching it a second shape.
    rows = flat_rows(entry)

    socket
    |> assign(:page_title, SeoHelpers.word_page_title(entry.headword, rows))
    |> assign(:meta_description, SeoHelpers.word_meta_description(entry.headword, rows))
    |> assign(:canonical_url, "https://niladict.in#{word_path(entry.headword)}")
    |> assign(:structured_data, SeoHelpers.dictionary_entry_json_ld(entry.headword, rows))
  end

  defp flat_rows(entry) do
    Enum.flat_map(entry.senses, fn sense ->
      Enum.map(sense.glosses, fn gloss ->
        %{
          english_entry: entry.headword,
          part_of_speech: sense.code,
          malayalam_definition: gloss
        }
      end)
    end)
  end
end
