defmodule OlamWeb.AdminSuggestionController do
  use OlamWeb, :controller

  def index(conn, _params) do
    # Render with the root layout only (no app layout) — matching this app's
    # convention where every page uses `layout: false`.
    conn
    |> put_layout(html: false)
    |> render(:index, suggestions: Olam.Suggestions.list())
  end
end
