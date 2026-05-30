defmodule OlamWeb.AdminSuggestionControllerTest do
  use ExUnit.Case, async: false
  import Phoenix.ConnTest

  @endpoint OlamWeb.Endpoint

  setup do
    path = Path.join(System.tmp_dir!(), "sugg_admin_#{System.unique_integer([:positive])}.jsonl")
    prev_file = Application.get_env(:nila, :suggestions_file)
    prev_auth = Application.get_env(:nila, :admin_auth)

    Application.put_env(:nila, :suggestions_file, path)
    Application.put_env(:nila, :admin_auth, username: "admin", password: "secret")

    on_exit(fn ->
      Application.put_env(:nila, :suggestions_file, prev_file)
      Application.put_env(:nila, :admin_auth, prev_auth)
      File.rm_rf(path)
    end)

    {:ok, conn: build_conn()}
  end

  test "GET /admin/suggestions returns 401 without credentials", %{conn: conn} do
    conn = get(conn, "/admin/suggestions")
    assert conn.status == 401
  end

  test "GET /admin/suggestions returns 200 and lists suggestions with valid credentials", %{conn: conn} do
    {:ok, _} = Olam.Suggestions.create(%{"body" => "Please add Hindi"})

    conn =
      conn
      |> Plug.Conn.put_req_header("authorization", Plug.BasicAuth.encode_basic_auth("admin", "secret"))
      |> get("/admin/suggestions")

    assert conn.status == 200
    assert html_response(conn, 200) =~ "Please add Hindi"
  end
end
