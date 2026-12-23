begin;
select plan(3);

select has_extension('pg_catalog', 'pg_cron', 'pg_cron is enabled');
select has_extension('extensions', 'pg_net', 'pg_net is enabled');

-- Guards the rule "every table has Row Level Security" from the first table onwards.
select is_empty(
  $$
    select c.oid::regclass::text
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not c.relrowsecurity
  $$,
  'every table in public has row level security enabled'
);

select * from finish();
rollback;
