defmodule OlamWeb.SuggestionControllerTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest

  @endpoint OlamWeb.Endpoint

  setup do
    path = Path.join(System.tmp_dir!(), "sugg_ctl_#{System.unique_integer([:positive])}.jsonl")
    prev = Application.get_env(:nila, :suggestions_file)
    Application.put_env(:nila, :suggestions_file, path)

    on_exit(fn ->
      Application.put_env(:nila, :suggestions_file, prev)
      File.rm_rf(path)
    end)

    # Bypass CSRF for the POST in tests (form supplies a real token in the browser).
    conn = build_conn() |> Plug.Conn.put_private(:plug_skip_csrf_protection, true)
    {:ok, conn: conn}
  end

  test "POST /suggestions saves the suggestion and redirects with a success flash", %{conn: conn} do
    conn = post(conn, "/suggestions", %{"suggestion" => %{"body" => "Add dark mode"}})

    assert redirected_to(conn) == "/"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "Thanks"
    assert [%{"body" => "Add dark mode"}] = Olam.Suggestions.list()
  end

  test "POST /suggestions with a blank body redirects with an error flash and saves nothing", %{conn: conn} do
    conn = post(conn, "/suggestions", %{"suggestion" => %{"body" => "   "}})

    assert redirected_to(conn) == "/"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "suggestion"
    assert Olam.Suggestions.list() == []
  end

  test "a filled honeypot field results in no saved suggestion", %{conn: conn} do
    conn =
      post(conn, "/suggestions", %{
        "suggestion" => %{"body" => "spam"},
        "website" => "http://spam.example"
      })

    assert redirected_to(conn) == "/"
    assert Olam.Suggestions.list() == []
  end
end
