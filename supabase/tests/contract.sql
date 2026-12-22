-- Run only against a local test project. The fixtures and hooks roll back.
begin;
set local plpgsql.check_asserts = on;
set local timezone = 'UTC';

-- Check effective grants, including inherited privileges, on every table.
do $$
declare
  client text;
  relation regclass;
begin
  foreach client in array array['anon','authenticated'] loop
    assert not has_schema_privilege(client,'app_control_private','USAGE');
    foreach relation in array array[
      'public.app_update_policies'::regclass, 'public.app_maintenance'::regclass,
      'public.app_messages'::regclass, 'public.app_release_notes'::regclass,
      'app_control_private.admins'::regclass, 'app_control_private.history'::regclass
    ] loop
      assert (select relrowsecurity from pg_class where oid=relation);
      assert has_table_privilege(client,relation,'SELECT') =
        (select relnamespace='public'::regnamespace from pg_class where oid=relation);
      assert not has_table_privilege(client,relation,'INSERT,UPDATE,DELETE,TRUNCATE');
      assert not has_any_column_privilege(client,relation,'INSERT,UPDATE');
    end loop;
  end loop;
end $$;

insert into auth.users (id,email) values
  ('72000000-0000-4000-8000-000000000001','admin@example.invalid'),
  ('72000000-0000-4000-8000-000000000002','reader@example.invalid');
insert into app_control_private.admins (user_id,app_id)
  values ('72000000-0000-4000-8000-000000000001','com.example.contract');

create function pg_temp.reject_audit() returns trigger language plpgsql as $$
begin
  if current_setting('test.fail_audit',true) = 'on' then
    raise exception 'Test audit failure' using errcode = 'P0099';
  end if;
  return new;
end $$;
create trigger reject_audit before insert on app_control_private.history
  for each row execute function pg_temp.reject_audit();

-- Check that failure has the expected SQLSTATE, including failures under RLS.
create function pg_temp.reject(command text, expected text) returns void language plpgsql as $$
begin
  begin
    execute command;
  exception when others then
    if sqlstate = expected then return; end if;
    raise;
  end;
  raise exception 'Command unexpectedly succeeded: %', command;
end $$;

set local role anon;
do $$
begin
  assert not exists (select from public.app_update_policies where app_id = 'com.example.contract');
  perform pg_temp.reject('select public.app_control_apps()', '42501');
  perform pg_temp.reject('select public.app_control_read(''com.example.contract'',''ios'',true)', '42501');
  perform pg_temp.reject('select public.app_control_publish(''com.example.contract'',''ios'',''update'',0,0,null)', '42501');
  perform pg_temp.reject('delete from public.app_update_policies', '42501');
  perform pg_temp.reject('select * from app_control_private.history', '42501');
end $$;

set local role authenticated;
set local request.jwt.claim.sub = '72000000-0000-4000-8000-000000000002';
do $$
begin
  assert public.app_control_apps() = '{}'::text[];
  perform pg_temp.reject('select * from app_control_private.admins', '42501');
  perform pg_temp.reject('insert into app_control_private.admins values (auth.uid(),''x'')', '42501');
  perform pg_temp.reject('select public.app_control_read(''com.example.contract'',''ios'',true)', '42501');
  perform pg_temp.reject('select public.app_control_publish(''com.example.contract'',''ios'',''update'',0,0,null,1)', '42501');
  perform pg_temp.reject('delete from public.app_messages', '42501');
end $$;

set local request.jwt.claim.sub = '72000000-0000-4000-8000-000000000001';
do $$
declare
  app text := 'com.example.contract';
  target text := 'android';
  policy jsonb := '{"latest_version":"1.5","latest_build":150,"min_build":140}';
  notice jsonb := '{"title":"Notice","body":"First","presentation":"banner"}';
  v1 bigint; v2 bigint; v3 bigint; v4 bigint; v5 bigint;
  m1 bigint; m2 bigint; m3 bigint; m4 bigint;
  n1 bigint; maint bigint; stopped bigint; restored bigint;
  original uuid;
  audit jsonb;
  invalid jsonb;
begin
  assert public.app_control_apps() = array[app];
  assert public.app_control_read(app,target) = '[]'::jsonb;
  perform pg_temp.reject('select public.app_control_read(''com.example.other'',''ios'')', '42501');
  perform pg_temp.reject('select public.app_control_publish(''com.example.other'',''ios'',''update'',0,0,null)', '42501');
  perform pg_temp.reject('select public.app_control_read(''com.example.contract'',''web'')', '22023');
  perform pg_temp.reject('delete from app_control_private.history', '42501');
  perform pg_temp.reject('update public.app_update_policies set min_build = null', '42501');
  foreach invalid in array array['{"latest_build":0,"min_build":null}'::jsonb,
    '{"min_build":0}'::jsonb, '{"min_build":151}'::jsonb]
  loop
    perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''update'',0,0,%L)',
      app,target,policy||invalid),'23514');
  end loop;
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''update'',0,0,%L)',
    app,target,policy||'{"min_build":"140"}'),'22023');
  v1 := public.app_control_publish(app,target,'update',0,0,policy);
  v2 := public.app_control_publish(app,target,'update',0,v1,policy||'{"min_build":150}');
  v3 := public.app_control_publish(app,target,'update',0,v2,
    '{"latest_version":"1.5.1","latest_build":151,"min_build":150}');
  assert (select min_build = 150 and latest_build = 151 from public.app_update_policies where app_id = app);
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''update'',0,%s,null,%s)',
    app,target,v2,v1),'40001');
  perform pg_temp.reject(format('select public.app_control_publish(%L,''ios'',''update'',0,0,null,%s)',app,v1),'22023');
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''message'',0,0,null,%s)',app,target,v1),'22023');
  v4 := public.app_control_publish(app,target,'update',0,v3,null,v1);
  assert (select min_build = 140 from public.app_update_policies where app_id = app);
  audit := public.app_control_read(app,target,true);
  assert jsonb_array_length(audit) = 4;
  assert (audit->0->>'actor')::uuid = auth.uid() and (audit->0->>'changed_at')::timestamptz is not null;
  assert (audit->0->>'restored_from')::bigint = v1;
  assert audit->0->'before_value' = audit->1->'after_value';
  assert audit->0->'after_value' = audit->3->'after_value';
  assert public.app_control_read(app,target,true,v3)->0->>'revision' = v2::text;
  perform set_config('test.fail_audit','on',true);
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''update'',0,%s,null)',app,target,v4),'P0099');
  perform set_config('test.fail_audit','off',true);
  assert (select min_build = 140 from public.app_update_policies where app_id = app);
  assert public.app_control_read(app,target,true) = audit;
  v5 := public.app_control_publish(app,target,'update',0,v4,policy||'{"min_build":null}');
  assert (select min_build is null from public.app_update_policies where app_id = app);

  m1 := public.app_control_publish(app,target,'message',0,0,notice);
  select publication_id into original from public.app_messages where app_id = app;
  assert original is not null;
  m2 := public.app_control_publish(app,target,'message',0,m1,notice||'{"presentation":"dialog"}');
  assert (select publication_id <> original from public.app_messages where app_id = app);
  m3 := public.app_control_publish(app,target,'message',0,m2,null);
  assert not exists(select from public.app_messages where app_id = app);
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''message'',0,0,%L)',app,target,notice),'40001');
  m4 := public.app_control_publish(app,target,'message',0,m3,null,m1);
  assert (select publication_id = original and presentation = 'banner' from public.app_messages where app_id = app);
  assert (select min_build is null from public.app_update_policies where app_id = app);

  n1 := public.app_control_publish(app,target,'notes',150,0,'{"title":"Build 150","body":"Improvements"}');
  perform public.app_control_publish(app,target,'notes',151,0,'{"title":"Build 151","body":"More improvements"}');
  assert (select count(*)=2 from public.app_release_notes where app_id = app);
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''notes'',149,0,null,%s)',app,target,n1),'22023');

  maint := public.app_control_publish(app,target,'maintenance',0,0,
    jsonb_build_object('message','Short window','ends_at',clock_timestamp()+interval '300 milliseconds'));
  assert (select count(*)=1 from public.app_maintenance where app_id = app);
  stopped := public.app_control_publish(app,target,'maintenance',0,maint,null);
  perform pg_sleep(0.35);
  perform pg_temp.reject(format('select public.app_control_publish(%L,%L,''maintenance'',0,%s,null,%s)',
    app,target,stopped,maint),'22023');
  assert not exists(select from public.app_maintenance where app_id = app);
  assert public.app_control_read(app,'ios',true) = '[]'::jsonb;
  assert jsonb_array_length(public.app_control_read(app,target)) = 5;
  restored := public.app_control_publish(app,target,'update',0,v5,null,v2);
  assert (select min_build = 150 from public.app_update_policies where app_id = app);
  assert (select publication_id = original from public.app_messages where app_id = app);
end $$;

-- Locale data is part of the same revision. A translation cannot set a
-- different deadline, build, presentation or announcement identity.
do $$
declare
  app text := 'com.example.contract';
  notice jsonb := '{"title":"Notice","body":"First","presentation":"dialog",
    "default_locale":"en","translations":{"fr":{"title":"Info","body":"Première"}}}';
  first_id uuid;
  a bigint; b bigint; v bigint; n bigint;
  invalid jsonb;
  audit jsonb;
begin
  a := public.app_control_publish(app,'ios','message',0,0,notice);
  select publication_id into first_id from public.app_messages where app_id=app and platform='ios';
  b := public.app_control_publish(app,'ios','message',0,a,
    jsonb_set(notice,'{translations,fr,body}','"Révisée"'));
  assert (select publication_id = first_id and translations#>>'{fr,body}' = 'Révisée'
          from public.app_messages where app_id=app and platform='ios');
  audit := public.app_control_read(app,'ios',true);
  assert audit->0->'before_value' = audit->1->'after_value';
  assert audit->0#>>'{after_value,default_locale}' = 'en';
  foreach invalid in array array[
    '{"translations":null}'::jsonb,
    '{"translations":[]}'::jsonb,
    '{"default_locale":null}'::jsonb,
    '{"default_locale":"en_US"}'::jsonb,
    '{"translations":{"en":{"title":"X","body":"Y"}}}'::jsonb,
    '{"translations":{"FR":{"title":"X","body":"Y"}}}'::jsonb,
    '{"translations":{"de":{"title":"X"}}}'::jsonb,
    '{"translations":{"fr":{"title":"X","body":null}}}'::jsonb,
    '{"translations":{"fr":{"title":"X","body":"  "}}}'::jsonb,
    '{"translations":{"fr":{"title":"X","body":"Y","publication_id":"bad"}}}'::jsonb,
    jsonb_set(notice,'{translations,fr,title}',to_jsonb(repeat('é',161)))
  ] loop
    begin
      perform public.app_control_publish(app,'ios','message',0,b,notice||invalid);
      raise exception 'Accepted an invalid translation';
    exception when check_violation or invalid_parameter_value then null;
    end;
  end loop;
  perform pg_temp.reject(format('select public.app_control_publish(%L,''ios'',''message'',0,%s,%L)',
    app,b,notice - 'translations' - 'default_locale'),'22023');
  assert public.app_control_read(app,'ios',true) = audit;
  assert (select translations#>>'{fr,body}' = 'Révisée' from public.app_messages where app_id=app and platform='ios');
  perform public.app_control_publish(app,'ios','message',0,b,null,a);
  assert (select publication_id = first_id and translations = notice->'translations'
          from public.app_messages where app_id=app and platform='ios');

  perform pg_temp.reject(format('select public.app_control_publish(%L,''ios'',''update'',0,0,%L)',
    app,'{"latest_version":"2","latest_build":200,"message":"Update","default_locale":"en",
      "translations":{"fr":{"message":"Mise à jour","min_build":1}}}'),'23514');
  v := public.app_control_publish(app,'ios','update',0,0,
    '{"latest_version":"2","latest_build":200,"min_build":190,"message":"Update",
      "default_locale":"en","translations":{"fr-CA":{"message":"Mise à jour"}}}');
  assert (select min_build=190 and translations#>>'{fr-CA,message}'='Mise à jour'
          from public.app_update_policies where app_id=app and platform='ios');
  perform public.app_control_publish(app,'ios','maintenance',0,0,
    jsonb_build_object('message','Pause','ends_at',clock_timestamp()+interval '1 hour','default_locale','en',
      'translations','{"zh-Hant-TW":{"message":"維護中"}}'::jsonb));
  n := public.app_control_publish(app,'ios','notes',200,0,
    '{"title":"New","body":"News","default_locale":"en",
      "translations":{"es-419":{"title":"Nuevo","body":"Novedades"}}}');
  assert (select translations#>>'{es-419,body}'='Novedades' from public.app_release_notes
          where app_id=app and platform='ios' and build=200);
  perform public.app_control_publish(app,'ios','notes',200,n,null);
  assert not exists(select from public.app_release_notes where app_id=app and platform='ios');
  perform public.app_control_publish(app,'ios','update',0,v,null);
end $$;

set local role anon;
do $$
begin
  assert (select translations#>>'{fr,title}'='Info' from public.app_messages
          where app_id='com.example.contract' and platform='ios');
  assert (select translations#>>'{zh-Hant-TW,message}'='維護中' from public.app_maintenance
          where app_id='com.example.contract' and platform='ios');
  perform pg_temp.reject('update public.app_messages set translations = ''{}''','42501');
  perform pg_temp.reject('select * from app_control_private.history','42501');
end $$;

set local role authenticated;
set local request.jwt.claim.sub = '72000000-0000-4000-8000-000000000002';
do $$
begin
  assert (select count(*)=1 from public.app_update_policies where app_id = 'com.example.contract');
  perform pg_temp.reject('select public.app_control_read(''com.example.contract'',''android'',true)', '42501');
  perform pg_temp.reject('select public.app_control_publish(''com.example.contract'',''android'',''update'',0,0,null,1)', '42501');
end $$;
set local role anon;
do $$
begin
  assert (select count(*)=1 from public.app_update_policies where app_id = 'com.example.contract');
  assert (select count(*)=2 from public.app_messages where app_id = 'com.example.contract');
  assert (select count(*)=2 from public.app_release_notes where app_id = 'com.example.contract');
end $$;
rollback;
select 'App Control database checks passed';
