defmodule ShortenerWeb.RedirectControllerTest do
  use ShortenerWeb.ConnCase

  alias Shortener.Urls

  describe "GET /:code" do
    test "redirects to original url", %{conn: conn} do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})

      conn = get(conn, "/#{url.short_code}")
      assert redirected_to(conn) == "https://example.com"
    end

    test "increments click count", %{conn: conn} do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.clicks == 0

      get(conn, "/#{url.short_code}")

      updated = Urls.get_url_by_code(url.short_code)
      assert updated.clicks == 1
    end

    test "returns 404 for unknown code", %{conn: conn} do
      conn = get(conn, "/ZZZZZZZ")
      assert conn.status == 404
    end
  end
end
