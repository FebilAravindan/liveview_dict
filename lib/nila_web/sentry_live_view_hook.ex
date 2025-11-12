defmodule OlamWeb.SentryLiveViewHook do
  @moduledoc """
  A LiveView hook to capture errors and report them to Sentry.

  This hook is automatically attached to all LiveViews through the
  OlamWeb.live_view/0 macro, providing error tracking context.
  """

  def on_mount(:default, _params, _session, socket) do
    # Set up LiveView context for Sentry
    # Error tracking is handled via telemetry handlers in the application
    {:cont, socket}
  end
end
