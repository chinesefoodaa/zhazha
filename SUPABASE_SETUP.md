# Supabase setup

The site remains hosted on GitHub Pages. Supabase provides email/password
authentication and cloud storage for coach-created workout plans, assignments,
and completion status. Existing personal workout logs remain in each browser's
local storage.

## Configure Supabase

1. Create a Supabase project.
2. In **SQL Editor**, run [`supabase/schema.sql`](supabase/schema.sql).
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

## Set up the coach account

1. Open the website, choose **训练计划**, and sign up using the coach's email.
2. Verify the email if confirmation is enabled.
3. In **SQL Editor**, promote that registered account:

   ```sql
   update public.profiles
   set role = 'coach'
   where email = lower('coach@example.com');
   ```

4. Other users sign up with their email before the coach can assign a plan to
   them. The coach can then find them by their registered email.

Row Level Security is enabled for every application table. Members can read
their own assignments and update their own completion status; coaches can
manage their own plans and see progress for their assignments.
