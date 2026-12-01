-- Supabase starter schema for Hamdars Social 8.
-- Run in Supabase SQL Editor. Roles are assigned by a trusted administrator only.
create extension if not exists pgcrypto;

do $$ begin
  create type public.app_role as enum ('student','parent','teacher','vice','admin');
exception when duplicate_object then null; end $$;

create table if not exists public.schools (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default 'کاربر',
  role public.app_role not null default 'student',
  school_id uuid references public.schools(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.classes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  title text not null,
  grade smallint not null default 8 check (grade between 1 and 12),
  teacher_id uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.enrollments (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(class_id, student_id)
);

-- Parent-child links must be verified by school staff; parents cannot link arbitrary students.
create table if not exists public.guardian_links (
  id uuid primary key default gen_random_uuid(),
  guardian_id uuid not null references public.profiles(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  verified_by uuid references public.profiles(id) on delete set null,
  verified_at timestamptz,
  unique(guardian_id, student_id),
  check (guardian_id <> student_id)
);

create table if not exists public.assessments (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  class_id uuid references public.classes(id) on delete set null,
  created_by uuid not null references public.profiles(id) on delete restrict,
  title text not null,
  assessment_type text not null check (assessment_type in ('quiz','classroom','monthly_1','monthly_2','monthly_3','monthly_4','monthly_5','midterm','final')),
  lesson_ids integer[] not null default '{}',
  question_ids text[] not null default '{}',
  duration_minutes integer not null default 20 check (duration_minutes between 1 and 240),
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.grades (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  class_id uuid references public.classes(id) on delete set null,
  student_id uuid not null references public.profiles(id) on delete cascade,
  teacher_id uuid not null references public.profiles(id) on delete restrict,
  assessment_id uuid references public.assessments(id) on delete set null,
  title text not null,
  category text not null default 'مستمر',
  score numeric(5,2) not null check (score between 0 and 20),
  max_score numeric(5,2) not null default 20 check (max_score > 0),
  feedback text,
  created_at timestamptz not null default now()
);

create table if not exists public.assessment_results (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid references public.assessments(id) on delete set null,
  school_id uuid not null references public.schools(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  correct_count integer not null default 0 check (correct_count >= 0),
  total_count integer not null check (total_count > 0),
  score numeric(5,2) not null check (score between 0 and 20),
  percent numeric(5,2) not null check (percent between 0 and 100),
  created_at timestamptz not null default now()
);

create table if not exists public.lesson_completions (
  student_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id integer not null check (lesson_id between 1 and 24),
  completed_at timestamptz not null default now(),
  primary key(student_id, lesson_id)
);

-- Utility functions use SECURITY DEFINER to avoid recursive RLS evaluation.
create or replace function public.current_app_role()
returns public.app_role language sql stable security definer set search_path=public
as $$ select role from public.profiles where id=auth.uid() $$;

create or replace function public.current_school_id()
returns uuid language sql stable security definer set search_path=public
as $$ select school_id from public.profiles where id=auth.uid() $$;

create or replace function public.is_school_staff(target_school uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles p where p.id=auth.uid() and p.school_id=target_school and p.role in ('teacher','vice','admin')) $$;

create or replace function public.is_guardian_of(target_student uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.guardian_links g where g.guardian_id=auth.uid() and g.student_id=target_student and g.verified_at is not null) $$;

create or replace function public.is_teacher_of_class(target_class uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.classes c where c.id=target_class and c.teacher_id=auth.uid()) $$;

-- Automatically create a least-privilege student profile for new auth users.
create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer set search_path=public
as $$ begin
  insert into public.profiles(id,full_name,role)
  values(new.id,coalesce(new.raw_user_meta_data->>'full_name','کاربر'),'student')
  on conflict(id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created_hamdars on auth.users;
create trigger on_auth_user_created_hamdars after insert on auth.users
for each row execute procedure public.handle_new_auth_user();

alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.enrollments enable row level security;
alter table public.guardian_links enable row level security;
alter table public.assessments enable row level security;
alter table public.grades enable row level security;
alter table public.assessment_results enable row level security;
alter table public.lesson_completions enable row level security;

-- Profiles: users can see themselves; guardians see verified children; staff see their school.
create policy profiles_read on public.profiles for select to authenticated
using (id=auth.uid() or public.is_guardian_of(id) or (school_id=public.current_school_id() and public.current_app_role() in ('teacher','vice','admin')));
-- No direct insert/update/delete grants for profiles: role and school assignment must be performed
-- by a trusted backend/admin workflow, never by the browser client.
revoke insert, update, delete on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

create policy classes_read on public.classes for select to authenticated
using (school_id=public.current_school_id() or exists(select 1 from public.enrollments e where e.class_id=id and e.student_id=auth.uid()));
create policy classes_staff_manage on public.classes for all to authenticated
using (public.is_school_staff(school_id)) with check (public.is_school_staff(school_id));

create policy enrollments_read on public.enrollments for select to authenticated
using (student_id=auth.uid() or public.is_guardian_of(student_id) or exists(select 1 from public.classes c where c.id=class_id and public.is_school_staff(c.school_id)));
create policy enrollments_staff_manage on public.enrollments for all to authenticated
using (exists(select 1 from public.classes c where c.id=class_id and public.is_school_staff(c.school_id)))
with check (exists(select 1 from public.classes c where c.id=class_id and public.is_school_staff(c.school_id)));

create policy guardian_links_read on public.guardian_links for select to authenticated
using (
  guardian_id=auth.uid() or student_id=auth.uid()
  or exists(select 1 from public.profiles s where s.id=student_id and s.school_id=public.current_school_id()
            and public.current_app_role() in ('teacher','vice','admin'))
);
create policy guardian_links_staff_manage on public.guardian_links for all to authenticated
using (
  public.current_app_role() in ('vice','admin')
  and exists(select 1 from public.profiles g where g.id=guardian_id and g.role='parent' and g.school_id=public.current_school_id())
  and exists(select 1 from public.profiles s where s.id=student_id and s.role='student' and s.school_id=public.current_school_id())
)
with check (
  public.current_app_role() in ('vice','admin')
  and verified_by=auth.uid() and verified_at is not null
  and exists(select 1 from public.profiles g where g.id=guardian_id and g.role='parent' and g.school_id=public.current_school_id())
  and exists(select 1 from public.profiles s where s.id=student_id and s.role='student' and s.school_id=public.current_school_id())
);

create policy assessments_read on public.assessments for select to authenticated
using (
  created_by=auth.uid()
  or public.is_school_staff(school_id)
  or (is_published and class_id in (select e.class_id from public.enrollments e where e.student_id=auth.uid()))
  or (is_published and class_id in (select e.class_id from public.enrollments e join public.guardian_links g on g.student_id=e.student_id where g.guardian_id=auth.uid() and g.verified_at is not null))
);
create policy assessments_teacher_insert on public.assessments for insert to authenticated
with check (created_by=auth.uid() and public.current_app_role() in ('teacher','vice','admin') and school_id=public.current_school_id());
create policy assessments_staff_update on public.assessments for update to authenticated
using (created_by=auth.uid() or public.is_school_staff(school_id))
with check (public.is_school_staff(school_id));

create policy grades_read on public.grades for select to authenticated
using (student_id=auth.uid() or public.is_guardian_of(student_id) or public.is_school_staff(school_id));
create policy grades_teacher_insert on public.grades for insert to authenticated
with check (
 teacher_id=auth.uid() and public.current_app_role() in ('teacher','vice','admin')
 and school_id=public.current_school_id()
 and (class_id is null or public.is_teacher_of_class(class_id) or public.current_app_role() in ('vice','admin'))
);
create policy grades_staff_update on public.grades for update to authenticated
using (
  school_id=public.current_school_id()
  and (teacher_id=auth.uid() or public.current_app_role() in ('vice','admin'))
)
with check (
  school_id=public.current_school_id()
  and (teacher_id=auth.uid() or public.current_app_role() in ('vice','admin'))
);

create policy results_read on public.assessment_results for select to authenticated
using (student_id=auth.uid() or public.is_guardian_of(student_id) or public.is_school_staff(school_id));
-- Assessment scores must be written by a trusted Edge Function/server after validating answers.
-- Do not grant direct client INSERT on assessment_results; otherwise students could forge scores.
revoke insert on public.assessment_results from authenticated;

create policy completion_read on public.lesson_completions for select to authenticated
using (
  student_id=auth.uid() or public.is_guardian_of(student_id)
  or exists(select 1 from public.profiles s where s.id=student_id and s.school_id=public.current_school_id()
            and public.current_app_role() in ('teacher','vice','admin'))
);
create policy completion_write on public.lesson_completions for all to authenticated
using (student_id=auth.uid()) with check (student_id=auth.uid());

-- Schools are provisioned by trusted administrators. No public insert policy is created.
grant select on public.schools, public.classes, public.enrollments, public.guardian_links,
  public.assessments, public.grades, public.assessment_results, public.lesson_completions to authenticated;
grant insert, update, delete on public.classes, public.enrollments, public.guardian_links to authenticated;
grant insert, update on public.assessments, public.grades to authenticated;
-- No direct client insert permission on assessment_results by design.
grant insert, update, delete on public.lesson_completions to authenticated;
