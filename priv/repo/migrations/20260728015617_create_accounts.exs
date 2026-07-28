defmodule Denouement.Repo.Migrations.CreateAccounts do
  use Ecto.Migration

  def change do
    create table(:accounts) do
      add :name, :string, null: false
      add :type, :string, null: false
      add :floor, :numeric, precision: 20, scale: 2, null: false, default: 0
      add :opening_balance, :numeric, precision: 20, scale: 2, null: false, default: 0

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:accounts, [:name])
  end
end
