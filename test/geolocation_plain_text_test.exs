defmodule Bonfire.Geolocate.GeolocationPlainTextTest do
  @moduledoc "A place's name and address are stored as plain text, whoever they come from (a user, an import or another instance): both changesets take the markup out."
  use ExUnit.Case, async: true

  @moduletag :backend

  alias Bonfire.Geolocate.Geolocation

  @cases [
    {~s(<img src=x onerror="window.__xss=1">Fish & Chips), "Fish & Chips"},
    {"<b>Bold</b> Hall", "Bold Hall"},
    {"Fish &amp; Chips", "Fish & Chips"},
    {"Fish & Chips", "Fish & Chips"},
    {"Bar < 5 & > 3", "Bar < 5 & > 3"},
    {"12. Main St", "12. Main St"},
    {"O'Brien's \"Café\"", "O'Brien's \"Café\""}
  ]

  for {given, stored} <- @cases do
    test "#{inspect(given)} is stored as #{inspect(stored)}, when created and when updated" do
      attrs = %{name: unquote(given), mappable_address: unquote(given)}

      for changeset <- [
            Geolocation.create_changeset(nil, attrs),
            Geolocation.update_changeset(%Geolocation{name: "Before"}, attrs)
          ] do
        assert changeset.valid?
        assert changeset.changes.name == unquote(stored)
        assert changeset.changes.mappable_address == unquote(stored)
      end
    end
  end

  test "a name that is only markup is refused, as an empty one is, when created and when updated" do
    attrs = %{name: "<img src=x>"}

    refute Geolocation.create_changeset(nil, attrs).valid?
    refute Geolocation.update_changeset(%Geolocation{name: "Before"}, attrs).valid?
  end

  test "an update without a name or address leaves them alone" do
    changeset = Geolocation.update_changeset(%Geolocation{name: "Before"}, %{note: "Hi"})

    assert changeset.valid?
    refute Map.has_key?(changeset.changes, :name)
    refute Map.has_key?(changeset.changes, :mappable_address)
  end
end
