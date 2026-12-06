create table profiles (
  id uuid primary key references auth.users on delete cascade,
  email text unique not null
);
alter table profiles enable row level security;
create policy "read profiles" on profiles for select to authenticated using (true);

create function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles(id, email) values (new.id, lower(new.email));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
for each row execute function handle_new_user();

create table messages (
  id bigint generated always as identity primary key,
  sender_id uuid not null default auth.uid() references profiles(id),
  receiver_id uuid not null references profiles(id),
  text text,
  file_url text,
  file_name text,
  created_at timestamptz not null default now()
);
alter table messages enable row level security;
create policy "read own" on messages for select to authenticated
  using (auth.uid() in (sender_id, receiver_id));
create policy "send" on messages for insert to authenticated
  with check (auth.uid() = sender_id);
alter publication supabase_realtime add table messages;

insert into storage.buckets (id, name, public) values ('files', 'files', true);
create policy "upload files" on storage.objects for insert to authenticated
  with check (bucket_id = 'files');
