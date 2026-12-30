# Supabase setup

The site remains hosted on GitHub Pages. Supabase provides email/password
authentication and cloud storage for coach-created workout plans, assignments,
coach/member matches, and a shared copy of matched members' training logs.
The original page and the v2 preview use the same Supabase project and plan
tables. Workout logs remain in each browser's local storage as the source of
truth.

## Configure Supabase

1. Create a Supabase project.
2. In **SQL Editor**, run [`supabase/schema.sql`](supabase/schema.sql) for a
   new project. For an existing project that already has schema version 1,
   run [`supabase/migrations/002_exercise_catalog_fields.sql`](supabase/migrations/002_exercise_catalog_fields.sql)
   before creating plans from the v2 preview. It adds separate exercise
   catalog ID and equipment brand columns to plan items.
3. In **Authentication → URL Configuration**, set the Site URL to
   `https://chinesefoodaa.github.io/zhazha/` and add that URL to the redirect
   allow list.
4. In **Authentication → Providers**, enable Email. Email confirmation is
   recommended.
5. Copy the Project URL and the project's **publishable key** into
   `supabase-config.js`:

   ```js
   window.APP_SUPABASE_CONFIG = {
     url: 'https://YOUR_PROJECT.supabase.co',
     publishableKey: 'YOUR_SUPABASE_PUBLISHABLE_KEY'
   };
   ```

   This key is intended for browser use. Never put a `service_role` key in this
   repository or in the page.

## Apply the schema to Supabase

For an existing project that already has schema version 1, apply the targeted
exercise catalog migration:

1. Sign in to the Supabase Dashboard and select the project used by the site.
2. Open **SQL Editor**, choose **New query**, then open this repository's
    `supabase/migrations/002_exercise_catalog_fields.sql` and copy the file
    into the query editor.
3. Click **Run** and wait for Supabase to report that the query succeeded.
4. Confirm the new objects exist with:

    ```sql
    select
      to_regclass('public.coach_members') as coach_members,
      to_regclass('public.coach_member_notes') as coach_member_notes,
      to_regclass('public.member_workout_logs') as member_workout_logs,
      to_regclass('public.app_schema_migrations') as schema_migrations;

    select column_name
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'workout_plan_items'
      and column_name in ('exercise_id', 'brand_name')
    order by column_name;

    select version, applied_at
    from public.app_schema_migrations
    where version in (1, 2)
    order by version;
    ```

The schema creates the coach/member matching, private-note, and shared
training-log tables, adds per-set results and structured exercise ID/brand
fields for plan items, refreshes row-level security policies, and links
existing members to the coach who most recently assigned them a plan. It does
not erase workout plans or training records. It is safe to rerun: the legacy
member backfill and schema versions are recorded once in
`app_schema_migrations`.

## Set up the coach account

1. Open the website, choose **训练计划**, and sign up using the coach's email.
2. Verify the email if confirmation is enabled.
3. In **SQL Editor**, promote that registered account:

   ```sql
   update public.profiles
   set role = 'coach'
   where email = lower('coach@example.com');
   ```

4. Other users sign up before the coach can match them. In **成员管理**, the
   coach can choose a registered account from the list, add a coach-only
   display name, and match the account. A member can be matched to only one
   coach at a time; each coach account can manage its own matched members.
5. Assign plans from the matched-member selector on each plan. Members open an
   assigned plan with **打开为新训练日**; its exercises and target sets,
   weights, and reps are copied into their normal workout log, where they can
   edit and record each set. While matched to a coach, all local training
   history—including records created before the match—is synchronized to that
   coach and shown in **成员管理 → 训练记录**. New and edited records sync
   automatically. The cloud copy does not mark the assigned plan complete.
   Cancelling a match requires two confirmations; it hides that coach's plans
   from the member and stops further syncing, while preserving assignments and
   already-synchronized cloud records. The former coach loses access to those
   records. The member can then match with another coach.

Row Level Security is enabled for every application table. Coaches can browse
registered member emails, but a member's display name is private to the coach
who set it. Members can read plans only from their currently matched coach.
Coaches can manage their own plans, see their assignments, and view the
training records synchronized by their matched members. Legacy cloud
completion records are retained but are no longer updated by the member plan
interface.
