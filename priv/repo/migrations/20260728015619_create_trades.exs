defmodule Denouement.Repo.Migrations.CreateTrades do
  use Ecto.Migration

  def change do
    create table(:trades) do
      add :buyer_id, :string, null: false
      add :seller_id, :string, null: false
      add :company, :string, null: false
      add :shares, :integer, null: false
      add :price, :numeric, precision: 20, scale: 6, null: false
      add :fee_bps, :integer, null: false
      add :status, :string, null: false
      add :step_log, {:array, :map}, null: false, default: []

      timestamps(type: :utc_datetime_usec)
    end

    create index(:trades, [:status])
  end
end
