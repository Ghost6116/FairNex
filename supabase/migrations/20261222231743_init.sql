-- Extensions FairNex needs. Tables come in phase 1.
-- gen_random_uuid() is built into Postgres, so ids need no extension.
-- pgTAP is left out on purpose: `supabase test db` adds it for the test run only.

-- Scheduled jobs: recurring expenses and the daily currency rates.
create extension if not exists pg_cron with schema pg_catalog;

-- Lets a scheduled job call an Edge Function over HTTP.
create extension if not exists pg_net with schema extensions;
