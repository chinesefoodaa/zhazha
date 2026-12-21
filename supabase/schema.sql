create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null unique,
  role text not null default 'member' check (role in ('coach', 'member')),
  created_at timestamptz not null default now()
);

create table if not exists public.workout_plans (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users (id) on delete cascade,
  title text not null check (length(btrim(title)) > 0),
  description text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.workout_plan_items (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.workout_plans (id) on delete cascade,
  day_label text not null default '',
  exercise_name text not null check (length(btrim(exercise_name)) > 0),
  muscle text not null default '',
  sets integer not null check (sets > 0),
  reps integer not null check (reps > 0),
  target_weight numeric check (target_weight is null or target_weight >= 0),
  notes text not null default '',
  position integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.plan_assignments (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.workout_plans (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  assigned_by uuid not null references auth.users (id) on delete cascade,
  status text not null default 'active' check (status in ('active', 'completed')),
  assigned_at timestamptz not null default now(),
  unique (plan_id, user_id)
);

create table if not exists public.plan_item_completions (
  assignment_id uuid not null references public.plan_assignments (id) on delete cascade,
  item_id uuid not null references public.workout_plan_items (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  completed boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (assignment_id, item_id)
);

create index if not exists workout_plans_created_by_idx
  on public.workout_plans (created_by, created_at desc);
create index if not exists workout_plan_items_plan_position_idx
  on public.workout_plan_items (plan_id, position);
create index if not exists plan_assignments_user_assigned_at_idx
  on public.plan_assignments (user_id, assigned_at desc);
create index if not exists plan_assignments_assigned_by_idx
  on public.plan_assignments (assigned_by, assigned_at desc);
create index if not exists plan_item_completions_user_idx
  on public.plan_item_completions (user_id, updated_at desc);

create or replace function public.is_coach(_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = _user_id and role = 'coach'
  );
$$;

revoke all on function public.is_coach(uuid) from public;
grant execute on function public.is_coach(uuid) to authenticated;

create or replace function public.sync_profile_from_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email)
  values (new.id, lower(new.email))
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists sync_profile_after_auth_insert on auth.users;
create trigger sync_profile_after_auth_insert
  after insert on auth.users
  for each row execute function public.sync_profile_from_auth_user();

drop trigger if exists sync_profile_after_auth_email_update on auth.users;
create trigger sync_profile_after_auth_email_update
  after update of email on auth.users
  for each row execute function public.sync_profile_from_auth_user();

alter table public.profiles enable row level security;
alter table public.workout_plans enable row level security;
alter table public.workout_plan_items enable row level security;
alter table public.plan_assignments enable row level security;
alter table public.plan_item_completions enable row level security;

grant select on public.profiles to authenticated;
grant select, insert, update, delete on public.workout_plans to authenticated;
grant select, insert, update, delete on public.workout_plan_items to authenticated;
grant select, insert, update, delete on public.plan_assignments to authenticated;
grant select, insert, update, delete on public.plan_item_completions to authenticated;

drop policy if exists "Profiles visible to owner and coaches" on public.profiles;
create policy "Profiles visible to owner and coaches"
  on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_coach(auth.uid()));

drop policy if exists "Owners and assigned members can read plans" on public.workout_plans;
create policy "Owners and assigned members can read plans"
  on public.workout_plans for select to authenticated
  using (
    created_by = auth.uid()
    or exists (
      select 1 from public.plan_assignments a
      where a.plan_id = workout_plans.id and a.user_id = auth.uid()
    )
  );

drop policy if exists "Coaches manage their own plans" on public.workout_plans;
create policy "Coaches manage their own plans"
  on public.workout_plans for all to authenticated
  using (created_by = auth.uid() and public.is_coach(auth.uid()))
  with check (created_by = auth.uid() and public.is_coach(auth.uid()));

drop policy if exists "Owners and assigned members can read plan items" on public.workout_plan_items;
create policy "Owners and assigned members can read plan items"
  on public.workout_plan_items for select to authenticated
  using (
    exists (
      select 1 from public.workout_plans p
      where p.id = workout_plan_items.plan_id and p.created_by = auth.uid()
    )
    or exists (
      select 1 from public.plan_assignments a
      where a.plan_id = workout_plan_items.plan_id and a.user_id = auth.uid()
    )
  );

drop policy if exists "Coaches manage items in their own plans" on public.workout_plan_items;
create policy "Coaches manage items in their own plans"
  on public.workout_plan_items for all to authenticated
  using (
    public.is_coach(auth.uid())
    and exists (
      select 1 from public.workout_plans p
      where p.id = workout_plan_items.plan_id and p.created_by = auth.uid()
    )
  )
  with check (
    public.is_coach(auth.uid())
    and exists (
      select 1 from public.workout_plans p
      where p.id = workout_plan_items.plan_id and p.created_by = auth.uid()
    )
  );

drop policy if exists "Members and plan owners can read assignments" on public.plan_assignments;
create policy "Members and plan owners can read assignments"
  on public.plan_assignments for select to authenticated
  using (
    user_id = auth.uid()
    or (assigned_by = auth.uid() and public.is_coach(auth.uid()))
  );

drop policy if exists "Coaches assign their plans to members" on public.plan_assignments;
create policy "Coaches assign their plans to members"
  on public.plan_assignments for insert to authenticated
  with check (
    assigned_by = auth.uid()
    and public.is_coach(auth.uid())
    and exists (
      select 1 from public.workout_plans p
      where p.id = plan_assignments.plan_id and p.created_by = auth.uid()
    )
    and exists (
      select 1 from public.profiles m
      where m.id = plan_assignments.user_id and m.role = 'member'
    )
  );

drop policy if exists "Coaches update their assignments" on public.plan_assignments;
create policy "Coaches update their assignments"
  on public.plan_assignments for update to authenticated
  using (assigned_by = auth.uid() and public.is_coach(auth.uid()))
  with check (
    assigned_by = auth.uid()
    and public.is_coach(auth.uid())
    and exists (
      select 1 from public.workout_plans p
      where p.id = plan_assignments.plan_id and p.created_by = auth.uid()
    )
    and exists (
      select 1 from public.profiles m
      where m.id = plan_assignments.user_id and m.role = 'member'
    )
  );

drop policy if exists "Coaches delete their assignments" on public.plan_assignments;
create policy "Coaches delete their assignments"
  on public.plan_assignments for delete to authenticated
  using (assigned_by = auth.uid() and public.is_coach(auth.uid()));

drop policy if exists "Members and coaches can read item completions" on public.plan_item_completions;
create policy "Members and coaches can read item completions"
  on public.plan_item_completions for select to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1
      from public.plan_assignments a
      join public.workout_plans p on p.id = a.plan_id
      where a.id = plan_item_completions.assignment_id
        and p.created_by = auth.uid()
        and public.is_coach(auth.uid())
    )
  );

drop policy if exists "Members record their own plan completions" on public.plan_item_completions;
create policy "Members record their own plan completions"
  on public.plan_item_completions for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1
      from public.plan_assignments a
      join public.workout_plan_items i
        on i.id = plan_item_completions.item_id and i.plan_id = a.plan_id
      where a.id = plan_item_completions.assignment_id
        and a.user_id = auth.uid()
    )
  );

drop policy if exists "Members update their own plan completions" on public.plan_item_completions;
create policy "Members update their own plan completions"
  on public.plan_item_completions for update to authenticated
  using (
    user_id = auth.uid()
    and exists (
      select 1 from public.plan_assignments a
      where a.id = plan_item_completions.assignment_id and a.user_id = auth.uid()
    )
  )
  with check (
    user_id = auth.uid()
    and exists (
      select 1
      from public.plan_assignments a
      join public.workout_plan_items i
        on i.id = plan_item_completions.item_id and i.plan_id = a.plan_id
      where a.id = plan_item_completions.assignment_id
        and a.user_id = auth.uid()
    )
  );

drop policy if exists "Members delete their own plan completions" on public.plan_item_completions;
create policy "Members delete their own plan completions"
  on public.plan_item_completions for delete to authenticated
  using (
    user_id = auth.uid()
    and exists (
      select 1 from public.plan_assignments a
      where a.id = plan_item_completions.assignment_id and a.user_id = auth.uid()
    )
  );

-- After registering the coach account, promote it from the Supabase SQL editor:
-- update public.profiles set role = 'coach' where email = lower('coach@example.com');
