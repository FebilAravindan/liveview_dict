defmodule WordLiveTest do
  use OlamWeb.ConnCase
  import Phoenix.LiveViewTest

  @moduledoc """
  Acceptance criteria for the word detail page (SPEC.md §10.5).

  "Love" is the reference word in the Pencil design (node KEWU6): 25 rows in
  priv/csv/enml, 18 {n} and 7 {v}. "Xylophone" has no prefix siblings, so it
  covers the empty related-words case.
  """

  @path "/word/love"
  @headword "Love"

  describe "rendering a known word" do
    test "renders the headword with the casing from the data file", %{conn: conn} do
      {:ok, _view, html} = live(conn, @path)

      assert html =~ @headword
    end

    test "renders the total meaning count", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=meaning-count]", "25 meanings")
    end

    test "says 'meaning' not 'meanings' for a word with one", %{conn: conn} do
      # "Tiger mom" has a single row in priv/csv/enml.
      {:ok, view, _html} = live(conn, "/word/tiger%20mom")

      assert has_element?(view, "[data-role=meaning-count]", "1 meaning")
      refute has_element?(view, "[data-role=meaning-count]", "1 meanings")
    end

    test "renders one sense block per part of speech", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=sense][data-code='{n}']")
      assert has_element?(view, "[data-role=sense][data-code='{v}']")
    end

    test "labels the sense blocks in both scripts", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-code='{n}'] [data-role=sense-label-ml]", "നാമം")
      assert has_element?(view, "[data-code='{n}'] [data-role=sense-label-en]", "NOUN")
      assert has_element?(view, "[data-code='{v}'] [data-role=sense-label-ml]", "ക്രിയ")
      assert has_element?(view, "[data-code='{v}'] [data-role=sense-label-en]", "VERB")
    end

    test "renders every gloss as its own chip", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert view |> element("[data-role=sense][data-code='{n}']") |> render() =~ "സ്നേഹം"
      assert view |> element("[data-role=sense][data-code='{v}']") |> render() =~ "പ്രേമിക്കുക"
    end

    test "sets Malayalam glosses in the Malayalam font", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=gloss].font-malayalam")
    end

    test "renders a breadcrumb back to search", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=breadcrumb] a[href='/']")
      assert has_element?(view, "[data-role=breadcrumb]", @headword)
    end

    test "renders the ODbL attribution", %{conn: conn} do
      {:ok, _view, html} = live(conn, @path)

      assert html =~ "ODbL"
    end
  end

  describe "counts agree across the page" do
    test "the sense headers show 18 nouns and 7 verbs", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-code='{n}'] [data-role=sense-count]", "18")
      assert has_element?(view, "[data-code='{v}'] [data-role=sense-count]", "7")
    end

    test "the sidebar summary repeats the same counts", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=summary] [data-code='{n}']", "18")
      assert has_element?(view, "[data-role=summary] [data-code='{v}']", "7")
    end
  end

  describe "related words" do
    test "links each sibling to its own word page", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      for {word, path} <- [
            {"Loved", "/word/loved"},
            {"Lover", "/word/lover"},
            {"Lovely", "/word/lovely"},
            {"Lovers", "/word/lovers"}
          ] do
        assert has_element?(view, "[data-role=related] a[href='#{path}']", word)
      end
    end

    test "hides the section entirely for a word with no siblings", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/word/xylophone")

      refute has_element?(view, "[data-role=related]")
    end
  end

  describe "cut from the design" do
    test "ships Share", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "[data-role=share]")
    end

    test "does not ship Save, which has no persistence layer", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      refute has_element?(view, "[data-role=save]")
    end

    test "renders long glosses as chips rather than a usage note", %{conn: conn} do
      # The design promoted this gloss into a Usage Note. It is an ordinary
      # {n} row in the data, so it stays a chip.
      {:ok, view, _html} = live(conn, @path)

      refute has_element?(view, "[data-role=usage-note]")

      assert view |> element("[data-role=sense][data-code='{n}']") |> render() =~
               "ചില കളികളിൽ സ്കോർ ഒന്നും കിട്ടാത്ത അവസ്ഥ"
    end
  end

  describe "routing" do
    test "an unknown word returns 404", %{conn: conn} do
      assert_error_sent(404, fn -> get(conn, "/word/zzzzzqqqqqxxxxx") end)
    end

    test "an uppercase URL renders the file's casing", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/word/LOVE")

      assert has_element?(view, "[data-role=headword]", @headword)
    end

    test "a mixed-case URL renders the same entry as lowercase", %{conn: conn} do
      # Comparing whole documents would compare CSRF tokens too, so compare the
      # part that has to match: the entry the page was built from.
      {:ok, mixed, _html} = live(conn, "/word/LoVe")
      {:ok, lower, _html} = live(conn, @path)

      assert render(element(mixed, "main")) == render(element(lower, "main"))
    end
  end

  describe "search bar" do
    test "reuses the accessible search input from home", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert has_element?(view, "form[role=search]")
      assert has_element?(view, "input[aria-label='Search English words for Malayalam meanings']")
    end

    test "searching from the word page shows suggestions without a navigation", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      html =
        view
        |> form("form[role=search]", search: %{query: "tiger"})
        |> render_change()

      assert html =~ "Tiger"
    end

    test "a suggestion links to its word page", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      view
      |> form("form[role=search]", search: %{query: "tiger"})
      |> render_change()

      assert has_element?(view, "#searchbox__results_list a[href='/word/tiger']")
    end
  end

  describe "SEO" do
    test "sets a word-specific page title", %{conn: conn} do
      {:ok, _view, html} = live(conn, @path)

      assert html =~ "<title"
      assert html =~ @headword
    end

    test "sets a canonical URL for the word page", %{conn: conn} do
      conn = get(conn, @path)

      assert html_response(conn, 200) =~ ~s(rel="canonical" href="https://niladict.in/word/love")
    end

    test "emits DefinedTerm structured data carrying the glosses", %{conn: conn} do
      conn = get(conn, @path)
      html = html_response(conn, 200)

      assert html =~ "DefinedTerm"
      assert html =~ "സ്നേഹം"
    end
  end

  describe "pressing Enter in the top bar" do
    test "opens the first suggestion", %{conn: conn} do
      {:ok, view, _html} = live(conn, @path)

      assert {:error, {:live_redirect, %{to: "/word/tiger"}}} =
               view |> form("form[role=search]", search: %{query: "tiger"}) |> render_submit()
    end
  end
end
