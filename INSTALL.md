# How to install STARS on your own computer

It takes about 30 minutes the first time, most of it waiting for downloads.

There are two ways to run STARS:

| Way | What you need | What you get |
|---|---|---|
| **A. Quick look** (5 minutes) | Nothing to install | The app with a copy of our Oracle data. Changes are kept in the browser only and are lost when you close it. |
| **B. Full install** (30 minutes) | Git, Node.js, Docker | Your own Oracle database and the live app. Every button runs our real PL/SQL. |

**A** is enough to click through every screen. Use **B** to run the real database.

---

## A. Quick look (no install)

1. Open the repository on GitHub: **kchimbodza/stars-it-help-desk**.
2. Click **Code**, then **Download ZIP**. Unzip it.
3. Open the folder `public` and double-click **index.html**. It opens in your browser.
4. Click one of the quick sign-in buttons (Manager, Technician or Employee), then **Sign in**. The password is `stars2026`.

The badge at the top says **Copy of Oracle data**. That is expected.

---

## B. Full install

### Step 1: Install the tools

Install these three programs. Use the default options.

| Tool | Where to get it | Check it works (in a terminal) |
|---|---|---|
| Git | https://git-scm.com/downloads | `git --version` |
| Node.js 18 or newer (choose LTS) | https://nodejs.org | `node -v` |
| Docker Desktop | https://www.docker.com/products/docker-desktop | `docker --version` |

Notes:
- **Windows:** Docker Desktop asks to turn on WSL 2. Say yes and restart.
- **Mac with an M1, M2, M3 or M4 chip:** this works. The Oracle image supports Apple chips.
- Open **Docker Desktop** and leave it running. The whale icon must be in your menu bar or taskbar.
- You need about **20 GB of free disk space**. The Oracle image is large.

"Terminal" means: **Terminal** on Mac, **PowerShell** on Windows.

### Step 2: Download the code

```
git clone https://github.com/kchimbodza/stars-it-help-desk.git
cd stars-it-help-desk
```

### Step 3: Make your settings file

Copy the example file:

- Mac or Linux: `cp .env.example .env`
- Windows PowerShell: `copy .env.example .env`

Open `.env` in any text editor (VS Code, Notepad, TextEdit). Change the two passwords:

```
ORACLE_PWD=PickAPassword1
DB_PASSWORD=PickAnother2
```

Rules for the passwords:
- Use letters and numbers only. **No `@`, `"` or `/`.**
- Pick your own. Do not share your `.env` file. Git ignores it on purpose.

### Step 4: Start Oracle

```
docker compose up -d
```

The first time, Docker downloads the Oracle image. This can take 10 to 20 minutes.

Then wait until the database is ready. Run this every minute or so:

```
docker ps
```

When the `stars-oracle` line says **(healthy)**, go on. This takes about 2 to 5 minutes after the download.

### Step 5: Install the app's packages

```
npm install
```

### Step 6: Build the database

```
npm run setup-db
```

This creates the `kc` user, then gives it the two backup permissions (`CREATE JOB`, and read/write on `DATA_PUMP_DIR`), then runs our scripts `sql/G1_01` to `sql/G1_10` in order. It takes a few seconds. At the end you should see:

```
Row counts:
  employee:   21
  technician: 11
  asset:      12
  ticket:     18
  resolution: 11
  backup job: none yet
```

If your numbers match, the database is ready.

The full output is saved in `setup-db.log`. Script 06 tests our business rules, so that file has some `ORA-` errors **on purpose**.

### Step 7: Start the app

```
npm start
```

You should see:

```
Connected to Oracle as kc
STARS is running at http://localhost:3001
```

Open **http://localhost:3001** in your browser. The badge at the top says **Live: Oracle (KC)**.

Leave the terminal open while you use the app. Press **Ctrl + C** in the terminal to stop it.

### Step 8: Sign in

- Click a quick sign-in button, or type any active person's email from the People screen, for example `chloe.martin@starscorp.ca`.
- The password for every account is `stars2026`.
- Your role (Manager, Technician or Employee) comes from the database.

---

## Every day after the first time

1. Open Docker Desktop.
2. In the project folder: `docker compose up -d`
3. Wait for **(healthy)** in `docker ps`.
4. `npm start`
5. Open http://localhost:3001

Your data stays between restarts.

## Get the latest code

```
git pull
npm install
npm run build
```

If the update adds a new SQL script (for example `G1_10_Backup.sql`), also run `npm run setup-db`. It resets your STARS data to the sample data.

## Start again with clean data

This deletes all STARS data in **your** database and loads the sample data again:

```
npm run setup-db
```

## Stop everything

```
docker compose down
```

To also delete the database and free the disk space: `docker compose down -v`

---

## If something goes wrong

| What you see | What it means | What to do |
|---|---|---|
| `docker: command not found` or `Cannot connect to the Docker daemon` | Docker is not running | Open Docker Desktop and wait until it says "running" |
| `docker ps` shows no `stars-oracle` | The container did not start | Run `docker compose up -d` again. Then `docker logs stars-oracle` |
| `npm run setup-db` says "Could not connect to Oracle" | Database not ready, or wrong password | Wait for **(healthy)**. Check `ORACLE_PWD` in `.env` |
| `Passwords cannot contain @, " or /` | Your password has a bad symbol | Change it in `.env`. If Oracle already started with it, run `docker compose down -v`, then start again from Step 4 |
| `ORA-01017` | Wrong user name or password | Check `DB_PASSWORD` in `.env`. Run `npm run setup-db` again |
| `ORA-12514` or `NJS-518` | Wrong service name | `DB_CONNECT` must be `localhost:1521/FREEPDB1` |
| `EADDRINUSE` on 3001 | Port 3001 is busy | Set `PORT=3002` in `.env`, then open http://localhost:3002 |
| Port 1521 already in use | Another Oracle is running | Stop it, or change `"1521:1521"` to `"1522:1521"` in `docker-compose.yml` and `DB_CONNECT=localhost:1522/FREEPDB1` in `.env` |
| `Cannot find module` | Packages missing | Run `npm install` |
| Backups screen shows `ORA-01031` or `ORA-31626` | The `kc` user is missing the backup permissions | Run `npm run setup-db` again. It gives them |
| Backups screen shows `ORA-00942` | Script 10 has not run on your database | Run `npm run setup-db` |
| The badge says **Sample data** or **Copy of Oracle data** | The app cannot reach Oracle | Look at the terminal where `npm start` runs. It shows the Oracle error |

Still stuck? Open an issue on GitHub with a screenshot of the terminal. Never share your `.env` file.
