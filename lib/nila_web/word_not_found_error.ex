defmodule OlamWeb.WordNotFoundError do
  @moduledoc """
  Raised when `/word/:word` names a headword that is not in the dictionary.

  `plug_status: 404` is what turns this into a real 404 response through
  `Plug.Exception`. Rendering an empty page with a 200 instead would have search
  engines index 59,041 potential URLs of nothing, which defeats the reason the
  word page exists.
  """

  defexception message: "word not found", plug_status: 404
end
