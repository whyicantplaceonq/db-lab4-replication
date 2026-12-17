-- запускається на subscriber після застосування міграцій (DDL логічна реплікація не переносить)
-- облікові дані для підключення до publisher беруться зі змінних оточення (REPL_USER, REPL_PASSWORD)
\getenv repuser REPL_USER
\getenv reppass REPL_PASSWORD
\getenv dbname POSTGRES_DB
SELECT format('host=db port=5432 dbname=%s user=%s password=%s', :'dbname', :'repuser', :'reppass') AS conninfo \gset

CREATE SUBSCRIPTION tp_sub
CONNECTION :'conninfo'
PUBLICATION tp_pub
WITH (create_slot = true, slot_name = 'tp_sub_slot', copy_data = true, enabled = true);
