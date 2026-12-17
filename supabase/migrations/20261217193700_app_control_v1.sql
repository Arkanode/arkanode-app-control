-- The four client tables contain only published fields. Absence means withdrawn.
create table public.app_update_policies (
  app_id text not null check (app_id ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'),
  platform text not null check (platform in ('ios', 'android')),
  latest_version text not null check (length(btrim(latest_version)) between 1 and 80),
  latest_build integer not null check (latest_build > 0),
  min_build integer check (min_build between 1 and latest_build),
  message text check (length(message) <= 4000),
  primary key (app_id, platform)
);

create table public.app_maintenance (
  app_id text not null,
  platform text not null check (platform in ('ios', 'android')),
  message text not null check (length(btrim(message)) between 1 and 4000),
  ends_at timestamptz not null check (isfinite(ends_at)),
  primary key (app_id, platform)
);

create table public.app_messages (
  app_id text not null,
  platform text not null check (platform in ('ios', 'android')),
  publication_id uuid not null,
  title text not null check (length(btrim(title)) between 1 and 160),
  body text not null check (length(btrim(body)) between 1 and 4000),
  presentation text not null check (presentation in ('banner','dialog')),
  primary key (app_id, platform)
);

create table public.app_release_notes (
  app_id text not null,
  platform text not null check (platform in ('ios', 'android')),
  build integer not null check (build > 0),
  title text not null check (length(btrim(title)) between 1 and 160),
  body text not null check (length(btrim(body)) between 1 and 12000),
  primary key (app_id, platform, build)
);

alter table public.app_update_policies enable row level security;
alter table public.app_maintenance enable row level security;
alter table public.app_messages enable row level security;
alter table public.app_release_notes enable row level security;
revoke all on public.app_update_policies, public.app_maintenance,
  public.app_messages, public.app_release_notes from public, anon, authenticated, service_role;
grant select on public.app_update_policies, public.app_maintenance,
  public.app_messages, public.app_release_notes to anon, authenticated;
create policy published on public.app_update_policies for select to anon, authenticated using (true);
create policy published on public.app_maintenance for select to anon, authenticated using (ends_at > now());
create policy published on public.app_messages for select to anon, authenticated using (true);
create policy published on public.app_release_notes for select to anon, authenticated using (true);

-- Only a database operator can grant access. No self-service enrollment.
create table app_control_private.admins (
  user_id uuid not null references auth.users(id) on delete cascade,
  app_id text not null check (app_id ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'),
  primary key (user_id, app_id)
);

create table app_control_private.history (
  revision bigint generated always as identity primary key,
  app_id text not null,
  platform text not null check (platform in ('ios','android')),
  feature text not null check (feature in ('update','maintenance','message','notes')),
  build integer not null check (case when feature = 'notes' then build > 0 else build = 0 end),
  actor uuid not null,
  changed_at timestamptz not null default clock_timestamp(),
  before_value jsonb,
  after_value jsonb,
  restored_from bigint references app_control_private.history(revision)
);
create index history_target on app_control_private.history (app_id, platform, revision desc);
create index history_item on app_control_private.history (app_id, platform, feature, build, revision desc);
alter table app_control_private.admins enable row level security;
alter table app_control_private.history enable row level security;
revoke all on app_control_private.admins, app_control_private.history
  from public, anon, authenticated, service_role;

create function app_control_private.apps() returns text[]
language sql stable security definer set search_path = ''
as $$
  select array(select app_id from app_control_private.admins
    where user_id = auth.uid() order by app_id)
$$;

create function app_control_private.check_scope(p_app_id text, p_platform text)
returns void language plpgsql set search_path = ''
as $$
begin
  if p_platform is null or p_platform not in ('ios','android') then
    raise exception 'Invalid platform' using errcode = '22023';
  end if;
  perform 1 from app_control_private.admins
    where user_id = auth.uid() and app_id = p_app_id for share;
  if not found then
    raise exception 'App access denied' using errcode = '42501';
  end if;
end
$$;

-- Include tombstones in the current snapshot to detect edits across deletion.
create function app_control_private.read_items(
  p_app_id text, p_platform text, p_history boolean, p_before bigint
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  result jsonb;
begin
  perform app_control_private.check_scope(p_app_id, p_platform);
  if p_history then
    select jsonb_agg(to_jsonb(h) order by revision desc) into result from (
      select * from app_control_private.history
      where app_id = p_app_id and platform = p_platform
        and (p_before is null or revision < p_before)
      order by revision desc limit 50
    ) h;
  else
    select jsonb_agg(to_jsonb(h) order by revision desc) into result from (
      select distinct on (feature, build) feature, build, revision, after_value
      from app_control_private.history
      where app_id = p_app_id and platform = p_platform
      order by feature, build, revision desc
    ) h;
  end if;
  return coalesce(result, '[]'::jsonb);
end
$$;

-- Serialize writes per item, including the first publication and re-creation.
-- A restore takes its value from the exact selected item, never from the client.
create function app_control_private.publish(
  p_app_id text, p_platform text, p_feature text, p_build integer,
  p_expected bigint, p_value jsonb, p_restore bigint
) returns bigint language plpgsql security definer set search_path = '' set timezone = 'UTC'
as $$
declare
  previous app_control_private.history%rowtype;
  value_to_save jsonb := p_value;
  saved jsonb;
  new_revision bigint;
  deadline timestamptz;
  publication uuid;
begin
  perform app_control_private.check_scope(p_app_id, p_platform);
  if p_feature is null or p_feature not in ('update','maintenance','message','notes')
    or p_build is null or (case when p_feature = 'notes' then p_build <= 0 else p_build <> 0 end)
  then
    raise exception 'Invalid item' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(
    jsonb_build_array(p_app_id,p_platform,p_feature,p_build)::text, 0));
  select * into previous from app_control_private.history
    where app_id = p_app_id and platform = p_platform and feature = p_feature and build = p_build
    order by revision desc limit 1;
  if p_expected is distinct from coalesce(previous.revision,0) then
    raise exception 'Revision conflict' using errcode = '40001';
  end if;
  if p_restore is not null then
    select after_value into value_to_save from app_control_private.history
      where revision = p_restore and app_id = p_app_id and platform = p_platform
        and feature = p_feature and build = p_build;
    if not found or p_value is not null then
      raise exception 'Invalid restore' using errcode = '22023';
    end if;
  end if;
  if value_to_save is null and previous.after_value is null then
    raise exception 'Nothing to withdraw' using errcode = '22023';
  end if;
  if value_to_save is not null then
    if jsonb_typeof(value_to_save) <> 'object' then
      raise exception 'Expected an object' using errcode = '22023';
    end if;
    if exists (
      select 1 from jsonb_each(value_to_save) e
      where not (case
        when p_feature = 'update' and e.key in ('min_build','latest_build') then
          (e.key = 'min_build' and e.value = 'null'::jsonb) or jsonb_typeof(e.value) = 'number'
        when p_feature = 'update' and e.key = 'message' then jsonb_typeof(e.value) in ('string','null')
        when p_feature = 'update' and e.key = 'latest_version'
          or p_feature = 'maintenance' and e.key in ('message','ends_at')
          or p_feature in ('message','notes') and e.key in ('title','body')
          or p_feature = 'message' and e.key = 'presentation'
          or p_feature = 'message' and p_restore is not null and e.key = 'publication_id'
          then jsonb_typeof(e.value) = 'string' and (e.value #>> '{}') ~ '[^[:space:]]'
        else false end)
    ) then
      raise exception 'Unexpected field or type' using errcode = '22023';
    end if;
  end if;

  case p_feature
    when 'update' then
      delete from public.app_update_policies where app_id = p_app_id and platform = p_platform;
      if value_to_save is not null then
        insert into public.app_update_policies as item
          (app_id,platform,latest_version,latest_build,min_build,message)
        values (p_app_id,p_platform,value_to_save->>'latest_version',
          (value_to_save->>'latest_build')::integer,(value_to_save->>'min_build')::integer,
          nullif(btrim(value_to_save->>'message'),''))
        returning to_jsonb(item) - 'app_id' - 'platform' into saved;
      end if;
    when 'maintenance' then
      delete from public.app_maintenance where app_id = p_app_id and platform = p_platform;
      if value_to_save is not null then
        if (value_to_save->>'ends_at') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$' then
          raise exception 'Expected a timestamp with offset' using errcode = '22023';
        end if;
        deadline := (value_to_save->>'ends_at')::timestamptz;
        if deadline is null or deadline <= clock_timestamp() then
          raise exception 'Maintenance deadline has passed' using errcode = '22023';
        end if;
        insert into public.app_maintenance as item (app_id,platform,message,ends_at)
        values (p_app_id,p_platform,value_to_save->>'message',deadline)
        returning to_jsonb(item) - 'app_id' - 'platform' into saved;
      end if;
    when 'message' then
      delete from public.app_messages where app_id = p_app_id and platform = p_platform;
      if value_to_save is not null then
        publication := case when p_restore is null then gen_random_uuid()
          else (value_to_save->>'publication_id')::uuid end;
        insert into public.app_messages as item (app_id,platform,publication_id,title,body,presentation)
        values (p_app_id,p_platform,publication,value_to_save->>'title',
          value_to_save->>'body',value_to_save->>'presentation')
        returning to_jsonb(item) - 'app_id' - 'platform' into saved;
      end if;
    when 'notes' then
      delete from public.app_release_notes
        where app_id = p_app_id and platform = p_platform and build = p_build;
      if value_to_save is not null then
        insert into public.app_release_notes as item (app_id,platform,build,title,body)
        values (p_app_id,p_platform,p_build,value_to_save->>'title',value_to_save->>'body')
        returning to_jsonb(item) - 'app_id' - 'platform' - 'build' into saved;
      end if;
  end case;
  insert into app_control_private.history
    (app_id, platform, feature, build, actor, before_value, after_value, restored_from)
  values (p_app_id,p_platform,p_feature,p_build,auth.uid(),previous.after_value,saved,p_restore)
  returning revision into new_revision;
  return new_revision;
end
$$;

-- Pre-bound invoker wrappers keep the definer functions outside exposed schemas.
-- Callers have no USAGE on the private schema or grants on its tables.
create function public.app_control_apps() returns text[]
language sql stable security invoker set search_path = ''
return app_control_private.apps();

create function public.app_control_read(
  p_app_id text, p_platform text, p_history boolean default false, p_before bigint default null
) returns jsonb language sql security invoker set search_path = ''
return app_control_private.read_items(p_app_id,p_platform,p_history,p_before);

create function public.app_control_publish(
  p_app_id text, p_platform text, p_feature text, p_build integer,
  p_expected bigint, p_value jsonb, p_restore bigint default null
) returns bigint language sql security invoker set search_path = ''
return app_control_private.publish(p_app_id,p_platform,p_feature,p_build,p_expected,p_value,p_restore);

revoke all on function app_control_private.check_scope(text,text)
  from public, anon, authenticated, service_role;
revoke all on function app_control_private.apps(),
  app_control_private.read_items(text,text,boolean,bigint),
  app_control_private.publish(text,text,text,integer,bigint,jsonb,bigint),
  public.app_control_apps(), public.app_control_read(text,text,boolean,bigint),
  public.app_control_publish(text,text,text,integer,bigint,jsonb,bigint)
  from public, anon, authenticated, service_role;
grant execute on function app_control_private.apps(),
  app_control_private.read_items(text,text,boolean,bigint),
  app_control_private.publish(text,text,text,integer,bigint,jsonb,bigint),
  public.app_control_apps(), public.app_control_read(text,text,boolean,bigint),
  public.app_control_publish(text,text,text,integer,bigint,jsonb,bigint)
  to authenticated;
