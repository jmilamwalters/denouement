defmodule Denouement.Repo do
  use Ecto.Repo,
    otp_app: :denouement,
    adapter: Ecto.Adapters.Postgres
end
