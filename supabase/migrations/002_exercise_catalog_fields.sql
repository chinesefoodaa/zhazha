begin;

alter table public.workout_plan_items
  add column if not exists exercise_id text,
  add column if not exists brand_name text not null default '';

comment on column public.workout_plan_items.exercise_id is
  'Stable exercise catalog ID from the app; no foreign key because the catalog is client-defined.';
comment on column public.workout_plan_items.brand_name is
  'Selected equipment brand/model, stored separately from the exercise name.';

insert into public.app_schema_migrations (version)
values (2)
on conflict (version) do nothing;

notify pgrst, 'reload schema';

commit;
