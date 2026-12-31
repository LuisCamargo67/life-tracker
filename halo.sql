-- LIFE TRACKER: dados da pulseira (Halo Band, pelo Apple Saúde)
-- Cole tudo no SQL Editor do Supabase e toque em Run. Pode rodar mais de uma vez.

-- Uma linha por pessoa: a impressão digital do código secreto, o andamento do último envio e o resumo de cada dia
create table if not exists public.health_band (
  user_id uuid primary key references auth.users(id) on delete cascade,
  key_hash text unique,
  run jsonb not null default '{}',
  days jsonb not null default '{}',
  days_at timestamptz
);

-- Caixa de entrada: o atalho do iPhone deixa os dados aqui e o app busca quando abre (guarda uns 3 dias)
create table if not exists public.health_inbox (
  user_id uuid not null references auth.users(id) on delete cascade,
  tipo text not null,
  vaga int not null,
  at timestamptz not null default now(),
  body jsonb not null,
  primary key (user_id, tipo, vaga)
);

-- Cada pessoa só vê e só mexe no que é dela
alter table public.health_band enable row level security;
alter table public.health_inbox enable row level security;
do $$ begin
  create policy "Only the owner" on public.health_band for all to authenticated
    using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
exception when duplicate_object then null; end $$;
do $$ begin
  create policy "Only the owner" on public.health_inbox for all to authenticated
    using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
exception when duplicate_object then null; end $$;
revoke all on public.health_band, public.health_inbox from anon, authenticated;
grant select, insert, update, delete on public.health_band to authenticated;
grant select, delete on public.health_inbox to authenticated;

-- Por onde o atalho entrega. Sem o código secreto de alguém, nada é aceito
create or replace function public.health_receive(jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  tudo constant text[] := '{passos,sono,batimentos,calorias,distancia,vfc,repouso,oxigenio,temperatura,respiracao,oxigenio2}';
  este text := $1->>'tipo';
  dono uuid; antes jsonb; agora timestamptz; feitos jsonb; vazios jsonb; parou text; lista text[];
begin
  select user_id, run into dono, antes from public.health_band where key_hash =
    encode(sha256(convert_to(regexp_replace($1->>'codigo', '^.*#|\s', '', 'g'), 'UTF8')), 'hex') for update;
  if dono is null then
    return jsonb_build_object('aviso', 'Esse código não vale mais. Se você desligou a pulseira no app, apague a automação. Se não, copie um código novo no app e instale o atalho de novo.');
  end if;
  agora := clock_timestamp();
  feitos := coalesce(antes->'feitos', '[]');
  vazios := coalesce(antes->'vazios', '{}');

  if este = 'inicio' then
    -- O iPhone para no primeiro tipo sem nenhum registro. Ele sai da lista por 1, 4 e depois 9 dias
    select t into parou from jsonb_array_elements_text(coalesce(antes->'lista', '[]')) with ordinality as l(t, n)
      where not feitos ? t order by n limit 1;
    if parou is not null and feitos <> '[]' then
      vazios := vazios || jsonb_build_object(parou, jsonb_build_object('em', agora, 'n', coalesce((vazios->parou->>'n')::int, 0) + 1));
      parou := null;
    end if;
    -- Se nada chegou, o que travou só vai para o fim da fila
    select array_agg(t order by t is not distinct from parou, vazios ? t, vazios->t->>'em', n) into lista
      from unnest(tudo) with ordinality as l(t, n)
      where not vazios ? t or (vazios->t->>'em')::timestamptz < agora - interval '1 day' * least((vazios->t->>'n')::int ^ 2, 9);
    update public.health_band set run = jsonb_build_object('inicio', agora, 'em', agora, 'lista', to_jsonb(lista), 'feitos', '[]'::jsonb,
      'vazios', vazios, 'numero', left($1->>'numero', 20), 'modo', left($1->>'modo', 20)) where user_id = dono;
    return jsonb_build_object('lista', array_to_string(lista, ','));
  end if;

  if este is null or not este = any (tudo) or octet_length($1::text) > 400000 then
    return jsonb_build_object('aviso', 'O app não entendeu esses dados.');
  end if;
  insert into public.health_inbox (user_id, tipo, vaga, at, body)
    values (dono, este, floor(extract(epoch from agora) / 21600)::int % 12, agora, $1 - 'codigo')
    on conflict (user_id, tipo, vaga) do update set at = excluded.at, body = excluded.body;
  update public.health_band set run = antes || jsonb_build_object('em', agora, 'vazios', vazios - este,
    'feitos', case when feitos ? este then feitos else feitos || to_jsonb(este) end) where user_id = dono;
  return jsonb_build_object('ok', 'sim');
end $$;
revoke all on function public.health_receive(jsonb) from public;
grant execute on function public.health_receive(jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
