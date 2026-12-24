-- جداول خدمة الرد التلقائي. RLS بدون سياسات = لا يصلها إلا السيرفر.
create table public.bot_conversations (
  channel text not null check (channel in ('telegram','whatsapp')),
  chat_id text not null,
  state jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  primary key (channel, chat_id)
);
create table public.bot_processed (
  channel text not null,
  message_id text not null,
  created_at timestamptz not null default now(),
  primary key (channel, message_id)
);
alter table public.bot_conversations enable row level security;
alter table public.bot_processed enable row level security;
