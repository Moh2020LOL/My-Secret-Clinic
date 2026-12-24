-- المالية: المواد، الأجهزة، قوالب العلاجات (layouts)، العلاجات المنفذة، المصاريف.
alter table public.clinics
  add column currency text not null default '$',
  add column kwh_price double precision not null default 0 check (kwh_price >= 0);

create table public.materials (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  name text not null,
  unit text not null check (unit in ('piece','g','ml','cm')),
  package_price double precision not null check (package_price >= 0),
  package_qty double precision not null check (package_qty > 0),
  active smallint not null default 1 check (active in (0,1))
);
create table public.devices (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  name text not null,
  watts double precision not null check (watts >= 0),
  active smallint not null default 1 check (active in (0,1))
);
create table public.procedures (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  name text not null,
  price double precision not null check (price >= 0),
  other_cost double precision not null default 0 check (other_cost >= 0),
  items text not null default '[]',
  active smallint not null default 1 check (active in (0,1))
);
-- لقطة ثابتة: تغيير الأسعار لاحقاً لا يغير التقارير القديمة.
create table public.treatments (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null,
  doctor_id uuid not null,
  day date not null,
  name text not null,
  mode text not null default 'routine' check (mode in ('routine','special')),
  price double precision not null check (price >= 0),
  material_cost double precision not null default 0,
  power_cost double precision not null default 0,
  other_cost double precision not null default 0,
  items text not null default '[]',
  created_at timestamptz not null default now(),
  foreign key (patient_id, clinic_id) references public.patients(id, clinic_id),
  foreign key (doctor_id, clinic_id) references public.staff(id, clinic_id)
);
create index treatments_day_idx on public.treatments (clinic_id, day);
create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  day date not null,
  category text not null check (category in
    ('rent','electricity','salaries','purchase','maintenance','other')),
  amount double precision not null check (amount >= 0),
  note text
);

create function public.is_clinical() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from staff where user_id = auth.uid() and role in ('admin','doctor')) $$;

do $$
declare t text;
begin
  foreach t in array array['materials','devices','procedures','treatments'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I_all on public.%I for all to authenticated
      using (clinic_id = public.my_clinic_id() and public.is_clinical())
      with check (clinic_id = public.my_clinic_id() and public.is_clinical())', t, t);
  end loop;
end $$;
alter table public.expenses enable row level security;
create policy expenses_admin on public.expenses for all to authenticated
  using (clinic_id = public.my_clinic_id() and public.is_admin())
  with check (clinic_id = public.my_clinic_id() and public.is_admin());

alter publication powersync add table
  public.materials, public.devices, public.procedures, public.treatments, public.expenses;

-- إصلاح: بدونها لا يُحذف استثناء اليوم من الخادم ويعود للظهور.
create policy day_overrides_delete on public.day_overrides for delete to authenticated
  using (clinic_id = public.my_clinic_id());
