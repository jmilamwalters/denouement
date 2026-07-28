defmodule DenouementWeb.Layouts do
  @moduledoc """
  Holds the root layout. There is one route and one screen, so there is nothing
  else to lay out.
  """

  use DenouementWeb, :html

  embed_templates "layouts/*"
end
