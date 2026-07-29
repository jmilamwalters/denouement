defmodule DenouementWeb.Panels.TradeRail do
  @moduledoc """
  One row per trade, six segments per row.

  Green fills left to right as the saga advances, the failed step turns red, and
  reverting drains the row back to amber from the right. A trade nobody can
  finish gets its own alarm state.
  """

  use DenouementWeb, :html

  alias Denouement.Steps
  alias Denouement.Trade
  alias DenouementWeb.Panels

  attr :trades, :list, required: true

  def trade_rail(assigns) do
    ~H"""
    <section class="flex min-h-0 flex-col rounded-lg border border-slate-800 bg-slate-900/40">
      <Panels.heading
        title="Trades"
        subtitle="Escrow funds → Execute documents → ROFR waiver → Notify transfer agent → Release to seller → Settle"
      />
      <div class="min-h-0 flex-1 space-y-1.5 overflow-y-auto p-3">
        <div :for={trade <- @trades} class={row_class(trade)}>
          <div class="flex items-baseline justify-between text-xs">
            <span class="font-mono text-slate-300">#{trade.id} {trade.company}</span>
            <span class={status_class(trade.status)}>{trade.status}</span>
          </div>
          <div class="mt-1.5 flex gap-1">
            <div
              :for={step <- Steps.order()}
              title={step}
              class={"h-2 flex-1 rounded-sm transition-colors duration-500 #{segment_class(segment(trade, step))}"}
            />
          </div>
        </div>
      </div>
    </section>
    """
  end

  # A segment shows the strongest thing that has happened to its step: unwound
  # beats failed, failed beats done, done beats untouched.
  defp segment(%Trade{step_log: log}, step) do
    attempts = Enum.filter(log, &(&1["step"] == step))

    cond do
      Enum.any?(attempts, &(&1["direction"] == "revert" and &1["result"] == "ok")) -> :unwound
      Enum.any?(attempts, &(&1["result"] == "error")) -> :failed
      Enum.any?(attempts, &(&1["result"] == "ok")) -> :done
      true -> :untouched
    end
  end

  defp segment_class(:done), do: "bg-emerald-500"
  defp segment_class(:failed), do: "bg-rose-500"
  defp segment_class(:unwound), do: "bg-amber-500"
  defp segment_class(:untouched), do: "bg-slate-700"

  defp row_class(%Trade{status: :requires_intervention}) do
    "animate-pulse rounded border border-orange-400 bg-orange-950/40 p-2 ring-1 ring-orange-400"
  end

  defp row_class(_trade), do: "rounded border border-slate-800 bg-slate-900/60 p-2"

  defp status_class(:settled), do: "text-emerald-400"
  defp status_class(:refunded), do: "text-amber-400"
  defp status_class(:reverting), do: "text-amber-400"
  defp status_class(:requires_intervention), do: "font-semibold text-orange-300"
  defp status_class(_status), do: "text-slate-400"
end
