-- Public copy travels with its policy. Every language shares the same builds,
-- deadline, publication identity, revision and access rules. Existing copy
-- remains untagged until an operator identifies its original language.
create function app_control_private.valid_translations(
  feature text, original text, variants jsonb
) returns boolean language plpgsql immutable set search_path = ''
as $$
declare
  tag constant text := '^[a-z]{2,3}(-[A-Z][a-z]{3})?(-([A-Z]{2}|[0-9]{3}))?$';
  entry record;
  field record;
begin
  if jsonb_typeof(variants) is distinct from 'object' then return false; end if;
  if original is null then return variants = '{}'::jsonb; end if;
  if original collate "C" !~ tag then return false; end if;
  for entry in select * from jsonb_each(variants) loop
    if entry.key collate "C" !~ tag or entry.key = original
       or jsonb_typeof(entry.value) <> 'object' then return false; end if;
    -- Require a complete translation. Never merge foreign fields into a rule.
    if feature in ('update', 'maintenance') then
      if not (entry.value ? 'message') or entry.value - 'message' <> '{}'::jsonb
        then return false; end if;
    elsif not (entry.value ?& array['title','body'])
       or entry.value - 'title' - 'body' <> '{}'::jsonb then return false;
    end if;
    for field in select * from jsonb_each(entry.value) loop
      if jsonb_typeof(field.value) <> 'string'
         or (field.value #>> '{}') !~ '[^[:space:]]'
         or length(field.value #>> '{}') > (case when field.key = 'title' then 160
           when feature = 'notes' then 12000 else 4000 end)
        then return false; end if;
    end loop;
  end loop;
  return true;
end
$$;

revoke all on function app_control_private.valid_translations(text,text,jsonb)
  from public, anon, authenticated, service_role;

alter table public.app_update_policies
  add column default_locale text,
  add column translations jsonb not null default '{}',
  add check (app_control_private.valid_translations('update',default_locale,translations)
    and (translations = '{}' or (message is not null and message ~ '[^[:space:]]')));
alter table public.app_maintenance
  add column default_locale text,
  add column translations jsonb not null default '{}',
  add check (app_control_private.valid_translations('maintenance',default_locale,translations));
alter table public.app_messages
  add column default_locale text,
  add column translations jsonb not null default '{}',
  add check (app_control_private.valid_translations('message',default_locale,translations));
alter table public.app_release_notes
  add column default_locale text,
  add column translations jsonb not null default '{}',
  add check (app_control_private.valid_translations('notes',default_locale,translations));

-- Keep the existing RPC signature, locking, scope check and atomic audit.
create or replace function app_control_private.publish(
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
  original text;
  variants jsonb;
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
    -- A pre-translation console must not silently erase the operator's work.
    if p_restore is null and not (value_to_save ? 'translations')
       and (previous.after_value->>'default_locale' is not null
         or coalesce(previous.after_value->'translations','{}') <> '{}') then
      raise exception 'Update the console before editing localized content' using errcode = '22023';
    end if;
    original := value_to_save->>'default_locale';
    variants := coalesce(value_to_save->'translations','{}'::jsonb);
    if exists (
      select 1 from jsonb_each(value_to_save) e
      where not (case
        when e.key = 'default_locale' then jsonb_typeof(e.value) in ('string','null')
        when e.key = 'translations' then jsonb_typeof(e.value) = 'object'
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
          (app_id,platform,latest_version,latest_build,min_build,message,default_locale,translations)
        values (p_app_id,p_platform,value_to_save->>'latest_version',
          (value_to_save->>'latest_build')::integer,(value_to_save->>'min_build')::integer,
          nullif(btrim(value_to_save->>'message'),''),original,variants)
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
        insert into public.app_maintenance as item (app_id,platform,message,ends_at,default_locale,translations)
        values (p_app_id,p_platform,value_to_save->>'message',deadline,original,variants)
        returning to_jsonb(item) - 'app_id' - 'platform' into saved;
      end if;
    when 'message' then
      delete from public.app_messages where app_id = p_app_id and platform = p_platform;
      if value_to_save is not null then
        publication := case
          when p_restore is not null then (value_to_save->>'publication_id')::uuid
          -- A translation-only edit must not replay a dismissed announcement.
          when previous.after_value - 'publication_id' - 'default_locale' - 'translations'
                 = value_to_save - 'default_locale' - 'translations'
            and (previous.after_value->>'default_locale' is distinct from original
              or coalesce(previous.after_value->'translations','{}') <> variants)
            then (previous.after_value->>'publication_id')::uuid
          else gen_random_uuid() end;
        insert into public.app_messages as item (app_id,platform,publication_id,title,body,presentation,default_locale,translations)
        values (p_app_id,p_platform,publication,value_to_save->>'title',
          value_to_save->>'body',value_to_save->>'presentation',original,variants)
        returning to_jsonb(item) - 'app_id' - 'platform' into saved;
      end if;
    when 'notes' then
      delete from public.app_release_notes
        where app_id = p_app_id and platform = p_platform and build = p_build;
      if value_to_save is not null then
        insert into public.app_release_notes as item (app_id,platform,build,title,body,default_locale,translations)
        values (p_app_id,p_platform,p_build,value_to_save->>'title',value_to_save->>'body',original,variants)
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
