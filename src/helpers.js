// Small helper functions used by many screens.
import { now } from "./clock.js";

export const ONE_HOUR = 60 * 60 * 1000; // one hour in milliseconds

// A ticket is "active" while someone still has work to do on it.
export const ACTIVE_STATUSES = ["Open", "In Progress"];

// True when the ticket is Open or In Progress.
export function isActive(ticket) {
  return ACTIVE_STATUSES.includes(ticket.status_name);
}

// Example: "24 Nov, 14:05"
export function formatDateTime(date) {
  if (!date) return "";
  return date.toLocaleString("en-CA", {
    day: "numeric",
    month: "short",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
}

// Example: "24 Nov 2026"
export function formatDate(date) {
  if (!date) return "";
  return date.toLocaleDateString("en-CA", { day: "numeric", month: "short", year: "numeric" });
}

// Example: 5 -> "5 h", 72 -> "3 days"
export function formatHours(hours) {
  if (hours >= 48) {
    return Math.round(hours / 24) + " days";
  }
  return Math.max(1, Math.round(hours)) + " h";
}

// Example: "Chloe Martin" -> "CM"
export function getInitials(name) {
  if (!name) return "?";
  const parts = name.split(" ");
  let initials = "";
  for (const part of parts) {
    initials = initials + part[0];
  }
  return initials.slice(0, 2);
}

// Plain-English text about the fix deadline.
// Examples: "Due in 3 h", "5 h overdue", "Fixed on time", "Fixed 8 h late"
export function describeDueTime(ticket) {
  if (ticket.resolved_at) {
    if (ticket.sla_status === "Met") {
      return "Fixed on time";
    }
    const hoursLate = (ticket.resolved_at - ticket.due_at) / ONE_HOUR;
    return "Fixed " + formatHours(hoursLate) + " late";
  }

  if (!isActive(ticket)) {
    return "";
  }

  // Live Oracle sends hours_left, worked out with Oracle's clock, so this text
  // matches the Overdue / At Risk label from fn_sla_status.
  // The offline copy has no hours_left, so there we use the app's own clock.
  let hoursLeft;
  if (typeof ticket.hours_left === "number") {
    hoursLeft = ticket.hours_left;
  } else {
    hoursLeft = (ticket.due_at - now()) / ONE_HOUR;
  }
  if (hoursLeft >= 0) {
    return "Due in " + formatHours(hoursLeft);
  }
  return formatHours(-hoursLeft) + " overdue";
}

// Counts tickets by one field, biggest first.
// Example: countBy(tickets, "category_name") -> [["Hardware", 7], ["Software", 3], ...]
export function countBy(tickets, fieldName) {
  const counts = {};
  for (const ticket of tickets) {
    const value = ticket[fieldName];
    if (!value) continue;
    counts[value] = (counts[value] || 0) + 1;
  }
  const rows = Object.entries(counts);
  rows.sort((a, b) => b[1] - a[1]);
  return rows;
}

// Turns "In Progress" into "InProgress" so it can be used as a CSS class name.
export function cssName(text) {
  return String(text).replace(/[\s/]/g, "");
}
