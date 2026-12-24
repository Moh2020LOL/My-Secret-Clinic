-- إدارة عيادتي — مخطط Supabase (PostgreSQL)
-- الأوقات محفوظة بتوقيت العيادة المحلي: day (تاريخ) + start_min (دقائق من منتصف الليل)

create table public.clinics (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text,
  phone text,
  country_code text not null default '970',
  session_min int not null default 20 check (session_min between 5 and 480),
  buffer_min int not null default 0 check (buffer_min between 0 and 120),
  bot_mode text not null default 'off' check (bot_mode in ('off','rules','ai')),
  created_at timestamptz not null default now()
);

create table public.staff (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  user_id uuid not null unique references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null check (role in ('admin','doctor','secretary')),
  is_doctor smallint not null default 0 check (is_doctor in (0,1)),
  unique (id, clinic_id)
);

create table public.working_hours (
  id uuid primary key,
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  doctor_id uuid not null,
  weekday int not null check (weekday between 1 and 7), -- 1=الاثنين .. 7=الأحد
  is_off smallint not null default 0 check (is_off in (0,1)),
  start_min int not null check (start_min between 0 and 1439),
  end_min int not null check (end_min between 1 and 1440),
  unique (doctor_id, weekday),
  check (end_min > start_min),
  foreign key (doctor_id, clinic_id) references public.staff(id, clinic_id) on delete cascade
);

create table public.day_overrides (
  id uuid primary key,
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  doctor_id uuid not null,
  day date not null,
  is_off smallint not null default 0 check (is_off in (0,1)),
  start_min int not null check (start_min between 0 and 1439),
  end_min int not null check (end_min between 1 and 1440),
  unique (doctor_id, day),
  check (end_min > start_min),
  foreign key (doctor_id, clinic_id) references public.staff(id, clinic_id) on delete cascade
);

create table public.patients (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) > 0),
  phone text not null,      -- غير فريد: رقم واحد قد يخص عدة مرضى (عائلة)
  phone_key text not null,  -- آخر 9 أرقام، للمطابقة مع واتساب/تلغرام
  gender text check (gender in ('male','female')),
  national_id text,
  birth_year int check (birth_year between 1900 and 2200), -- بدل العمر حتى لا يتقادم
  allergies text,
  chronic_diseases text,
  current_medications text,
  family_history text,
  insurance_company text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, clinic_id)
);
create index patients_phone_idx on public.patients (clinic_id, phone_key);

create table public.field_settings (
  id uuid primary key,
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  doctor_id uuid not null,
  field_key text not null,
  enabled smallint not null default 1 check (enabled in (0,1)),
  unique (doctor_id, field_key),
  foreign key (doctor_id, clinic_id) references public.staff(id, clinic_id) on delete cascade
);

create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  doctor_id uuid not null,
  patient_id uuid not null,
  day date not null,
  start_min int not null check (start_min between 0 and 1439),
  duration_min int not null check (duration_min between 5 and 480),
  kind text not null default 'normal' check (kind in ('normal','exception')),
  status text not null default 'upcoming'
    check (status in ('upcoming','waiting','in_exam','completed','cancelled')),
  source text not null default 'manual' check (source in ('manual','bot','ai')),
  chief_complaint text,
  needs_review smallint not null default 0 check (needs_review in (0,1)),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (doctor_id, clinic_id) references public.staff(id, clinic_id),
  foreign key (patient_id, clinic_id) references public.patients(id, clinic_id) on delete cascade
);
create index appointments_day_idx on public.appointments (clinic_id, doctor_id, day);

create table public.patient_files (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null,
  category text not null check (category in ('allergy','insurance','exam','xray','lab')),
  storage_path text not null,
  size_bytes int not null default 0,
  created_at timestamptz not null default now(),
  foreign key (patient_id, clinic_id) references public.patients(id, clinic_id) on delete cascade,
  check (storage_path like clinic_id::text || '/%')
);

create function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
create trigger patients_touch before update on public.patients
  for each row execute function public.touch_updated_at();
create trigger appointments_touch before update on public.appointments
  for each row execute function public.touch_updated_at();

-- كشف التضارب على السيرفر: لا نرفض الحجز القادم من جهاز كان أوفلاين، بل نعلّمه للمراجعة.
create function public.flag_conflicts() returns trigger
language plpgsql security definer set search_path = public as $$
declare buf int;
begin
  if tg_op = 'UPDATE'
     and new.doctor_id = old.doctor_id and new.day = old.day
     and new.start_min = old.start_min and new.duration_min = old.duration_min
     and new.kind = old.kind
     and not (old.status = 'cancelled' and new.status <> 'cancelled') then
    -- لم يتغير الوقت: تجاهل ما يرسله العميل
    new.needs_review := case when new.status = 'cancelled' then 0 else old.needs_review end;
    return new;
  end if;

  new.needs_review := 0;
  if new.status = 'cancelled' or new.kind = 'exception' then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtext(new.doctor_id::text || new.day::text));
  select buffer_min into buf from clinics where id = new.clinic_id;

  if exists (
    select 1 from appointments a
    where a.id <> new.id and a.doctor_id = new.doctor_id and a.day = new.day
      and a.status <> 'cancelled' and a.needs_review = 0
      and new.start_min < a.start_min + a.duration_min + buf
      and a.start_min < new.start_min + new.duration_min + buf
  ) then
    new.needs_review := 1;
  end if;
  return new;
end $$;
create trigger appointments_conflicts before insert or update on public.appointments
  for each row execute function public.flag_conflicts();

-- ===== الصلاحيات (RLS) =====
create function public.my_clinic_id() returns uuid
language sql stable security definer set search_path = public as
$$ select clinic_id from staff where user_id = auth.uid() $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from staff where user_id = auth.uid() and role = 'admin') $$;

alter table public.clinics enable row level security;
alter table public.staff enable row level security;
alter table public.working_hours enable row level security;
alter table public.day_overrides enable row level security;
alter table public.patients enable row level security;
alter table public.field_settings enable row level security;
alter table public.appointments enable row level security;
alter table public.patient_files enable row level security;

create policy clinics_read on public.clinics for select to authenticated
  using (id = public.my_clinic_id());
create policy clinics_update on public.clinics for update to authenticated
  using (id = public.my_clinic_id() and public.is_admin())
  with check (id = public.my_clinic_id());
create policy staff_read on public.staff for select to authenticated
  using (clinic_id = public.my_clinic_id());

do $$
declare t text;
begin
  foreach t in array array['working_hours','day_overrides','patients',
                           'field_settings','appointments','patient_files'] loop
    execute format('create policy %I_read on public.%I for select to authenticated
      using (clinic_id = public.my_clinic_id())', t, t);
    execute format('create policy %I_insert on public.%I for insert to authenticated
      with check (clinic_id = public.my_clinic_id())', t, t);
    execute format('create policy %I_update on public.%I for update to authenticated
      using (clinic_id = public.my_clinic_id())
      with check (clinic_id = public.my_clinic_id())', t, t);
  end loop;
end $$;
create policy patient_files_delete on public.patient_files for delete to authenticated
  using (clinic_id = public.my_clinic_id());

-- ===== إنشاء العيادة (مرة واحدة) وإضافة الموظفين =====
create function public.create_clinic(p_clinic_name text, p_full_name text)
returns uuid language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  lock table clinics in exclusive mode;
  if exists (select 1 from clinics) then raise exception 'clinic already exists'; end if;
  insert into clinics (name) values (p_clinic_name) returning id into cid;
  insert into staff (clinic_id, user_id, full_name, role, is_doctor)
  values (cid, auth.uid(), p_full_name, 'admin', 1);
  return cid;
end $$;

create function public.add_staff(p_email text, p_full_name text, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if not is_admin() then raise exception 'admin only'; end if;
  select id into uid from auth.users where lower(email) = lower(trim(p_email));
  if uid is null then raise exception 'user not found'; end if;
  insert into staff (clinic_id, user_id, full_name, role, is_doctor)
  values (my_clinic_id(), uid, p_full_name, p_role,
          case when p_role = 'secretary' then 0 else 1 end);
end $$;

revoke execute on function public.create_clinic(text, text) from public, anon;
revoke execute on function public.add_staff(text, text, text) from public, anon;
grant execute on function public.create_clinic(text, text) to authenticated;
grant execute on function public.add_staff(text, text, text) to authenticated;

-- ===== تخزين الصور (خاص) =====
insert into storage.buckets (id, name, public) values ('patient-files', 'patient-files', false);
create policy files_read on storage.objects for select to authenticated
  using (bucket_id = 'patient-files' and (storage.foldername(name))[1] = public.my_clinic_id()::text);
create policy files_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'patient-files' and (storage.foldername(name))[1] = public.my_clinic_id()::text);
create policy files_update on storage.objects for update to authenticated
  using (bucket_id = 'patient-files' and (storage.foldername(name))[1] = public.my_clinic_id()::text);
create policy files_delete on storage.objects for delete to authenticated
  using (bucket_id = 'patient-files' and (storage.foldername(name))[1] = public.my_clinic_id()::text);

-- ===== PowerSync =====
create publication powersync for table
  public.clinics, public.staff, public.working_hours, public.day_overrides,
  public.patients, public.field_settings, public.appointments, public.patient_files;
