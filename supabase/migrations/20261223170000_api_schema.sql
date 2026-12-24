-- What the apps may call: the functions in the schema api, and nothing else. It never holds a table or a view.
-- Tables stay in public. Row Level Security and their select rights still count there: they are the second wall, and
-- the functions that read run with the rights of the caller.
-- Reason: the size of an answer and the number of requests have limits, and nobody may get around them.

create schema api;
grant usage on schema api to authenticated;
-- New objects in here are closed for everybody, as in private: lock_down_api has removed the only default right.

alter function public.save_profile(uuid, uuid, bigint, jsonb) set schema api;
alter function public.sync_overview() set schema api;

-- Which schemas the Data API shows. Set on its role, this wins over the settings of the project (PostgREST,
-- "in-database configuration"). So a forgotten or changed setting in the dashboard can never open the tables.
-- A dump of the database does not contain it: after a restore into another project it has to be set again.
alter role authenticator set pgrst.db_schemas = 'api';
notify pgrst, 'reload config';
