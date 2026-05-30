defmodule Olam.Suggestions.Suggestion do
  @moduledoc "Validation-only embedded schema for a suggestion."
  use Ecto.Schema
  import Ecto.Changeset

  @max_body 2000

  @primary_key false
  embedded_schema do
    field :body, :string
  end

  def changeset(suggestion, attrs) do
    suggestion
    |> cast(attrs, [:body])
    |> update_change(:body, &String.trim/1)
    |> validate_required([:body])
    |> validate_length(:body, max: @max_body)
  end
end

defmodule Olam.Suggestions do
  @moduledoc """
  Stores and reads user-submitted suggestions.

  Suggestions are validated with an embedded schema (no database) and appended
  as one JSON object per line to the file configured at `:nila, :suggestions_file`.
  """

  alias Olam.Suggestions.Suggestion

  @doc """
  Validates `attrs` and, if valid, appends a suggestion to the storage file.

  Returns `{:ok, record}` where `record` has `:id`, `:body`, `:inserted_at`,
  or `{:error, changeset}` when validation fails.
  """
  def create(attrs) do
    changeset = Suggestion.changeset(%Suggestion{}, attrs)

    if changeset.valid? do
      record = %{
        id: Ecto.UUID.generate(),
        body: Ecto.Changeset.get_field(changeset, :body),
        inserted_at: DateTime.utc_now() |> DateTime.to_iso8601()
      }

      :ok = append(record)
      {:ok, record}
    else
      {:error, %{changeset | action: :insert}}
    end
  end

  @doc """
  Returns all stored suggestions as a list of string-keyed maps, newest first.
  Returns `[]` when no suggestions have been stored yet.
  """
  def list do
    case File.read(path()) do
      {:ok, contents} ->
        contents
        |> String.split("\n", trim: true)
        |> Enum.map(&Jason.decode!/1)
        |> Enum.reverse()

      {:error, :enoent} ->
        []
    end
  end

  defp append(record) do
    path = path()
    File.mkdir_p!(Path.dirname(path))
    File.write(path, Jason.encode!(record) <> "\n", [:append])
  end

  defp path do
    Application.fetch_env!(:nila, :suggestions_file)
  end
end
