# SPDX-License-Identifier: AGPL-3.0-only
defmodule Bonfire.Geolocate.Queries do
  alias Bonfire.Geolocate.Geolocation

  # alias Geolocate.Geolocations
  # alias CommonsPub.Follows.{Follow, FollowerCount}
  # @user CommonsPub.Users.User

  use Untangle
  import Bonfire.Common.Repo.Utils, only: [match_admin: 0]
  import Ecto.Query
  import Geo.PostGIS

  def query(Geolocation) do
    # FIXME: join: a in assoc(c, :character), as: :character)
    from(c in Geolocation, as: :geolocation)
  end

  def query(:count) do
    from(c in Geolocation, as: :geolocation)
  end

  def query(filters) do
    query(Geolocation, filters)
  end

  def query(q, filters), do: filter(query(q), filters)

  def queries(query, _page_opts, base_filters, data_filters, count_filters) do
    base_q = query(query, base_filters)
    data_q = filter(base_q, data_filters)
    count_q = filter(base_q, count_filters)
    {data_q, count_q}
  end

  def join_to(q, spec, join_qualifier \\ :left)

  def join_to(q, specs, jq) when is_list(specs) do
    Enum.reduce(specs, q, &join_to(&2, &1, jq))
  end

  def join_to(q, :context, jq) do
    join(q, jq, [geolocation: c], c2 in assoc(c, :context), as: :context)
  end

  # def join_to(q, {:context_follow, follower_id}, jq) do
  #   join(q, jq, [context: c], f in Follow,
  #     as: :context_follow,
  #     on: c.id == f.context_id and f.creator_id == ^follower_id
  #   )
  # end

  # def join_to(q, {:follow, follower_id}, jq) do
  #   join(q, jq, [geolocation: c], f in Follow,
  #     as: :follow,
  #     on: c.id == f.context_id and f.creator_id == ^follower_id
  #   )
  # end

  # def join_to(q, :follower_count, jq) do
  #   join(q, jq, [geolocation: c], f in FollowerCount,
  #     on: c.id == f.context_id,
  #     as: :follower_count
  #   )
  # end
  ### filter/2
  ## by many

  def filter(q, filters) when is_list(filters) do
    Enum.reduce(filters, q, &filter(&2, &1))
  end

  ## by preset

  def filter(q, :default) do
    filter(q, [:deleted])

    # FIXME: filter(q, [:deleted, preload: :character])
  end

  ## by join

  ## by user
  def filter(q, {:join, {join, qual}}), do: join_to(q, join, qual)
  def filter(q, {:join, join}), do: join_to(q, join)

  def filter(q, {:user, match_admin()}), do: q
  def filter(q, {:user, nil}), do: filter(q, ~w(disabled private))

  # FIXME
  # def filter(q, {:user, %{id: id}}) do
  #   q
  #   |> join_to(follow: id)
  #   |> where([geolocation: c, follow: f], not is_nil(c.published_at) or not is_nil(f.id))
  #   |> filter(~w(disabled)a)
  # end

  def filter(q, {:user, %{id: _id}}) do
    q
    |> where([geolocation: c], not is_nil(c.published_at))
    |> filter(~w(disabled)a)
  end

  # by GPS coords

  def filter(q, {:near_point, geom_point, :distance_meters, meters}) do
    where(q, ^within_meters(:geolocation, geom_point, meters))
  end

  def filter(q, {:location_within, geom_point}) do
    where(q, [geolocation: g], st_within(g.geom, ^geom_point))
  end

  ## by status

  def filter(q, :deleted) do
    where(q, [geolocation: c], is_nil(c.deleted_at))
  end

  def filter(q, :disabled) do
    where(q, [geolocation: c], is_nil(c.disabled_at))
  end

  def filter(q, :private) do
    where(q, [geolocation: c], not is_nil(c.published_at))
  end

  ## by field values

  def filter(q, {:cursor, [followers: {:gte, [count, id]}]})
      when is_integer(count) and is_binary(id) do
    where(
      q,
      [geolocation: c, follower_count: fc],
      (fc.count == ^count and c.id >= ^id) or fc.count > ^count
    )
  end

  def filter(q, {:cursor, [followers: {:lte, [count, id]}]})
      when is_integer(count) and is_binary(id) do
    where(
      q,
      [geolocation: c, follower_count: fc],
      (fc.count == ^count and c.id <= ^id) or fc.count < ^count
    )
  end

  def filter(q, {:id, id}) when is_binary(id) do
    where(q, [geolocation: c], c.id == ^id)
  end

  def filter(q, {:id, ids}) when is_list(ids) do
    where(q, [geolocation: c], c.id in ^ids)
  end

  def filter(q, {:context_id, id}) when is_binary(id) do
    where(q, [geolocation: c], c.context_id == ^id)
  end

  def filter(q, {:context_id, ids}) when is_list(ids) do
    where(q, [geolocation: c], c.context_id in ^ids)
  end

  def filter(q, {:autocomplete, text}) when is_binary(text) do
    where(
      q,
      [geolocation: c],
      ilike(c.name, ^"#{text}%") or ilike(c.name, ^"% #{text}%") or
        ilike(c.mappable_address, ^"#{text}%") or
        ilike(c.mappable_address, ^"% #{text}%")
    )
  end

  # def filter(q, {:username, username}) when is_binary(username) do
  #   where(q, [character: a], a.preferred_username == ^username)
  # end

  # def filter(q, {:username, usernames}) when is_list(usernames) do
  #   where(q, [character: a], a.preferred_username in ^usernames)
  # end
  ## by ordering

  def filter(q, {:order, :followers_desc}) do
    filter(q, order: [desc: :followers])
  end

  def filter(q, {:order, [desc: :followers]}) do
    order_by(q, [geolocation: c, follower_count: fc],
      desc: coalesce(fc.count, 0),
      desc: c.id
    )
  end

  # grouping and counting

  def filter(q, {:group_count, key}) when is_atom(key) do
    filter(q, group: key, count: key)
  end

  def filter(q, {:group, key}) when is_atom(key) do
    group_by(q, [geolocation: c], field(c, ^key))
  end

  def filter(q, {:count, key}) when is_atom(key) do
    select(q, [geolocation: c], {field(c, ^key), count(c.id)})
  end

  # FIXME
  # def filter(q, {:preload, :character}) do
  #   preload(q, [character: a], character: a)
  # end
  # pagination

  def filter(q, {:limit, limit}) do
    limit(q, ^limit)
  end

  def filter(q, {:paginate_id, %{after: a, limit: limit}}) do
    limit = limit + 2

    q
    |> where([geolocation: c], c.id >= ^a)
    |> limit(^limit)
  end

  def filter(q, {:paginate_id, %{before: b, limit: limit}}) do
    q
    |> where([geolocation: c], c.id <= ^b)
    |> filter(limit: limit + 2)
  end

  def filter(q, {:paginate_id, %{limit: limit}}) do
    filter(q, limit: limit + 1)
  end

  # FIXME
  # def filter(q, {:page, [desc: [followers: page_opts]]}) do
  #   q
  #   |> filter(join: :follower_count, order: [desc: :followers])
  #   |> page(page_opts, desc: :followers)
  #   |> select(
  #     [geolocation: c, character: a, follower_count: fc],
  #     %{c | follower_count: coalesce(fc.count, 0), character: a}
  #   )
  # end

  def filter(q, filter_name) when is_binary(filter_name) do
    filter(q, String.to_existing_atom(filter_name))
  end

  def filter(q, filter_name) do
    warn(filter_name, "Unknown filter")
    q
  end

  @doc """
  A `where` condition: the geolocation joined as `binding` is within `meters` of `point` (a `%Geo.Point{}`, longitude first, as points are stored), measured as a geography, which the `geom::geography` spatial index serves. Used by `near_point` here and the nearby feed filter (`Bonfire.Geolocate.FeedFilters`).
  """
  def within_meters(binding \\ :geolocation, %Geo.Point{} = point, meters) do
    dynamic([{^binding, g}], st_dwithin_in_meters(g.geom, ^point, ^meters))
  end

  @doc """
  A `where` condition: the geolocation joined as `binding` is inside the box `{south, west, north, east}` (degrees, with west not past east: a box over the antimeridian is two, see `Bonfire.Geolocate.FeedFilters`).

  Two tests: the box, densified so its edges along the parallels stay on them when measured as a geography, against `geom::geography` with `&&`, which the `geom::geography` spatial index serves; then the exact test on the plane (`ST_Intersects`), which is what the map shows (a box of latitudes and longitudes), as the geography test is only for the index.
  """
  def within_box(binding \\ :geolocation, {south, west, north, east}) do
    dynamic(
      [{^binding, g}],
      fragment(
        "?::geography && ST_Segmentize(ST_MakeEnvelope(?, ?, ?, ?, 4326), 0.25)::geography AND ST_Intersects(?, ST_MakeEnvelope(?, ?, ?, ?, 4326))",
        g.geom,
        ^west,
        ^south,
        ^east,
        ^north,
        g.geom,
        ^west,
        ^south,
        ^east,
        ^north
      )
    )
  end

  # TODO: unused, its only caller is the commented-out `{:page, [desc: [followers: page_opts]]}` filter above (marked FIXME)
  # defp page(q, %{after: cursor, limit: limit}, desc: :followers) do
  #   filter(q, cursor: [followers: {:lte, cursor}], limit: limit + 2)
  # end
  #
  # defp page(q, %{before: cursor, limit: limit}, desc: :followers) do
  #   filter(q, cursor: [followers: {:gte, cursor}], limit: limit + 2)
  # end
  #
  # defp page(q, %{limit: limit}, _), do: filter(q, limit: limit + 1)
end
