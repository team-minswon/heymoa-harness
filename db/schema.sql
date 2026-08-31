create table if not exists session (
  session_id       text primary key,
  workflow_key     text,
  actor            text,
  repo             text,
  branch           text,
  runtime          text,
  runtime_version  text,
  harness_rev      text,
  started_at       timestamptz,
  ended_at         timestamptz,
  ingested_at      timestamptz default now()
);

create table if not exists interval (
  interval_id      text primary key,
  session_id       text,
  schema_version   int,
  seq              int,
  state            text,
  state_canonical  text,
  scope            text,
  started_at       timestamptz,
  ended_at         timestamptz,
  seconds          int,
  active_seconds   int,
  outcome          text,
  model            text,
  effort           text,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  denials          int default 0,
  hook_errors      int default 0,
  enrichment       text,
  usage_source     text,
  session_source   text,
  ingested_at      timestamptz default now()
);

create table if not exists interval_skill (
  interval_id      text,
  skill            text,
  plugin           text,
  turns            int,
  primary key (interval_id, skill)
);

create table if not exists interval_subagent (
  agent_id         text primary key,
  interval_id      text,
  turn_id          text,
  agent_type       text,
  started_at       timestamptz,
  ended_at         timestamptz,
  seconds          int,
  input            bigint,
  output           bigint,
  cached           bigint,
  cache_write      bigint,
  ingested_at      timestamptz default now()
);

alter table session enable row level security;
alter table interval enable row level security;
alter table interval_skill enable row level security;
alter table interval_subagent enable row level security;

create policy anon_insert_session on session for insert to anon with check (true);
create policy anon_insert_interval on interval for insert to anon with check (true);
create policy anon_insert_interval_skill on interval_skill for insert to anon with check (true);
create policy anon_insert_interval_subagent on interval_subagent for insert to anon with check (true);

create policy anon_select_session on session for select to anon using (true);
create policy anon_select_interval on interval for select to anon using (true);
create policy anon_select_interval_skill on interval_skill for select to anon using (true);
create policy anon_select_interval_subagent on interval_subagent for select to anon using (true);

create policy anon_update_session on session for update to anon using (true) with check (true);
create policy anon_update_interval on interval for update to anon using (true) with check (true);
create policy anon_update_interval_skill on interval_skill for update to anon using (true) with check (true);
create policy anon_update_interval_subagent on interval_subagent for update to anon using (true) with check (true);
