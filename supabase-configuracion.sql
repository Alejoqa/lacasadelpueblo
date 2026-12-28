-- La Casa del Pueblo: configuración de Supabase (proyecto lacasadelpueblo, qipjsihmbigrfvivmtea)
-- YA ESTÁ APLICADO en el proyecto el 28 de diciembre de 2026. Este archivo queda como registro.
-- Solo se volvería a correr para montar un proyecto nuevo desde cero.

-- 1. Tablas
create table if not exists public.locales (
  id text primary key,
  orden int not null default 0,
  datos jsonb not null,
  actualizado timestamptz not null default now()
);

create table if not exists public.accesos (
  email text not null,
  local_id text not null references public.locales(id) on delete cascade,
  primary key (email, local_id)
);
create index if not exists accesos_local_id_idx on public.accesos (local_id);

create table if not exists public.admins (
  email text primary key
);

-- 2. Funciones de permiso, en un esquema que no se expone por la API
create schema if not exists privado;
revoke all on schema privado from public;
grant usage on schema privado to anon, authenticated;

create or replace function privado.mi_correo() returns text
language sql stable set search_path = '' as $$ select lower(coalesce(auth.jwt() ->> 'email', '')) $$;

create or replace function privado.es_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins where lower(email) = privado.mi_correo())
$$;

create or replace function privado.puede_editar(lid text) returns boolean
language sql stable security definer set search_path = '' as $$
  select privado.es_admin()
      or exists (select 1 from public.accesos where local_id = lid and lower(email) = privado.mi_correo())
$$;

revoke all on all functions in schema privado from public;
grant execute on all functions in schema privado to anon, authenticated;

-- 3. Reglas de seguridad (RLS)
alter table public.locales enable row level security;
alter table public.accesos enable row level security;
alter table public.admins  enable row level security;

create policy "locales: todos leen" on public.locales for select using (true);
create policy "locales: dueno o admin edita" on public.locales for update to authenticated
  using (privado.puede_editar(id)) with check (privado.puede_editar(id));
create policy "locales: admin crea" on public.locales for insert to authenticated with check ((select privado.es_admin()));
create policy "locales: admin borra" on public.locales for delete to authenticated using ((select privado.es_admin()));

create policy "accesos: ver los propios o admin" on public.accesos for select to authenticated
  using ((select privado.es_admin()) or lower(email) = (select privado.mi_correo()));
create policy "accesos: admin crea" on public.accesos for insert to authenticated with check ((select privado.es_admin()));
create policy "accesos: admin cambia" on public.accesos for update to authenticated using ((select privado.es_admin())) with check ((select privado.es_admin()));
create policy "accesos: admin borra" on public.accesos for delete to authenticated using ((select privado.es_admin()));

create policy "admins: se ve a si mismo" on public.admins for select to authenticated
  using (lower(email) = (select privado.mi_correo()));

-- 4. Archivos (fotos y PDF), máximo 10 MB por archivo, una carpeta por local
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('archivos', 'archivos', true, 10485760,
        array['image/jpeg','image/png','image/webp','image/gif','application/pdf'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "archivos: subir a su local" on storage.objects for insert to authenticated
  with check (bucket_id = 'archivos' and privado.puede_editar((storage.foldername(name))[1]));
create policy "archivos: cambiar en su local" on storage.objects for update to authenticated
  using (bucket_id = 'archivos' and privado.puede_editar((storage.foldername(name))[1]));
create policy "archivos: borrar en su local" on storage.objects for delete to authenticated
  using (bucket_id = 'archivos' and privado.puede_editar((storage.foldername(name))[1]));

-- 5. Administrador
insert into public.admins (email) values ('alejo_quintana@hotmail.es') on conflict do nothing;
