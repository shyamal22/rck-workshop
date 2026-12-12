-- =====================================================================
--  RCK Dispatch — database schema
--  Paste this whole file into Supabase → SQL Editor → Run. Safe to
--  re-run: everything is "if not exists" / "drop policy if exists".
--
--  It can share a Supabase project with RCK Workshop — none of the table
--  or bucket names clash.
-- =====================================================================

create extension if not exists pgcrypto;

-- ------------------------------------------------------------ projects
-- A project is one job: a site, a type of work, and a span of days.
-- planned → ongoing → completed, and nothing else.
create table if not exists projects (
  id             uuid primary key default gen_random_uuid(),
  number         bigserial,                      -- JOB-0001, JOB-0002 ...
  name           text not null,
  client         text not null default '',
  site           text not null default '',       -- address or description
  work_type      text not null default 'other',  -- milling|paving|other …
  description    text not null default '',       -- scope in a sentence or two
  status         text not null default 'planned'
                 check (status in ('planned','ongoing','completed')),
  start_date     date,                           -- planned first day on site
  end_date       date,                           -- planned last day on site
  supervisor     text not null default '',       -- who is running it on site
  contact        text not null default '',       -- client contact / phone
  created_by     text not null default '',
  created_at     timestamptz not null default now(),
  started_at     timestamptz,                    -- when work actually began
  started_by     text not null default '',
  completed_at   timestamptz,
  completed_by   text not null default '',
  completion_notes text not null default '',
  archived       boolean not null default false, -- hidden from the board, history kept
  -- What the job is worth and what it cost us. Entered by the office or a
  -- director, never shown on a site phone. Left null until somebody knows.
  contract_value numeric,
  actual_cost    numeric,
  -- Which crew is on it. Blank until the office assigns one.
  crew           text not null default '',
  -- The office's say-so that the job is scoped. A planned job glows orange
  -- on the board until it is. Its forward works line says the same thing.
  scoped         boolean not null default false,
  updated_at     timestamptz not null default now()
);

-- Columns added after the first release. "create table if not exists" above
-- does nothing to a table that already exists, so they are added here too —
-- which is what makes this file safe to re-run over a live database.
alter table projects add column if not exists contract_value numeric;
alter table projects add column if not exists actual_cost    numeric;
alter table projects add column if not exists crew           text not null default '';
alter table projects add column if not exists scoped boolean not null default false;
-- A job made from a forward works line that was already scoped is scoped too.
update projects p set scoped = true from forward_works f where f.project_id = p.id and f.scoped and not p.scoped;
alter table projects add column if not exists actual_invoice numeric;
alter table projects add column if not exists variations     numeric;
alter table projects add column if not exists pnl_notes      text not null default '';

create index if not exists projects_crew_idx on projects (crew);

create index if not exists projects_status_idx on projects (status);
create index if not exists projects_dates_idx  on projects (start_date, end_date);

-- ------------------------------------------------------------ documents
-- Everything the office puts on the job: PMP, scope, job cards, TMP,
-- drawings, spreadsheets, photos of the mark-out — any file at all.
--
-- audience decides who sees it:
--   all         everyone on the job
--   supervisor  the site crew (office sees it too — they put it there)
--   office      office only; supervisors never see it listed
create table if not exists project_docs (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references projects(id) on delete cascade,
  kind         text not null default 'other',   -- pmp|scope|jobcard|tmp|swms|drawing|permit|other
  title        text not null default '',
  audience     text not null default 'all'
               check (audience in ('all','supervisor','office')),
  file_name    text not null default '',
  file_url     text not null default '',
  file_type    text not null default '',
  file_size    bigint not null default 0,
  notes        text not null default '',
  uploaded_by  text not null default '',
  uploaded_at  timestamptz not null default now()
);

create index if not exists project_docs_project_idx on project_docs (project_id, uploaded_at);

-- ------------------------------------------------------------- people
-- A person is only ever a name typed into Settings — there are no accounts
-- in this app and there is no wish for any. This table hangs the few things
-- that belong to a person rather than to a device off that name, so a photo
-- set on Tane's phone is the one the office sees when it prints Tane's day.
--
-- name_key is the name folded to lower case, which is how the rest of the
-- app decides two entries were written by the same person.
create table if not exists crew_people (
  id           uuid primary key default gen_random_uuid(),
  name_key     text not null unique,
  name         text not null default '',
  photo_url    text not null default '',
  photo_name   text not null default '',
  role         text not null default '',
  updated_at   timestamptz not null default now(),
  updated_by   text not null default ''
);

create index if not exists crew_people_key_idx on crew_people (name_key);

-- ------------------------------------------------------- forward works
-- The outline of the months ahead, kept by the office by hand: one line
-- per piece of work — who it is for, where, which crew, day or night, and
-- what it is worth. A job is made from a line on purpose, never by itself;
-- project_id is set when that happens so the line can point at its job.
create table if not exists forward_works (
  id             uuid primary key default gen_random_uuid(),
  month          date not null,                  -- the first of the month
  client         text not null default '',
  site           text not null default '',
  crew           text not null default '',       -- a key from CREWS in app.js, or '' until decided
  shift          text not null default 'day' check (shift in ('day','night')),
  work_date      date,                           -- the day on site; the month is the month of this day
  days           integer not null default 1,     -- how many days from work_date, for a spell on site
  invoice_value  numeric,
  scoped         boolean not null default false, -- the office's say-so; shows pink until it is
  docs           jsonb not null default '[]'::jsonb, -- [{kind, name, url, type, size}]: scope, quote, plans, job details…
  scope_url      text not null default '',       -- the first release's single scope document; the list above carries it now
  scope_name     text not null default '',
  scope_type     text not null default '',
  notes          text not null default '',
  project_id     uuid references projects (id) on delete set null,
  created_at     timestamptz not null default now(),
  created_by     text not null default '',
  updated_at     timestamptz not null default now(),
  updated_by     text not null default ''
);

-- Columns added after the first release; "create table if not exists"
-- above does nothing on a database that already has the table.
alter table forward_works add column if not exists work_date date;
alter table forward_works add column if not exists days integer not null default 1;
alter table forward_works add column if not exists scope_url  text not null default '';
alter table forward_works add column if not exists scope_name text not null default '';
alter table forward_works add column if not exists scope_type text not null default '';
alter table forward_works add column if not exists scoped boolean not null default false;
alter table forward_works add column if not exists docs jsonb not null default '[]'::jsonb;
-- A scope document attached before the list existed becomes the list's first entry.
update forward_works
   set docs = jsonb_build_array(jsonb_build_object('kind', 'scope', 'url', scope_url, 'name', scope_name, 'type', scope_type)),
       scope_url = '', scope_name = '', scope_type = ''
 where scope_url <> '' and docs = '[]'::jsonb;

create index if not exists forward_works_month_idx on forward_works (month);
create index if not exists forward_works_day_idx   on forward_works (work_date);

-- --------------------------------------------------------- job costing
-- One line of what a finished job actually cost: a description and an
-- amount. The costing is filled in after the job is done, so there is no
-- estimate to keep in step with — what is here is what it came to.
create table if not exists job_costs (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid not null references projects(id) on delete cascade,
  kind         text not null default 'other',   -- kept from the old form; nothing writes it now
  label        text not null default '',        -- the description typed in
  unit         text not null default '',        -- tonnes, hours, loads …
  amount       numeric,                         -- what this line actually cost
  -- Kept so costings entered under the old quantity-times-rate form still
  -- read correctly. Nothing writes to them any more.
  qty          numeric,
  rate         numeric,
  actual_qty   numeric,
  actual_rate  numeric,
  sort         integer not null default 0,
  created_at   timestamptz not null default now(),
  created_by   text not null default ''
);

-- Added after the first release, so an existing job_costs table gets it too.
alter table job_costs add column if not exists amount numeric;

create index if not exists job_costs_project_idx on job_costs (project_id, sort);

-- --------------------------------------------------------- job diary
-- One row per thing that happened on site, in order: on site, prestart,
-- milling start, paving stop, a delay, a note. Photos ride along in
-- files as [{name,url,type,size}].
create table if not exists diary_entries (
  id           uuid primary key default gen_random_uuid(),
  -- Null means the entry is not about a job: somebody's own diary for the
  -- day. Everything else about it is the same.
  project_id   uuid references projects(id) on delete cascade,
  entry_date   date not null default current_date,
  at           timestamptz not null default now(),  -- when it happened
  kind         text not null default 'note',        -- see ENTRY_TYPES in app.js
  label        text not null default '',            -- shown name, so added types survive
  body         text not null default '',
  files        jsonb not null default '[]'::jsonb,
  author       text not null default '',
  role         text not null default '',
  created_at   timestamptz not null default now()
);

-- Added after the first release: an entry no longer has to belong to a job,
-- so an existing table has the constraint lifted here.
alter table diary_entries alter column project_id drop not null;

-- The crew screen reads a whole day across every job and person at once.
create index if not exists diary_day_idx on diary_entries (entry_date, at);

create index if not exists diary_project_idx on diary_entries (project_id, entry_date, at);

-- keep updated_at honest even if a client forgets to set it
create or replace function touch_project() returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

drop trigger if exists projects_touch on projects;
create trigger projects_touch before update on projects
  for each row execute function touch_project();

-- =====================================================================
--  Access
--
--  Like RCK Workshop, this is an internal tool with no logins: every
--  device uses the same public "anon" key, so anyone who has the app URL
--  and that key can read and write. That is deliberate — the crew have no
--  password to lose. The office/supervisor split is about keeping the app
--  simple to use, not about secrecy: don't put anything you would mind an
--  RCK phone seeing into the app, and don't publish the link outside RCK.
--
--  That now includes the costing. The app shows job_costs, margins and the
--  P&L to a Director device only, but the database does not: anyone holding
--  the anon key can read this table directly. If the margins must be secret
--  from everyone but the directors, the app needs real accounts — see the
--  RCK HR app, which is built that way.
-- =====================================================================
alter table projects      enable row level security;
alter table project_docs  enable row level security;
alter table diary_entries enable row level security;
alter table job_costs     enable row level security;
alter table crew_people   enable row level security;
alter table forward_works enable row level security;

drop policy if exists projects_all      on projects;
drop policy if exists project_docs_all  on project_docs;
drop policy if exists diary_entries_all on diary_entries;
drop policy if exists job_costs_all     on job_costs;
drop policy if exists crew_people_all   on crew_people;
drop policy if exists forward_works_all on forward_works;

create policy projects_all      on projects      for all to anon, authenticated using (true) with check (true);
create policy project_docs_all  on project_docs  for all to anon, authenticated using (true) with check (true);
create policy diary_entries_all on diary_entries for all to anon, authenticated using (true) with check (true);
create policy job_costs_all     on job_costs     for all to anon, authenticated using (true) with check (true);
create policy crew_people_all   on crew_people   for all to anon, authenticated using (true) with check (true);
create policy forward_works_all on forward_works for all to anon, authenticated using (true) with check (true);

-- =====================================================================
--  File storage — job paperwork and site photos
-- =====================================================================
insert into storage.buckets (id, name, public)
values ('dispatch-files', 'dispatch-files', true)
on conflict (id) do update set public = true;

drop policy if exists dispatch_files_read  on storage.objects;
drop policy if exists dispatch_files_write on storage.objects;

create policy dispatch_files_read on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'dispatch-files');

create policy dispatch_files_write on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'dispatch-files');
