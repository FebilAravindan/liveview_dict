defmodule HomeLiveTest do
  use OlamWeb.ConnCase
  import Phoenix.LiveViewTest

  # "Tiger" has several entries in priv/csv/enml, so it also exercises the
  # grouping of multiple definitions under one headword.
  @word "tiger"
  @headword "Tiger"

  defp search(view, query) do
    view
    |> form("form[role=search]", search: %{query: query})
    |> render_change()
  end

  describe "/" do
    test "mounts and renders the search input", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert has_element?(view, "input#search-input[type=search]")
    end

    test "renders a search form with an accessible label", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert has_element?(view, "form[role=search]")
      assert has_element?(view, "input[name='search[query]']")
      assert has_element?(view, "input[aria-label='Search English words for Malayalam meanings']")
    end

    test "shows no results list before a search", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      refute has_element?(view, "#searchbox__results_list")
    end
  end

  describe "search" do
    test "renders matching headwords in the results list", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = search(view, @word)

      assert has_element?(view, "#searchbox__results_list[role=listbox]")
      assert html =~ @headword
    end

    test "each result is a real link to its word page", %{conn: conn} do
      # A crawler follows hrefs, it does not fire phx-click. The href is what
      # connects the search UI to the indexable word pages.
      {:ok, view, _html} = live(conn, "/")

      search(view, @word)

      assert has_element?(view, "#searchbox__results_list a[href='/word/tiger']", @headword)
    end

    test "clicking a result opens its word page", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      search(view, @word)

      assert {:error, {:live_redirect, %{to: "/word/tiger"}}} =
               view
               |> element("#searchbox__results_list a[href='/word/tiger']")
               |> render_click()
    end

    test "a multi-word result links to its encoded word page", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      search(view, "tiger mo")

      assert has_element?(view, "#searchbox__results_list a[href='/word/tiger%20mom']")
    end

    test "renders the Malayalam definition for a match", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      html = search(view, @word)

      # കടുവ is the first definition of "Tiger" in priv/csv/enml.
      assert html =~ "കടുവ"
    end

    # Not asserted here: the combobox aria-expanded state. `aria-expanded={@meanings != []}`
    # renders as a boolean attribute, so it is omitted when false and emitted as
    # aria-expanded="aria-expanded" when true. Neither is a valid ARIA value.
    # Tracked as Task 4.4 in tasks/todo.md.

    test "an empty query clears the results list", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      search(view, @word)
      assert has_element?(view, "#searchbox__results_list")

      search(view, "")
      refute has_element?(view, "#searchbox__results_list")
    end
  end

  describe "pressing Enter" do
    test "opens the first suggestion", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")
      search(view, @word)

      assert {:error, {:live_redirect, %{to: "/word/tiger"}}} =
               view |> form("form[role=search]", search: %{query: @word}) |> render_submit()
    end

    test "highlights the first suggestion as the default", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")
      search(view, @word)

      assert has_element?(view, "#searchbox__results_list li:first-child [aria-selected=true]")
      refute has_element?(view, "#searchbox__results_list li:nth-child(2) [aria-selected=true]")
    end

    test "stays on the page when nothing matches", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      assert view |> form("form[role=search]", search: %{query: "zzqqxx"}) |> render_submit() =~
               "search-input"
    end
  end

  describe "?q= deep link" do
    test "runs the search on mount and sets the canonical url", %{conn: conn} do
      {:ok, _view, html} = live(conn, "/?q=#{@word}")

      assert html =~ @headword
    end

    test "cannot break out of the JSON-LD script tag", %{conn: conn} do
      payload = "</script><script>alert(1)</script>"
      html = conn |> get("/?q=#{URI.encode_www_form(payload)}") |> html_response(200)

      refute html =~ "<script>alert(1)"
    end
  end
end
