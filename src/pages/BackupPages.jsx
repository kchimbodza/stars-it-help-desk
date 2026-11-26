// Screen for the manager: Backups.
// Back up now, restore a backup, set a daily or weekly schedule, choose how many backups to keep, and see the history.
// Uses pkg_backup from script 10: Oracle Data Pump makes the file, DBMS_SCHEDULER runs the schedule.
import React, { useEffect, useState } from "react";
import { api } from "../api.js";
import { formatDateTime } from "../helpers.js";
import { Card, StatTile } from "../components/Shared.jsx";

const FREQUENCIES = ["Off", "Daily", "Weekly"];
const DAYS = [["MON", "Monday"], ["TUE", "Tuesday"], ["WED", "Wednesday"], ["THU", "Thursday"], ["FRI", "Friday"], ["SAT", "Saturday"], ["SUN", "Sunday"]];
const HOURS = Array.from({ length: 24 }, (_, hour) => hour);
const KEEP_CHOICES = [1, 2, 3, 5, 7, 14, 30];

// Example: 2 -> "02:00"
function hourText(hour) {
  return String(hour).padStart(2, "0") + ":00";
}

// Example: 1536000 -> "1.5 MB"
function sizeText(bytes) {
  if (!bytes) return "";
  if (bytes < 1024 * 1024) return Math.round(bytes / 1024) + " KB";
  return (bytes / (1024 * 1024)).toFixed(1) + " MB";
}

// Example: "Daily at 02:00" or "Every Sunday at 02:00"
function scheduleText(settings) {
  if (!settings || settings.frequency === "Off") return "No schedule";
  if (settings.frequency === "Daily") return "Daily at " + hourText(settings.run_hour);
  const day = DAYS.find((d) => d[0] === settings.run_day);
  return "Every " + (day ? day[1] : settings.run_day) + " at " + hourText(settings.run_hour);
}

// The colour of each status label.
const STATUS_CLASS = { Done: "status-Resolved", Running: "status-InProgress", Failed: "backup-failed", Removed: "status-Cancelled" };

export function Backups({ runAction, technicianId }) {
  const [info, setInfo] = useState(null); // { history, settings, job }
  const [busy, setBusy] = useState(false); // true while a backup or restore is working
  const [confirmRestore, setConfirmRestore] = useState(null); // the backup_id waiting for the second click
  const [watchUntil, setWatchUntil] = useState(0); // keep refreshing until this time (after "Run the scheduled job now")

  // Read the history and schedule again.
  async function refresh() {
    setInfo(await api.loadBackups());
  }

  useEffect(() => { refresh(); }, []);

  // While a backup is running, refresh every 2 seconds so the row turns from Running to Done.
  const anyRunning = info && info.history.some((row) => row.status === "Running");
  useEffect(() => {
    if (!busy && !anyRunning && Date.now() > watchUntil) return;
    const timer = setInterval(refresh, 2000);
    return () => clearInterval(timer);
  }, [busy, anyRunning, watchUntil]);

  if (!info) return <p className="muted">Loading backups…</p>;

  const { history, settings, job } = info;
  const done = history.filter((row) => row.status === "Done" && row.backup_type !== "Restore");
  const lastDone = done[0];
  const totalBytes = done.reduce((sum, row) => sum + (row.file_bytes || 0), 0);

  // Back up now: pkg_backup.run_backup (waits until Data Pump is finished).
  async function backUpNow() {
    setBusy(true);
    setTimeout(refresh, 700); // show the "Running" row while Data Pump works
    await runAction(
      async () => {
        try {
          return await api.runBackup(technicianId);
        } finally {
          await refresh();
        }
      },
      (backupId) => "Backup #" + backupId + " finished. Oracle Data Pump wrote the file.",
    );
    setBusy(false);
  }

  // Restore: pkg_backup.restore_backup. Two clicks, because it replaces today's data.
  async function restore(backupId) {
    if (confirmRestore !== backupId) {
      setConfirmRestore(backupId);
      setTimeout(() => setConfirmRestore((current) => (current === backupId ? null : current)), 4000);
      return;
    }
    setConfirmRestore(null);
    setBusy(true);
    setTimeout(refresh, 700);
    await runAction(
      async () => {
        try {
          return await api.restoreBackup(backupId, technicianId);
        } finally {
          await refresh();
        }
      },
      () => "Restored backup #" + backupId + ". Every STARS table is back as it was at that time.",
    );
    setBusy(false);
  }

  // Run the scheduled job now: pkg_backup.run_job_now (DBMS_SCHEDULER runs it in the background).
  async function runJobNow() {
    await runAction(
      async () => {
        try {
          return await api.runBackupJob();
        } finally {
          setWatchUntil(Date.now() + 120000);
          setTimeout(refresh, 1500);
        }
      },
      () => "The scheduler started the backup job. Watch it appear in the history.",
    );
  }

  return (
    <div className="stack">
      <div className="stats">
        <StatTile label="Last backup" value={lastDone ? formatDateTime(lastDone.finished_at) : "None yet"}
          note={lastDone ? lastDone.backup_type + " · " + lastDone.requested_by_name + " · " + lastDone.seconds_taken + " s" : "press Back up now"} />
        <StatTile label="Next scheduled backup" value={job && job.next_run_at ? formatDateTime(job.next_run_at) : "Off"}
          note={scheduleText(settings)} colour={job ? "" : "warn"} />
        <StatTile label="Backups kept" value={done.length} note={"keep count: " + settings.keep_count} />
        <StatTile label="Space used" value={sizeText(totalBytes) || "0 KB"} note="Data Pump files on the server" />
      </div>

      <div className="grid main-and-side">
        <Card title="Backup history" subtitle="Every backup and restore. Old files are deleted, but the row stays."
          dataTag="BACKUP_LOG, pkg_backup.restore_backup" showDataTag>
          <div className="table-wrap">
            <table className="table">
              <thead>
                <tr><th>#</th><th>Started</th><th>Type</th><th>Status</th><th>File and contents</th><th>Size</th><th>Took</th><th></th></tr>
              </thead>
              <tbody>
                {history.map((row) => (
                  <tr key={row.backup_id} className="not-clickable">
                    <td className="number">{row.backup_id}</td>
                    <td>{formatDateTime(row.started_at)}<div className="small muted">{row.requested_by_name}</div></td>
                    <td>{row.backup_type}{row.restored_from && <div className="small muted">from #{row.restored_from}</div>}</td>
                    <td>
                      <span className={"pill " + STATUS_CLASS[row.status]}>
                        {row.status === "Running" && <span className="pulse-dot" aria-hidden="true" />}
                        {row.status}
                      </span>
                    </td>
                    <td>
                      <code className="small">{row.file_name}</code>
                      <div className="small muted">{row.backup_type === "Restore" && row.status === "Done" ? row.message
                        : row.status === "Done" || row.status === "Running" ? row.row_summary : row.message}</div>
                    </td>
                    <td className="nowrap">{sizeText(row.file_bytes)}</td>
                    <td className="nowrap">{row.seconds_taken !== null && row.seconds_taken !== undefined ? row.seconds_taken + " s" : ""}</td>
                    <td>
                      {row.status === "Done" && row.backup_type !== "Restore" && (
                        <button className={"button slim danger" + (confirmRestore === row.backup_id ? " confirm" : "")}
                          disabled={busy || anyRunning} onClick={() => restore(row.backup_id)}>
                          {confirmRestore === row.backup_id ? "Click again to restore" : "Restore"}
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
                {history.length === 0 && (
                  <tr className="not-clickable"><td colSpan="8" className="muted">No backups yet. Press Back up now.</td></tr>
                )}
              </tbody>
            </table>
          </div>
        </Card>

        <div className="stack">
          <Card title="Back up now" subtitle="Saves every STARS table, view, package and row into one file."
            dataTag="pkg_backup.run_backup" showDataTag>
            <div className="form">
              <button className="button dark big" onClick={backUpNow} disabled={busy || anyRunning}>
                {busy || anyRunning ? "Working…" : "Back up now"}
              </button>
              <ul className="small muted backup-notes">
                <li>Oracle Data Pump (DBMS_DATAPUMP) writes a <code>.dmp</code> file to DATA_PUMP_DIR on the database server.</li>
                <li>Only one backup runs at a time (rule R31).</li>
                <li>To go back to a backup, press <b>Restore</b> on its row. Data Pump import puts every STARS table back as it was (rows added later are gone). The backup history is kept.</li>
              </ul>
            </div>
          </Card>

          <ScheduleForm key={JSON.stringify(settings)} settings={settings} job={job} runAction={runAction}
            onSaved={refresh} onRunJob={runJobNow} />
        </div>
      </div>
    </div>
  );
}

// The schedule and keep count: pkg_backup.set_schedule (creates or changes the DBMS_SCHEDULER job).
function ScheduleForm({ settings, job, runAction, onSaved, onRunJob }) {
  const [frequency, setFrequency] = useState(settings.frequency);
  const [day, setDay] = useState(settings.run_day || "SUN");
  const [hour, setHour] = useState(settings.run_hour);
  const [keep, setKeep] = useState(settings.keep_count);

  // The browser's time zone, for example "America/Toronto", so 02:00 means 2 a.m. here.
  const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";

  function save(event) {
    event.preventDefault();
    runAction(
      async () => {
        try {
          return await api.saveBackupSchedule({ frequency, run_day: day, run_hour: hour, keep_count: keep, time_zone: timeZone });
        } finally {
          await onSaved();
        }
      },
      () => frequency === "Off" ? "Schedule turned off. The scheduler job was removed." : "Saved. Oracle's scheduler will back up " + scheduleText({ frequency, run_day: day, run_hour: hour }).toLowerCase() + ".",
    );
  }

  const keepChoices = KEEP_CHOICES.includes(Number(keep)) ? KEEP_CHOICES : [...KEEP_CHOICES, Number(keep)].sort((a, b) => a - b);

  return (
    <Card title="Schedule" subtitle={job ? "Oracle's scheduler job is " + String(job.state).toLowerCase() + "." : "No scheduled backups yet."}
      dataTag="pkg_backup.set_schedule, DBMS_SCHEDULER" showDataTag>
      <form className="form" onSubmit={save}>
        <fieldset>
          <legend>How often</legend>
          <div className="segmented small-segmented" role="group" aria-label="How often">
            {FREQUENCIES.map((name) => (
              <button type="button" key={name} className={frequency === name ? "selected" : ""} aria-pressed={frequency === name}
                onClick={() => setFrequency(name)}>{name}</button>
            ))}
          </div>
        </fieldset>
        <div className="two-columns">
          {frequency === "Weekly" && (
            <label>
              Day
              <select value={day} onChange={(event) => setDay(event.target.value)}>
                {DAYS.map(([code, name]) => <option key={code} value={code}>{name}</option>)}
              </select>
            </label>
          )}
          <label>
            Time
            <select value={hour} disabled={frequency === "Off"} onChange={(event) => setHour(Number(event.target.value))}>
              {HOURS.map((h) => <option key={h} value={h}>{hourText(h)}</option>)}
            </select>
          </label>
          <label>
            Keep the newest
            <select value={keep} onChange={(event) => setKeep(Number(event.target.value))}>
              {keepChoices.map((n) => <option key={n} value={n}>{n} {n === 1 ? "backup" : "backups"}</option>)}
            </select>
          </label>
        </div>
        <div className="row gap8 wrap">
          <button className="button dark">Save schedule</button>
          <button type="button" className="button" onClick={onRunJob}>Run the scheduled job now</button>
        </div>
        <p className="small muted">Times are in {timeZone}. "Run the scheduled job now" starts the real scheduler job, so you do not have to wait for the night run.</p>
      </form>
    </Card>
  );
}
