defmodule ShortenerWeb.RedirectController do
  use ShortenerWeb, :controller

  alias Shortener.Urls

  def show(conn, %{"code" => code}) do
    case Urls.get_url_by_code(code) do
      nil ->
        conn
        |> put_status(:not_found)
        |> text("Not found")

      url ->
        Urls.increment_clicks(url)
        redirect(conn, external: url.original_url)
    end
  end
end
