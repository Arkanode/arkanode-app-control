-- Check the old audit row, translation-only edit and restore after migration.
begin;
set local plpgsql.check_asserts = on;
set local role authenticated;
set local request.jwt.claim.sub = '73000000-0000-4000-8000-000000000001';
do $$
declare
  app constant text := 'com.example.upgrade';
  old_id uuid;
  first_revision bigint;
  translated bigint;
  restored bigint;
  original jsonb;
begin
  assert public.app_control_apps() = array[app];
  select (item->>'revision')::bigint, item->'after_value'
    into strict first_revision, original
    from jsonb_array_elements(public.app_control_read(app,'ios',true)) item;
  old_id := (original->>'publication_id')::uuid;
  assert old_id is not null and first_revision > 0;
  assert not (original ? 'translations');
  assert exists (select from public.app_messages where app_id=app and platform='ios'
    and title='Original' and body='First' and publication_id=old_id
    and default_locale is null and translations='{}');
  translated := public.app_control_publish(app,'ios','message',0,first_revision,
    '{"title":"Original","body":"First","presentation":"banner","default_locale":"en",
      "translations":{"fr":{"title":"Origine","body":"Premier"}}}');
  assert exists (select from public.app_messages where app_id=app and platform='ios'
    and publication_id=old_id and translations#>>'{fr,body}'='Premier');
  restored := public.app_control_publish(app,'ios','message',0,translated,null,first_revision);
  assert restored > translated and translated > first_revision;
  assert exists (select from public.app_messages where app_id=app and platform='ios'
    and publication_id=old_id and body='First' and default_locale is null and translations='{}');
  assert jsonb_array_length(public.app_control_read(app,'ios',true)) = 3;
end $$;
rollback;
