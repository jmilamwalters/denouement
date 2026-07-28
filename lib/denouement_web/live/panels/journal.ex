defmodule DenouementWeb.Panels.Journal do
  @moduledoc """
  The double-entry feed, newest first.

  Each block is one journal entry: a memo, then its legs. Money leaving an
  account and money arriving in one are different colours, because the whole
  point of the panel is that a viewer can see the two sides agree.
  """

  use DenouementWeb, :html

  alias DenouementWeb.Panels

  attr :entries, :list, required: true

  def journal(assigns) do
    ~H"""
    <section class="flex min-h-0 flex-col rounded-lg border border-slate-800 bg-slate-900/40">
      <Panels.heading title="Journal" subtitle="every leg, newest first" />
      <div class="min-h-0 flex-1 space-y-2 overflow-y-auto p-3">
        <div
          :for={entry <- @entries}
          id={"entry-#{entry.id}"}
          class="rounded border border-slate-800 bg-slate-900/70 p-2"
        >
          <div class="flex items-baseline justify-between gap-2 text-xs">
            <span class="truncate text-slate-200">{entry.memo}</span>
            <span class={direction_class(entry.direction)}>{entry.direction}</span>
          </div>
          <div class="mt-1 space-y-0.5 font-mono text-xs">
            <div :for={leg <- entry.postings} class="flex justify-between">
              <span class="text-slate-400">{leg.account.name}</span>
              <span class={amount_class(leg.amount)}>{leg.amount}</span>
            </div>
          </div>
        </div>
      </div>
    </section>
    """
  end

  defp direction_class(:execute), do: "shrink-0 text-slate-500"
  defp direction_class(:compensate), do: "shrink-0 text-amber-400"

  defp amount_class(amount) do
    if Decimal.negative?(amount), do: "text-sky-300", else: "text-emerald-300"
  end
end
