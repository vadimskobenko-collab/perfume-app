# CRM migrations on VPS

The existing automatic CRM code deployment remains unchanged. This separate timer downloads only SQL files from one pinned GitHub main revision. It uses a fixed local runner, a dedicated passwordless peer-authenticated OS/PostgreSQL role, and a journal with immutable hashes. It does not give the running CRM role or GitHub a PostgreSQL superuser, arbitrary SSH command, or root shell.

The migration role may create objects in the CRM schema and manage objects it owns, and reference existing orders by ID. It cannot change existing tables it does not own. Future legacy-table changes, grants beyond the initial scope, and runner updates require an explicit DBA operation. The initial migration creates the four PWA tables and grants the existing crm_orders service role DML on them. SQL comes from the main branch; restrict repository write access and review migrations. The new role owns and can access its new tables, so migrations must be trusted.

Add numbered files under `crm-deploy/migrations` and append to the manifest. Never modify or remove a previously applied file. No BEGIN/COMMIT or psql shell commands. Apply via the separate VPS timer, which takes a local root-only database dump before changes and restarts CRM after successful application. Failed unchanged revisions are blocked; correct with a new commit. If local peer authentication fails, the installer stops without changing pg_hba. No backup or customer data is uploaded to GitHub.

Initial public login remains disabled. The installer must be executed once by the VPS administrator.
