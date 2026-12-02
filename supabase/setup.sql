-- Kestrel RAG bot: Supabase vector store setup
-- Paste this whole script into Supabase > SQL Editor and click Run.

-- 1. Turn on pgvector
create extension if not exists vector;

-- 2. Table for the handbook chunks
--    "vector" has no fixed size on purpose: gemini-embedding-001 returns
--    3072 numbers, and an unsized column accepts any length.
create table if not exists documents (
  id bigserial primary key,
  content text,
  metadata jsonb,
  embedding vector
);

-- 3. Lock the table: only the secret (service role) key that n8n uses can
--    read or write it. The public anon key gets nothing.
alter table documents enable row level security;

-- 4. Search function the n8n Supabase Vector Store node calls
create or replace function match_documents (
  query_embedding vector,
  match_count int default null,
  filter jsonb default '{}'
) returns table (
  id bigint,
  content text,
  metadata jsonb,
  similarity float
)
language plpgsql
as $$
#variable_conflict use_column
begin
  return query
  select
    id,
    content,
    metadata,
    1 - (documents.embedding <=> query_embedding) as similarity
  from documents
  where metadata @> filter
  order by documents.embedding <=> query_embedding
  limit match_count;
end;
$$;

-- 5. Give n8n's key (service_role) access. Newer Supabase projects don't
--    grant this automatically for new tables.
grant usage on schema public to service_role;
grant select, insert, update, delete on table public.documents to service_role;
grant usage, select on sequence public.documents_id_seq to service_role;
grant execute on function public.match_documents(vector, int, jsonb) to service_role;
