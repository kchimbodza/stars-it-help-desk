# STARS help desk

<p align="center"><img src="docs/svg/banner.svg" width="880" alt="STARS help desk: React, Node.js and Oracle connected"></p>

**Service Ticket and Asset Resolution System.** DAMG 6210 Data Management and Database Design, Fall 2026, Group 1, Northeastern University Toronto.

STARS is an IT help desk. Employees raise tickets. Technicians fix them. A manager watches the service level and manages people and devices.
The database does the real work: **every business rule lives in Oracle** (tables, constraints, views, triggers and packages). The web app only shows the data and calls our PL/SQL.

## Demo

[![STARS demo, 4x speed. Click to watch the full video with captions.](docs/video/stars-demo-preview.gif)](docs/video/stars-demo.mp4)

The preview above plays at 4x speed. **[Watch the full demo with captions (3 min 57 s, MP4)](docs/video/stars-demo.mp4)**. On the video page, press play, or use the download button to save it.

The demo shows: sign in, the manager dashboard, tickets, People (search, edit, add, delete), devices (add, delete), **backup and restore** (back up, delete a device by mistake, restore it, schedule a nightly backup), an employee raising a ticket, and a technician fixing it. Each caption names the database object behind the step.

**Want to run it?** See **[INSTALL.md](INSTALL.md)**. You can take a quick look in 5 minutes with nothing to install.

---

## What each role can do

| | Role | Screens | What they do |
|---|---|---|---|
| <img src="docs/svg/role-employee.svg" width="72" alt=""> | **Employee** | Raise a ticket, My tickets, My devices | Report a problem, follow it, reopen a fixed ticket |
| <img src="docs/svg/role-technician.svg" width="72" alt=""> | **Technician** | My queue, Assets | Take a ticket, start work, record the fix, close it, hand out or take back devices |
| <img src="docs/svg/role-manager.svg" width="72" alt=""> | **Manager** | Dashboard, Tickets, Assets, People, Backups | See the service level, assign technicians, add, edit and delete people and devices, back up and restore the database |

Sign in with a work email. Your role comes from the database:
the technician with level *Manager* is a manager, other technicians are technicians, and everyone else is an employee.
The demo password for every account is `stars2026`. (Our schema has no password column, so this is a demo login.)

## Screenshots

| | |
|---|---|
| ![Sign in](docs/screenshots/01-sign-in.png) **Sign in.** One quick button per role. | ![Manager dashboard](docs/screenshots/02-manager-dashboard.png) **Manager dashboard.** Built on our views. |
| ![Ticket panel](docs/screenshots/04-ticket-panel.png) **A ticket.** Details, history and actions. | ![People](docs/screenshots/05-people-edit.png) **People.** Search, add, edit and delete staff. |
| ![Business rule](docs/screenshots/06-business-rule.png) **A rule blocks a change.** The app shows Oracle's own message. | ![Add a device](docs/screenshots/07-assets-add.png) **Devices.** Add, edit and delete. |
| ![Raise a ticket](docs/screenshots/09-employee-raise-ticket.png) **Employee raises a ticket.** | ![Trigger blocks](docs/screenshots/12-trigger-blocks.png) **The trigger stops a skipped step.** |
| ![Restore](docs/screenshots/15-restore-done.png) **Restore a backup.** Data Pump puts every table back. | ![Backup schedule](docs/screenshots/16-backup-schedule.png) **Nightly schedule.** Keeps only the newest backups. |

All 16 screenshots are in [docs/screenshots](docs/screenshots).

## How it fits together

<p align="center"><img src="docs/svg/architecture.svg" width="880" alt="Browser calls server.js, which runs Oracle views and packages. Rows or rule messages come back."></p>

When a rule blocks an action, Oracle raises an error such as `ORA-20002`. The app shows that message as it is.
If Oracle is not running, the app uses a copy of our data (`src/snapshot.json`) and the same rules written in JavaScript, so the demo still works.

| Screen action | Database object |
|---|---|
| Ticket lists | `vw_ticket_details` |
| Dashboard | `vw_sla_compliance`, `vw_technician_workload`, `vw_recurring_issues` |
| Raise a ticket | `pkg_ticket.create_ticket`, trigger `trg_ticket_bi` |
| Assign a technician | `sp_assign_ticket` |
| Change status | `sp_change_status`, trigger `trg_ticket_bu` (one step at a time) |
| Record the fix, close, reopen | `pkg_ticket.resolve_ticket`, `close_ticket`, `reopen_ticket` |
| Change priority | `pkg_ticket.change_priority` |
| Hand out or return a device | `pkg_asset.assign_asset`, `return_asset` |
| Add, edit, switch off, delete a person | `pkg_staff` (script 07) |
| Add, edit, delete a device | `pkg_asset_admin` (script 09) |
| Back up now, schedule, restore | `pkg_backup` (script 10): `DBMS_DATAPUMP`, `DBMS_SCHEDULER` |

## A ticket's life, guarded by Oracle

<p align="center"><img src="docs/svg/lifecycle.svg" width="880" alt="Open, In Progress, Resolved, Closed. Skipping a step is blocked by trigger trg_ticket_bu."></p>

A ticket moves one step at a time. If anyone tries to skip a step, the trigger `trg_ticket_bu` stops it with `ORA-20002`, whether the change comes from the app or from SQL Developer.

## Backup and restore

<p align="center"><img src="docs/svg/backup.svg" width="880" alt="Data Pump exports the STARS tables to a .dmp file, now or on a nightly schedule. Restore imports the file back."></p>

The manager's **Backups** screen runs our package `pkg_backup` (script 10):

- **Back up now:** Oracle Data Pump (`DBMS_DATAPUMP`) exports the whole STARS schema into one `.dmp` file in `DATA_PUMP_DIR`. It takes about 45 seconds.
- **Schedule:** Daily or Weekly at a chosen hour. This creates a real `DBMS_SCHEDULER` job. "Run the scheduled job now" starts it straight away, for a demo.
- **Keep the newest N:** older files are deleted. Their history row stays (`BACKUP_LOG`).
- **Restore:** two clicks on a backup's row. Data Pump import puts every STARS table back as it was (`TABLE_EXISTS_ACTION = REPLACE`). The backup history itself is never restored, so you can see what happened and restore again.

Rules: only one backup or restore at a time, keep 1 to 30 backups, a weekly schedule needs a day, and only a backup whose file still exists can be restored.
Script 10 needs two permissions from the DBA: `GRANT CREATE JOB` and `READ, WRITE ON DIRECTORY DATA_PUMP_DIR`. `npm run setup-db` gives them.

## The SQL scripts

Run them in this order. `npm run setup-db` does it for you (see [INSTALL.md](INSTALL.md)).

| Script | What it does |
|---|---|
| `sql/G1_01_Create_Tables_and_Constraints.sql` | 16 tables with keys and checks |
| `sql/G1_02_Other_Objects.sql` | Sequences, indexes, views, synonyms |
| `sql/G1_03_Data_Insert.sql` | Sample data |
| `sql/G1_04_PLSQL_Objects.sql` | Functions, procedures, triggers, packages |
| `sql/G1_05_Complex_Queries.sql` | Report queries |
| `sql/G1_06_Demo_Tests.sql` | Tests that show each business rule working |
| `sql/G1_07_Staff_Admin.sql` | `pkg_staff`: add, edit, switch off and delete people (rules R21 to R26) |
| `sql/G1_08_Demo_Manager.sql` | Adds the demo manager account used on the sign-in page (optional) |
| `sql/G1_09_Asset_Admin.sql` | `pkg_asset_admin`: add, edit and delete devices (rules R27 to R30) |
| `sql/G1_10_Backup.sql` | `pkg_backup`: back up, schedule and restore with Data Pump and the scheduler (rules R31 to R37) |

## Where to find things

| File | What it does |
|---|---|
| `src/App.jsx` | Sign-in page, left menu, top bar, and which screen to show |
| `src/pages/EmployeePages.jsx` | Raise a ticket, My tickets, My devices |
| `src/pages/TechnicianPages.jsx` | My queue, and Assets (the manager also adds, edits and deletes devices here) |
| `src/pages/ManagerPages.jsx` | Dashboard, All tickets |
| `src/pages/PeoplePages.jsx` | People: search, add, edit, switch off and delete |
| `src/pages/BackupPages.jsx` | Backups: back up now, restore, schedule, history |
| `src/components/TicketPanel.jsx` | The ticket panel and its buttons for each role |
| `src/api.js` | The only place screens get data from: live Oracle, or the copy |
| `src/sampleData.js` | The copy of our data, with the same rules as the database |
| `server.js` | The small API between the app and Oracle |
| `scripts/setup-database.js` | `npm run setup-db`: builds the database in Docker |
| `scripts/export-snapshot.js` | `npm run snapshot`: copies the Oracle tables into `src/snapshot.json` |

## Useful commands

| Command | What it does |
|---|---|
| `npm start` | Starts the app at http://localhost:3001 |
| `npm run setup-db` | Builds (or resets) the STARS database in Docker |
| `bash start.sh` or `start.bat` | One step: starts Oracle, builds the database the first time, opens the app |
| `npm run snapshot` | Copies your Oracle data into `src/snapshot.json` |
| `npm run build` | Rebuilds `public/index.html` after you change files in `src/` |

## Team

Built by Group 1 (five students) for DAMG 6210 at Northeastern University Toronto. This repository is maintained by Kudzayi Chimbodza.

The people, emails and devices in the data are made up for the course, apart from the maintainer's own demo account.
