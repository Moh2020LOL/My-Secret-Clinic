-- نماذج التقارير والتقارير الطبية (للطاقم الطبي فقط).
create table public.report_layouts (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  doctor_id uuid,
  kind text not null check (kind in ('layout','specialty')),
  layout_key text not null,
  specialty text not null,
  title text not null default '',
  fields text not null default '',
  active smallint not null default 1 check (active in (0,1))
);
create table public.patient_reports (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null,
  doctor_id uuid not null,
  day date not null,
  title text not null,
  content text not null,
  created_at timestamptz not null default now(),
  foreign key (patient_id, clinic_id) references public.patients(id, clinic_id)
);
do $$
declare t text;
begin
  foreach t in array array['report_layouts','patient_reports'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I_all on public.%I for all to authenticated
      using (clinic_id = public.my_clinic_id() and public.is_clinical())
      with check (clinic_id = public.my_clinic_id() and public.is_clinical())', t, t);
  end loop;
end $$;
alter publication powersync add table public.report_layouts, public.patient_reports;
