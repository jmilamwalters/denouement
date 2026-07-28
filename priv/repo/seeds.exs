# The four ledger accounts. Fixed set, no CRUD — see Denouement.Ledger.Account.
#
#     mix run priv/repo/seeds.exs

alias Denouement.Ledger.Account
alias Denouement.Repo

now = DateTime.utc_now()
zero = Decimal.new("0.00")

rows =
  for {name, type} <- [
        {"buyer_cash", :asset},
        {"seller_cash", :asset},
        {"escrow", :asset},
        {"platform_fees", :revenue}
      ] do
    %{
      name: name,
      type: type,
      floor: zero,
      opening_balance: zero,
      inserted_at: now,
      updated_at: now
    }
  end

Repo.insert_all(Account, rows, on_conflict: :nothing, conflict_target: :name)
