defmodule Shortener.Repo.Migrations.CreateUrls do
  use Ecto.Migration

  def change do
    create table(:urls) do
      add :original_url, :text, null: false
      add :short_code, :string, size: 10, null: false
      add :clicks, :integer, default: 0, null: false

      timestamps()
    end

    create unique_index(:urls, [:short_code])
  end
end
