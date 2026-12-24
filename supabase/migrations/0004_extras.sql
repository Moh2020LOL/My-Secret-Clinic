-- الدفعات، المخزون، تذكير المواعيد.
alter table public.clinics
  add column reminders smallint not null default 0 check (reminders in (0,1));
alter table public.materials
  add column low_stock double precision not null default 0 check (low_stock >= 0);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  patient_id uuid not null,
  day date not null,
  amount double precision not null check (amount > 0),
  note text,
  created_at timestamptz not null default now(),
  foreign key (patient_id, clinic_id) references public.patients(id, clinic_id)
);
-- count = جرد (الكمية الفعلية الآن)، add = شراء.
create table public.stock_entries (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  material_id uuid not null references public.materials(id) on delete cascade,
  kind text not null check (kind in ('count','add')),
  qty double precision not null check (qty >= 0),
  created_at timestamptz not null default now()
);
do $$
declare t text;
begin
  foreach t in array array['payments','stock_entries'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I_all on public.%I for all to authenticated
      using (clinic_id = public.my_clinic_id() and public.is_clinical())
      with check (clinic_id = public.my_clinic_id() and public.is_clinical())', t, t);
  end loop;
end $$;
alter publication powersync add table public.payments, public.stock_entries;

-- للسيرفر فقط: منع تكرار التذكير (إعادة الجدولة تسمح بتذكير جديد).
create table public.bot_reminders (
  appointment_id uuid not null references public.appointments(id) on delete cascade,
  day date not null,
  start_min int not null,
  sent_at timestamptz not null default now(),
  primary key (appointment_id, day, start_min)
);
alter table public.bot_reminders enable row level security;
