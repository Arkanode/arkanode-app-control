-- Local fixtures only. Do not include this seed when deploying migrations.
create or replace view app_control_private.demo_targets (app_id, platform) as
values
  ('com.example.almanac', 'ios'),
  ('com.example.almanac', 'android'),
  ('com.example.sketchbook', 'ios'),
  ('com.example.sketchbook', 'android');
