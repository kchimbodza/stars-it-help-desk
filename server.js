// STARS help desk API
// A small web service between the React app and Oracle.
// It only runs our views, packages and procedures, so every business rule stays in the database.
// Start: npm install, copy .env.example to .env, then npm start. Open http://localhost:3001

require("dotenv").config();
const express = require("express");
const path = require("path");
const oracledb = require("oracledb");

oracledb.outFormat = oracledb.OUT_FORMAT_OBJECT;
oracledb.autoCommit = true; // our procedures COMMIT too; this covers plain statements

const app = express();
app.use(express.json());
app.use(express.static(path.join(__dirname, "public")));

let pool;
// Runs a SELECT and returns the rows with lower-case column names.
async function runQuery(sql, binds = {}) {
  const conn = await pool.getConnection();
  try {
    const r = await conn.execute(sql, binds);
    // Oracle gives column names in CAPITALS (TICKET_ID). Change each one to lower case (ticket_id).
    return (r.rows || []).map((row) => Object.fromEntries(Object.entries(row).map(([k, v]) => [k.toLowerCase(), v])));
  } finally { await conn.close(); } // always give the connection back to the pool
}
// Runs a PL/SQL block, for example a call to one of our packages.
// Returns the OUT values (for example the new ticket number).
// After a restore, Oracle recompiles our packages. A connection that used the old version
// gets ORA-04068 once ("existing state of packages has been discarded"). Then we simply try again.
async function runPlsql(block, binds = {}, isRetry = false) {
  const conn = await pool.getConnection();
  try {
    return (await conn.execute(block, binds)).outBinds;
  } catch (error) {
    if (!isRetry && /ORA-0406[18]/.test(String(error.message))) return runPlsql(block, binds, true);
    throw error;
  } finally { await conn.close(); }
}
// Show only the first line of an Oracle error, for example "ORA-20002: Ticket 5016: status cannot skip..."
function firstLineOfError(error) {
  return String(error.message || error).split("\n")[0];
}
// Wraps each address (route): send the result back, or send the Oracle error message.
function handle(work) {
  return async function (request, response) {
    try {
      const result = await work(request);
      response.json(result);
    } catch (error) {
      response.status(400).json({ error: firstLineOfError(error) });
    }
  };
}
// Turns text from the browser into a number (or null when it is empty).
function toNumber(value) {
  if (value === undefined || value === null || value === "") return null;
  return Number(value);
}

// ---------- read: views ----------
// Checks the connection: which Oracle user we are, and which database.
app.get("/api/health", handle(async () => {
  const [r] = await runQuery("SELECT USER AS db_user, SYS_CONTEXT('USERENV','DB_NAME') AS db_name FROM dual");
  return { ok: true, user: r.db_user, database: r.db_name };
}));

// Every ticket from vw_ticket_details, plus extra columns from TICKET, ASSET_TYPE,
// TICKET_ASSIGNMENT (the current technician) and RESOLUTION (the fix).
app.get("/api/tickets", handle(() => runQuery(`
  SELECT v.*, t.requester_emp_id, t.description, t.channel, t.asset_id, t.closed_at, ty.type_name AS asset_type,
         ta.tech_id, r.resolution_code, r.root_cause, r.resolution_notes,
         -- Hours until the fix is due, using Oracle's clock (negative = overdue).
         -- The same clock fn_sla_status uses, so "Due in" and "Overdue" always agree.
         ROUND((CAST(v.due_at AS DATE) - SYSDATE) * 24, 1) AS hours_left
  FROM   vw_ticket_details v
  JOIN   ticket t ON t.ticket_id = v.ticket_id
  LEFT JOIN asset a ON a.asset_id = t.asset_id
  LEFT JOIN asset_type ty ON ty.asset_type_id = a.asset_type_id
  LEFT JOIN ticket_assignment ta ON ta.ticket_id = t.ticket_id AND ta.unassigned_at IS NULL
  LEFT JOIN resolution r ON r.ticket_id = t.ticket_id
  ORDER BY v.ticket_id DESC`)));

// The history of one ticket from TICKET_UPDATE, with the technician's name.
app.get("/api/tickets/:id/updates", handle((req) => runQuery(`
  SELECT u.update_id, u.ticket_id, u.tech_id, u.update_type, u.old_value, u.new_value, u.update_text, u.created_at,
         e.first_name || ' ' || e.last_name AS author
  FROM   ticket_update u
  LEFT JOIN technician tc ON tc.tech_id = u.tech_id
  LEFT JOIN employee e ON e.emp_id = tc.emp_id
  WHERE  u.ticket_id = :id ORDER BY u.created_at, u.update_id`, { id: toNumber(req.params.id) })));

// The dashboard views.
app.get("/api/workload", handle(() => runQuery("SELECT * FROM vw_technician_workload ORDER BY tech_id")));
app.get("/api/sla", handle(() => runQuery("SELECT * FROM vw_sla_compliance ORDER BY target_hours")));
app.get("/api/recurring", handle(() => runQuery("SELECT * FROM vw_recurring_issues ORDER BY times_seen DESC")));

// Every asset with its type, vendor, current holder, warranty days left
// (pkg_asset.warranty_days_left) and how many tickets mention it.
app.get("/api/assets", handle(() => runQuery(`
  SELECT a.asset_id, a.asset_tag, a.serial_no, a.model, ty.type_name, v.vendor_name, a.purchase_date, a.purchase_cost,
         a.warranty_end_date, a.asset_status, ty.expected_life_months,
         aa.emp_id AS holder_emp_id, CASE WHEN aa.emp_id IS NOT NULL THEN e.first_name || ' ' || e.last_name END AS holder,
         pkg_asset.warranty_days_left(a.asset_id) AS warranty_days_left,
         (SELECT COUNT(*) FROM ticket t WHERE t.asset_id = a.asset_id) AS ticket_count
  FROM   asset a
  JOIN   asset_type ty ON ty.asset_type_id = a.asset_type_id
  JOIN   vendor v ON v.vendor_id = a.vendor_id
  LEFT JOIN asset_assignment aa ON aa.asset_id = a.asset_id AND aa.returned_date IS NULL
  LEFT JOIN employee e ON e.emp_id = aa.emp_id
  ORDER BY a.asset_tag`)));

// Who held one asset, from vw_asset_history, plus the condition notes from ASSET_ASSIGNMENT.
app.get("/api/assets/:tag/history", handle((req) => runQuery(`
  SELECT h.asset_tag, h.holder, h.assigned_date, h.returned_date, aa.condition_notes
  FROM   vw_asset_history h
  LEFT JOIN asset_assignment aa ON aa.asset_id = h.asset_id AND aa.assigned_date = h.assigned_date
  WHERE  h.asset_tag = :tag AND h.assigned_date IS NOT NULL
  ORDER BY h.assigned_date`, { tag: req.params.tag })));

// Lists for the drop-downs and the login page.
app.get("/api/lookups", handle(async () => ({
  categories: (await runQuery("SELECT category_name FROM category ORDER BY category_id")).map((r) => r.category_name),
  priorities: await runQuery("SELECT priority_name, resolution_hours FROM priority ORDER BY priority_id"),
  employees: await runQuery(`SELECT e.emp_id, e.first_name || ' ' || e.last_name AS name, e.first_name, e.last_name, e.email, d.dept_name, e.job_title, e.is_active
                       FROM employee e JOIN department d ON d.dept_id = e.dept_id ORDER BY e.emp_id`),
  technicians: await runQuery(`SELECT tc.tech_id, tc.emp_id, e.first_name || ' ' || e.last_name AS name, st.team_name, tc.tech_level, tc.is_available
                         FROM technician tc JOIN employee e ON e.emp_id = tc.emp_id
                         JOIN support_team st ON st.team_id = tc.team_id ORDER BY tc.tech_id`),
  departments: (await runQuery("SELECT dept_name FROM department ORDER BY dept_name")).map((r) => r.dept_name),
  teams: (await runQuery("SELECT team_name FROM support_team ORDER BY team_id")).map((r) => r.team_name),
  assetTypes: (await runQuery("SELECT type_name FROM asset_type ORDER BY type_name")).map((r) => r.type_name),
  vendors: (await runQuery("SELECT vendor_name FROM vendor ORDER BY vendor_name")).map((r) => r.vendor_name),
})));

// ---------- write: packages and procedures ----------
// If a rule is broken, Oracle raises an error (for example ORA-20013) and handle() sends it back.
// Raise a ticket: pkg_ticket.create_ticket. "id" is an OUT value: Oracle fills it with the new ticket number.
app.post("/api/tickets", handle(async (req) => {
  const b = req.body;
  const out = await runPlsql(`BEGIN :id := pkg_ticket.create_ticket(:emp, :cat, :pri, :title, :descr, :chan, :asset); END;`, {
    id: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, emp: toNumber(b.emp_id), cat: b.category, pri: b.priority,
    title: b.title, descr: b.description, chan: b.channel || "Portal", asset: toNumber(b.asset_id) });
  return { ticket_id: out.id };
}));
// Give a ticket to a technician: sp_assign_ticket.
app.post("/api/tickets/:id/assign", handle(async (req) => {
  await runPlsql("BEGIN sp_assign_ticket(:id, :tech, :note); END;", { id: toNumber(req.params.id), tech: toNumber(req.body.tech_id), note: req.body.note || null });
  return { ok: true };
}));
// Move a ticket to a new status: sp_change_status (trigger trg_ticket_bu checks the step).
app.post("/api/tickets/:id/status", handle(async (req) => {
  await runPlsql("BEGIN sp_change_status(:id, :st, :tech, :note); END;", { id: toNumber(req.params.id), st: req.body.status, tech: toNumber(req.body.tech_id), note: req.body.note || null });
  return { ok: true };
}));
// Change the priority (and so the due time): pkg_ticket.change_priority.
app.post("/api/tickets/:id/priority", handle(async (req) => {
  await runPlsql("BEGIN pkg_ticket.change_priority(:id, :pri, :tech, :reason); END;", { id: toNumber(req.params.id), pri: req.body.priority, tech: toNumber(req.body.tech_id), reason: req.body.reason || null });
  return { ok: true };
}));
// Record the fix and mark the ticket Resolved: pkg_ticket.resolve_ticket.
app.post("/api/tickets/:id/resolve", handle(async (req) => {
  const b = req.body;
  await runPlsql("BEGIN pkg_ticket.resolve_ticket(:id, :tech, :code, :rc, :notes); END;", { id: toNumber(req.params.id), tech: toNumber(b.tech_id), code: b.code, rc: b.root_cause || null, notes: b.notes || null });
  return { ok: true };
}));
// Close a resolved ticket: pkg_ticket.close_ticket.
app.post("/api/tickets/:id/close", handle(async (req) => {
  await runPlsql("BEGIN pkg_ticket.close_ticket(:id, :tech); END;", { id: toNumber(req.params.id), tech: toNumber(req.body.tech_id) });
  return { ok: true };
}));
// Reopen a ticket as a new linked ticket: pkg_ticket.reopen_ticket. Returns the new ticket number.
app.post("/api/tickets/:id/reopen", handle(async (req) => {
  const out = await runPlsql("BEGIN :nid := pkg_ticket.reopen_ticket(:id, :reason); END;", {
    nid: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, id: toNumber(req.params.id), reason: req.body.reason });
  return { ticket_id: out.nid };
}));
// Hand a device to an employee: pkg_asset.assign_asset (trigger trg_asset_assignment_biu checks the asset).
app.post("/api/assets/:id/assign", handle(async (req) => {
  await runPlsql("BEGIN pkg_asset.assign_asset(:id, :emp, :notes); END;", { id: toNumber(req.params.id), emp: toNumber(req.body.emp_id), notes: req.body.notes || null });
  return { ok: true };
}));
// Take a device back into stock: pkg_asset.return_asset.
app.post("/api/assets/:id/return", handle(async (req) => {
  await runPlsql("BEGIN pkg_asset.return_asset(:id, :notes); END;", { id: toNumber(req.params.id), notes: req.body.notes || null });
  return { ok: true };
}));

// ---------- staff (script 07: pkg_staff) ----------
// Add an employee (and a technician row for support staff): pkg_staff.add_person. Returns the new emp_id.
app.post("/api/people", handle(async (req) => {
  const b = req.body;
  const out = await runPlsql(`BEGIN :id := pkg_staff.add_person(:fn, :ln, :email, :dept, :title, :role, :team, :lvl); END;`, {
    id: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, fn: b.first_name, ln: b.last_name, email: b.email,
    dept: b.dept_name, title: b.job_title || null, role: b.role, team: b.team_name || null, lvl: b.tech_level || null });
  return { emp_id: out.id };
}));
// Switch a person on ("Y") or off ("N"): pkg_staff.set_active.
app.post("/api/people/:id/active", handle(async (req) => {
  await runPlsql("BEGIN pkg_staff.set_active(:id, :active); END;", { id: toNumber(req.params.id), active: req.body.active });
  return { ok: true };
}));
// Change a person's details and role: pkg_staff.update_person.
app.post("/api/people/:id/update", handle(async (req) => {
  const b = req.body;
  await runPlsql("BEGIN pkg_staff.update_person(:id, :fn, :ln, :email, :dept, :title, :role, :team, :lvl); END;", {
    id: toNumber(req.params.id), fn: b.first_name, ln: b.last_name, email: b.email, dept: b.dept_name,
    title: b.job_title || null, role: b.role, team: b.team_name || null, lvl: b.tech_level || null });
  return { ok: true };
}));
// Delete a person who has no history: pkg_staff.delete_person.
app.post("/api/people/:id/delete", handle(async (req) => {
  await runPlsql("BEGIN pkg_staff.delete_person(:id); END;", { id: toNumber(req.params.id) });
  return { ok: true };
}));

// ---------- devices (script 09: pkg_asset_admin) ----------
// The device fields the add and edit forms send. Dates travel as text "YYYY-MM-DD".
function deviceBinds(b) {
  return {
    type: b.type_name, vendor: b.vendor_name, tag: b.asset_tag, serial: b.serial_no, model: b.model || null,
    bought: b.purchase_date || null, cost: toNumber(b.purchase_cost), warranty: b.warranty_end_date || null,
  };
}
// Add a device: pkg_asset_admin.add_asset. Returns the new asset_id.
app.post("/api/assets", handle(async (req) => {
  const out = await runPlsql(
    "BEGIN :id := pkg_asset_admin.add_asset(:type, :vendor, :tag, :serial, :model, :bought, :cost, :warranty); END;",
    { id: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, ...deviceBinds(req.body) });
  return { asset_id: out.id };
}));
// Change a device's details and status: pkg_asset_admin.update_asset.
app.post("/api/assets/:id/update", handle(async (req) => {
  await runPlsql(
    "BEGIN pkg_asset_admin.update_asset(:id, :type, :vendor, :tag, :serial, :model, :bought, :cost, :warranty, :status); END;",
    { id: toNumber(req.params.id), status: req.body.asset_status, ...deviceBinds(req.body) });
  return { ok: true };
}));
// Delete a device with no history: pkg_asset_admin.delete_asset.
app.post("/api/assets/:id/delete", handle(async (req) => {
  await runPlsql("BEGIN pkg_asset_admin.delete_asset(:id); END;", { id: toNumber(req.params.id) });
  return { ok: true };
}));

// ---------- backups (script 10: pkg_backup) ----------
// The backup history, the schedule, and when the scheduler job runs next.
app.get("/api/backups", handle(async () => {
  const history = await runQuery(`
    SELECT b.backup_id, b.backup_type, b.started_at, b.finished_at, b.status, b.file_name, b.file_bytes,
           b.row_summary, b.message, b.restored_from, CASE WHEN b.requested_by IS NULL THEN 'Scheduler' ELSE e.first_name || ' ' || e.last_name END AS requested_by_name,
           ROUND((CAST(b.finished_at AS DATE) - CAST(b.started_at AS DATE)) * 86400) AS seconds_taken
    FROM   backup_log b
    LEFT JOIN technician tc ON tc.tech_id = b.requested_by
    LEFT JOIN employee e ON e.emp_id = tc.emp_id
    ORDER BY b.backup_id DESC`);
  const [settings] = await runQuery("SELECT frequency, run_day, run_hour, time_zone, keep_count FROM backup_settings");
  // The scheduler job (DBMS_SCHEDULER). No row means there is no schedule.
  const [job] = await runQuery(`
    SELECT state, repeat_interval, next_run_date AS next_run_at, last_start_date AS last_run_at
    FROM   user_scheduler_jobs WHERE job_name = 'STARS_BACKUP_JOB'`);
  return { history, settings, job: job || null };
}));
// Back up now: pkg_backup.run_backup. Waits until Data Pump finishes (about 15 seconds).
app.post("/api/backups/run", handle(async (req) => {
  const out = await runPlsql("BEGIN :id := pkg_backup.run_backup('Manual', :tech); END;", {
    id: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, tech: toNumber(req.body.tech_id) });
  return { backup_id: out.id };
}));
// Save the schedule and keep count: pkg_backup.set_schedule (creates the DBMS_SCHEDULER job).
app.post("/api/backups/schedule", handle(async (req) => {
  const b = req.body;
  await runPlsql("BEGIN pkg_backup.set_schedule(:freq, :day, :hour, :keep, :zone); END;", {
    freq: b.frequency, day: b.run_day || null, hour: toNumber(b.run_hour), keep: toNumber(b.keep_count), zone: b.time_zone || null });
  return { ok: true };
}));
// Restore every STARS table from one backup: pkg_backup.restore_backup. Waits until Data Pump finishes.
app.post("/api/backups/:id/restore", handle(async (req) => {
  const out = await runPlsql("BEGIN :id := pkg_backup.restore_backup(:backup, :tech); END;", {
    id: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER }, backup: toNumber(req.params.id), tech: toNumber(req.body.tech_id) });
  return { backup_id: out.id };
}));
// Start the scheduled job now, in the background: pkg_backup.run_job_now.
app.post("/api/backups/run-job", handle(async () => {
  await runPlsql("BEGIN pkg_backup.run_job_now; END;");
  return { ok: true };
}));

// ---------- start the server ----------
// Connect to Oracle, then start listening. If Oracle is not reachable, the server still starts:
// /api/health then fails, and the React app falls back to its built-in sample data.
const PORT = process.env.PORT || 3001;
(async () => {
  try {
    pool = await oracledb.createPool({ user: process.env.DB_USER, password: process.env.DB_PASSWORD, connectString: process.env.DB_CONNECT });
    console.log("Connected to Oracle as " + process.env.DB_USER);
  } catch (e) {
    console.error("Could not connect to Oracle: " + firstLineOfError(e));
    console.error("Check DB_USER, DB_PASSWORD and DB_CONNECT in the .env file. The app will open with sample data.");
  }
  app.listen(PORT, () => console.log("STARS is running at http://localhost:" + PORT));
})();
