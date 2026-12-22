-- CI only, in a disposable local 1.0.1 database. Keep one real RPC revision.
begin;
insert into auth.users (id, email)
values ('73000000-0000-4000-8000-000000000001', 'upgrade@example.invalid');
insert into app_control_private.admins (user_id, app_id)
values ('73000000-0000-4000-8000-000000000001', 'com.example.upgrade');
set local role authenticated;
set local request.jwt.claim.sub = '73000000-0000-4000-8000-000000000001';
select public.app_control_publish('com.example.upgrade', 'ios', 'message', 0, 0,
  '{"title":"Original","body":"First","presentation":"banner"}');
commit;
