defmodule Olam.SuggestionsTest do
  use ExUnit.Case, async: false

  alias Olam.Suggestions

  setup do
    path = Path.join(System.tmp_dir!(), "sugg_#{System.unique_integer([:positive])}.jsonl")
    prev = Application.get_env(:nila, :suggestions_file)
    Application.put_env(:nila, :suggestions_file, path)

    on_exit(fn ->
      Application.put_env(:nila, :suggestions_file, prev)
      File.rm_rf(path)
    end)

    {:ok, path: path}
  end

  test "create/1 appends a single parseable JSON line", %{path: path} do
    assert {:ok, record} = Suggestions.create(%{"body" => "Add a dark mode"})
    assert record.body == "Add a dark mode"
    assert is_binary(record.id)
    assert is_binary(record.inserted_at)

    lines = path |> File.read!() |> String.split("\n", trim: true)
    assert length(lines) == 1
    assert %{"body" => "Add a dark mode"} = Jason.decode!(hd(lines))
  end

  test "create/1 rejects a blank body" do
    assert {:error, changeset} = Suggestions.create(%{"body" => "   "})
    refute changeset.valid?
  end

  test "create/1 rejects a body over 2000 characters" do
    big = String.duplicate("a", 2001)
    assert {:error, changeset} = Suggestions.create(%{"body" => big})
    refute changeset.valid?
  end

  test "list/0 returns records newest-first" do
    {:ok, _} = Suggestions.create(%{"body" => "first"})
    {:ok, _} = Suggestions.create(%{"body" => "second"})

    assert [%{"body" => "second"}, %{"body" => "first"}] = Suggestions.list()
  end

  test "list/0 returns [] when the file does not exist" do
    assert Suggestions.list() == []
  end
end
