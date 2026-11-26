// This file is the only place the screens get data from.
//
// Live mode:   the small API (server.js) runs our Oracle views and packages.
// Sample mode: a built-in copy of our sample data (sampleData.js).
//              Used by the online link, or when Oracle is not running.
import { sampleDatabase, sampleDataSource } from "./sampleData.js";

export { sampleDataSource };

let liveMode = false; // true when the API answered and Oracle is connected

// True when the screens are showing live Oracle data.
export function isLive() {
  return liveMode;
}

// Asks the API "are you there?". If it answers within 2.5 seconds, we use live data.
export async function checkForLiveDatabase() {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2500);
    const response = await fetch("api/health", { signal: controller.signal });
    clearTimeout(timer);

    if (!response.ok) {
      liveMode = false;
      return null;
    }
    const answer = await response.json();
    liveMode = answer.ok === true;
    return liveMode ? answer : null;
  } catch (error) {
    liveMode = false; // no API, so use the sample data
    return null;
  }
}

// Dates arrive from the API as text. Turn them back into real dates.
// Any field ending in _at or _date (or called last_seen) is a date.
function textToDates(value) {
  if (Array.isArray(value)) {
    return value.map(textToDates);
  }
  if (value && typeof value === "object") {
    const result = {};
    for (const key of Object.keys(value)) {
      const field = value[key];
      const isDateField = key.endsWith("_at") || key.endsWith("_date") || key === "last_seen";
      if (isDateField && typeof field === "string") {
        result[key] = new Date(field);
      } else {
        result[key] = textToDates(field);
      }
    }
    return result;
  }
  return value;
}

// Read from the API.
async function getFromApi(path) {
  const response = await fetch("api/" + path);
  const body = await response.json();
  if (!response.ok) {
    throw new Error(body.error || "Request failed");
  }
  return textToDates(body);
}

// Send a change to the API. If Oracle blocks it, the error message comes back here.
async function sendToApi(path, details) {
  const response = await fetch("api/" + path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(details || {}),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(body.error || "Request failed");
  }
  return body;
}

export const api = {
  // Everything the screens need, in one go.
  // Live: vw_ticket_details, vw_technician_workload, vw_sla_compliance, vw_recurring_issues, assets, lookups.
  async loadAll() {
    if (!liveMode) {
      return {
        tickets: sampleDatabase.ticketDetails(),
        workload: sampleDatabase.technicianWorkload(),
        sla: sampleDatabase.slaCompliance(),
        recurring: sampleDatabase.recurringIssues(),
        assets: sampleDatabase.assets(),
        lookups: sampleDatabase.lookups(),
      };
    }
    const tickets = await getFromApi("tickets");
    const workload = await getFromApi("workload");
    const sla = await getFromApi("sla");
    const recurring = await getFromApi("recurring");
    const assets = await getFromApi("assets");
    const lookups = await getFromApi("lookups");
    return { tickets, workload, sla, recurring, assets, lookups };
  },

  // The history of one ticket (TICKET_UPDATE), oldest first.
  async updates(ticketId) {
    if (liveMode) return getFromApi("tickets/" + ticketId + "/updates");
    return sampleDatabase.ticketUpdates(ticketId);
  },

  // Who held one asset over time (vw_asset_history).
  // encodeURIComponent makes the tag safe to put in a web address.
  async assetHistory(assetTag) {
    if (liveMode) return getFromApi("assets/" + encodeURIComponent(assetTag) + "/history");
    return sampleDatabase.assetHistory(assetTag);
  },

  // pkg_ticket.create_ticket -> returns the new ticket number
  async createTicket(ticket) {
    if (liveMode) {
      const answer = await sendToApi("tickets", ticket);
      return answer.ticket_id;
    }
    return sampleDatabase.createTicket(ticket);
  },

  // sp_assign_ticket
  async assignTicket(ticketId, techId, note) {
    if (liveMode) return sendToApi("tickets/" + ticketId + "/assign", { tech_id: techId, note: note });
    return sampleDatabase.assignTicket(ticketId, techId, note);
  },

  // sp_change_status
  async changeStatus(ticketId, newStatus, techId, note) {
    if (liveMode) return sendToApi("tickets/" + ticketId + "/status", { status: newStatus, tech_id: techId, note: note });
    return sampleDatabase.changeStatus(ticketId, newStatus, techId, note);
  },

  // pkg_ticket.change_priority
  async changePriority(ticketId, priority, techId, reason) {
    if (liveMode) return sendToApi("tickets/" + ticketId + "/priority", { priority: priority, tech_id: techId, reason: reason });
    return sampleDatabase.changePriority(ticketId, priority, techId, reason);
  },

  // pkg_ticket.resolve_ticket
  async resolveTicket(ticketId, fix) {
    if (liveMode) return sendToApi("tickets/" + ticketId + "/resolve", fix);
    return sampleDatabase.resolveTicket(ticketId, fix.tech_id, fix.code, fix.root_cause, fix.notes);
  },

  // pkg_ticket.close_ticket
  async closeTicket(ticketId, techId) {
    if (liveMode) return sendToApi("tickets/" + ticketId + "/close", { tech_id: techId });
    return sampleDatabase.closeTicket(ticketId, techId);
  },

  // pkg_ticket.reopen_ticket -> returns the new ticket number
  async reopenTicket(ticketId, reason) {
    if (liveMode) {
      const answer = await sendToApi("tickets/" + ticketId + "/reopen", { reason: reason });
      return answer.ticket_id;
    }
    return sampleDatabase.reopenTicket(ticketId, reason);
  },

  // pkg_asset.assign_asset
  async assignAsset(assetId, employeeId, notes) {
    if (liveMode) return sendToApi("assets/" + assetId + "/assign", { emp_id: employeeId, notes: notes });
    return sampleDatabase.assignAsset(assetId, employeeId, notes);
  },

  // pkg_staff.add_person (script 07) -> returns the new emp_id
  async addPerson(person) {
    if (liveMode) {
      const answer = await sendToApi("people", person);
      return answer.emp_id;
    }
    return sampleDatabase.addPerson(person);
  },

  // pkg_staff.set_active (script 07)
  async setActive(empId, active) {
    if (liveMode) return sendToApi("people/" + empId + "/active", { active: active });
    return sampleDatabase.setActive(empId, active);
  },

  // pkg_staff.update_person (script 07)
  async updatePerson(empId, person) {
    if (liveMode) return sendToApi("people/" + empId + "/update", person);
    return sampleDatabase.updatePerson(empId, person);
  },

  // pkg_staff.delete_person (script 07)
  async deletePerson(empId) {
    if (liveMode) return sendToApi("people/" + empId + "/delete");
    return sampleDatabase.deletePerson(empId);
  },

  // pkg_asset_admin.add_asset (script 09) -> returns the new asset_id
  async addAsset(device) {
    if (liveMode) {
      const answer = await sendToApi("assets", device);
      return answer.asset_id;
    }
    return sampleDatabase.addAsset(device);
  },

  // pkg_asset_admin.update_asset (script 09)
  async updateAsset(assetId, device) {
    if (liveMode) return sendToApi("assets/" + assetId + "/update", device);
    return sampleDatabase.updateAsset(assetId, device);
  },

  // pkg_asset_admin.delete_asset (script 09)
  async deleteAsset(assetId) {
    if (liveMode) return sendToApi("assets/" + assetId + "/delete");
    return sampleDatabase.deleteAsset(assetId);
  },

  // pkg_asset.return_asset
  async returnAsset(assetId, notes) {
    if (liveMode) return sendToApi("assets/" + assetId + "/return", { notes: notes });
    return sampleDatabase.returnAsset(assetId, notes);
  },

  // Backups (script 10): history, schedule and the scheduler job
  async loadBackups() {
    if (liveMode) return getFromApi("backups");
    return sampleDatabase.backups();
  },

  // pkg_backup.run_backup -> returns the new backup_id. Waits until the backup is finished.
  async runBackup(techId) {
    if (liveMode) {
      const answer = await sendToApi("backups/run", { tech_id: techId });
      return answer.backup_id;
    }
    return sampleDatabase.runBackup(techId);
  },

  // pkg_backup.set_schedule
  async saveBackupSchedule(settings) {
    if (liveMode) return sendToApi("backups/schedule", settings);
    return sampleDatabase.saveBackupSchedule(settings);
  },

  // pkg_backup.restore_backup -> returns the id of the new Restore row. Waits until it is finished.
  async restoreBackup(backupId, techId) {
    if (liveMode) {
      const answer = await sendToApi("backups/" + backupId + "/restore", { tech_id: techId });
      return answer.backup_id;
    }
    return sampleDatabase.restoreBackup(backupId, techId);
  },

  // pkg_backup.run_job_now: starts the scheduled backup in the background
  async runBackupJob() {
    if (liveMode) return sendToApi("backups/run-job");
    return sampleDatabase.runBackupJob();
  },
};
