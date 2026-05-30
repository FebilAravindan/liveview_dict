defmodule OlamWeb.SuggestionController do
  use OlamWeb, :controller

  def create(conn, params) do
    cond do
      honeypot_filled?(params) ->
        # Silently drop suspected bots; don't reveal anything.
        redirect(conn, to: ~p"/")

      true ->
        case Olam.Suggestions.create(suggestion_params(params)) do
          {:ok, _record} ->
            conn
            |> put_flash(:info, "Thanks for your suggestion! 🙏")
            |> redirect(to: ~p"/")

          {:error, _changeset} ->
            conn
            |> put_flash(:error, "Please enter a suggestion before sending.")
            |> redirect(to: ~p"/")
        end
    end
  end

  defp suggestion_params(params), do: Map.get(params, "suggestion", %{})

  defp honeypot_filled?(params), do: Map.get(params, "website", "") not in [nil, ""]
end
