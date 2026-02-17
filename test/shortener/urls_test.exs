defmodule Shortener.UrlsTest do
  use Shortener.DataCase

  alias Shortener.Urls

  describe "create_url/1" do
    test "creates a url with valid data" do
      assert {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.original_url == "https://example.com"
      assert String.length(url.short_code) == 7
      assert url.clicks == 0
    end

    test "fails with invalid url" do
      assert {:error, changeset} = Urls.create_url(%{"original_url" => "not-a-url"})
      assert "must be a valid URL" in errors_on(changeset).original_url
    end

    test "fails with missing url" do
      assert {:error, changeset} = Urls.create_url(%{})
      assert "can't be blank" in errors_on(changeset).original_url
    end
  end

  describe "get_url_by_code/1" do
    test "returns url by short code" do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert found = Urls.get_url_by_code(url.short_code)
      assert found.id == url.id
    end

    test "returns nil for unknown code" do
      assert Urls.get_url_by_code("ZZZZZZZ") == nil
    end
  end

  describe "increment_clicks/1" do
    test "increments click count" do
      {:ok, url} = Urls.create_url(%{"original_url" => "https://example.com"})
      assert url.clicks == 0
      {:ok, updated} = Urls.increment_clicks(url)
      assert updated.clicks == 1
    end
  end

  describe "list_urls/0" do
    test "lists urls ordered by newest first" do
      {:ok, _first} = Urls.create_url(%{"original_url" => "https://first.com"})
      {:ok, second} = Urls.create_url(%{"original_url" => "https://second.com"})
      [head | _] = Urls.list_urls()
      assert head.id == second.id
    end
  end
end
