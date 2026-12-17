-- Користувач для реплікації: ім'я та пароль беруться зі змінних оточення контейнера (REPL_USER, REPL_PASSWORD),
-- у цьому файлі секретів немає. \getenv і :"x" / :'x' – можливості psql (ідентифікатор / літерал із екрануванням).
\getenv repuser REPL_USER
\getenv reppass REPL_PASSWORD
\getenv dbname POSTGRES_DB

CREATE ROLE :"repuser" WITH LOGIN REPLICATION PASSWORD :'reppass';
GRANT CONNECT ON DATABASE :"dbname" TO :"repuser";
GRANT USAGE ON SCHEMA public TO :"repuser";
GRANT SELECT ON ALL TABLES IN SCHEMA public TO :"repuser";

ALTER DEFAULT PRIVILEGES IN SCHEMA public
GRANT SELECT ON TABLES TO :"repuser";
