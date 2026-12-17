-- No client role can access internal objects through the Data API.
create schema app_control_private;
revoke all on schema app_control_private from public, anon, authenticated;
