defmodule OlamWeb.Router do
  use OlamWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {OlamWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :admin_auth do
    plug :basic_auth
  end

  defp basic_auth(conn, _opts) do
    auth = Application.fetch_env!(:nila, :admin_auth)
    Plug.BasicAuth.basic_auth(conn, username: auth[:username], password: auth[:password])
  end

  scope "/", OlamWeb do
    pipe_through :browser

    live "/", HomeLive
    live "/word/:word", WordLive

    post "/suggestions", SuggestionController, :create

    # SEO routes
    get "/sitemap.xml", SeoController, :sitemap
    get "/robots.txt", SeoController, :robots
  end

  scope "/admin", OlamWeb do
    pipe_through [:browser, :admin_auth]

    get "/suggestions", AdminSuggestionController, :index
  end

  # Other scopes may use custom stacks.
  # scope "/api", OlamWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:nila, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: OlamWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
