defmodule DenouementWeb.Router do
  use DenouementWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {DenouementWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", DenouementWeb do
    pipe_through :browser

    live "/", SettlementLive
  end

  # Other scopes may use custom stacks.
  # scope "/api", DenouementWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard in development
  if Application.compile_env(:denouement, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Oban.Web.Router
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: DenouementWeb.Telemetry

      # The saga runner, seen from underneath: six jobs per trade, every attempt
      # and every discard. Nothing prunes `oban_jobs`, so this is the whole
      # history, not a window onto the last few minutes.
      oban_dashboard("/oban")
    end
  end
end
