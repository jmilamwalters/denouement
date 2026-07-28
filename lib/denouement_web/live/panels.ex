defmodule DenouementWeb.Panels do
  @moduledoc "Chrome shared by the three panels."

  use DenouementWeb, :html

  attr :title, :string, required: true
  attr :subtitle, :string, required: true

  def heading(assigns) do
    ~H"""
    <header class="border-b border-slate-800 px-3 py-2">
      <h2 class="text-xs font-semibold uppercase tracking-[0.18em] text-slate-300">{@title}</h2>
      <p class="text-xs text-slate-600">{@subtitle}</p>
    </header>
    """
  end
end
