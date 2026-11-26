// A built-in copy of our sample data (the same rows as G1_03_Data_Insert.sql).
// The online link uses this, because it cannot reach our Oracle database.
//
// The functions at the bottom follow the same business rules as our
// triggers and packages, so the online app gives the same errors as Oracle.

import snapshot from "./snapshot.json" with { type: "json" };
import { now, nowDate, startClockAt } from "./clock.js";

const ONE_HOUR = 60 * 60 * 1000;
const ONE_DAY = 24 * ONE_HOUR;
const START_TIME = Date.now();

// Like "SYSTIMESTAMP - 5 hours" in the SQL script.
function hoursAgo(hours) {
  return new Date(START_TIME - hours * ONE_HOUR);
}

// "2024-03-15" -> a date
function dateOf(text) {
  return new Date(text + "T00:00:00");
}

// Turns a list of rows into a list of objects with named fields.
// Example: toObjects(["id", "name"], [[1, "Ann"]]) -> [{ id: 1, name: "Ann" }]
function toObjects(columnNames, rows) {
  return rows.map((row) => {
    const result = {};
    columnNames.forEach((name, index) => {
      result[name] = row[index];
    });
    return result;
  });
}

// ---------- Lookup tables ----------
const departments = toObjects(["dept_id", "dept_name"], [
  [10, "Finance"], [20, "Human Resources"], [30, "Sales"], [40, "Marketing"], [50, "Operations"],
  [60, "Legal"], [70, "Customer Service"], [80, "Information Technology"], [90, "Procurement"],
  [100, "Research and Development"],
]);

const supportTeams = toObjects(["team_id", "team_name"], [
  [1, "Service Desk"], [2, "Desktop Support"], [3, "Network Team"], [4, "Identity and Access"], [5, "Infrastructure"],
]);

const vendors = toObjects(["vendor_id", "vendor_name"], [
  [201, "Dell"], [202, "Lenovo"], [203, "HP"], [204, "Apple"], [205, "Cisco"], [206, "Logitech"],
  [207, "Samsung"], [208, "Microsoft"], [209, "Brother"], [210, "Jabra"], [211, "Acer"],
]);

const assetTypes = toObjects(["asset_type_id", "type_name", "expected_life_months"], [
  [1, "Laptop", 48], [2, "Desktop", 60], [3, "Monitor", 72], [4, "Printer", 60], [5, "Phone", 36], [6, "Peripheral", 36],
]);

const categories = toObjects(["category_id", "team_id", "category_name"], [
  [1, 2, "Hardware"], [2, 1, "Software"], [3, 3, "Network"], [4, 4, "Access Request"], [5, 1, "Email"],
]);

const priorities = toObjects(["priority_id", "priority_name", "resolution_hours"], [
  [1, "Critical", 4], [2, "High", 8], [3, "Medium", 24], [4, "Low", 72], [5, "Planned", 168],
]);

// step = the order a ticket moves through. is_closed_state = Y means no more work.
const statuses = toObjects(["status_id", "status_name", "is_closed_state", "step"], [
  [1, "Open", "N", 1], [2, "In Progress", "N", 2], [3, "Resolved", "N", 3], [4, "Closed", "Y", 4], [5, "Cancelled", "Y", 5],
]);

// ---------- People ----------
const employees = toObjects(["emp_id", "dept_id", "first_name", "last_name", "job_title", "is_active"], [
  [1001, 10, "Aisha", "Khan", "Financial Analyst", "Y"],
  [1002, 20, "Daniel", "Moreau", "HR Advisor", "Y"],
  [1003, 30, "Priya", "Nair", "Account Executive", "Y"],
  [1004, 40, "Lucas", "Silva", "Content Specialist", "Y"],
  [1005, 50, "Grace", "Okafor", "Operations Coordinator", "Y"],
  [1006, 60, "Ethan", "Clarke", "Legal Counsel", "Y"],
  [1007, 70, "Mei", "Lin", "Customer Support Agent", "Y"],
  [1008, 90, "Omar", "Haddad", "Buyer", "Y"],
  [1009, 100, "Sofia", "Rossi", "Research Scientist", "Y"],
  [1010, 10, "Jacob", "Thompson", "Payroll Officer", "N"], // inactive
  [1011, 80, "Tendai", "Moyo", "Service Desk Manager", "Y"],
  [1012, 80, "Hannah", "Wright", "IT Support Technician", "Y"],
  [1013, 80, "Ravi", "Patel", "IT Support Analyst", "Y"],
  [1014, 80, "Chloe", "Martin", "Senior Desktop Engineer", "Y"],
  [1015, 80, "Samuel", "Adeyemi", "Desktop Support Analyst", "Y"],
  [1016, 80, "Nadia", "Hussain", "Senior Network Engineer", "Y"],
  [1017, 80, "Kevin", "Tran", "Network Technician", "Y"],
  [1018, 80, "Laura", "Bennett", "Identity and Access Analyst", "Y"],
  [1019, 80, "Marcus", "Reid", "Senior Systems Engineer", "Y"],
  [1020, 80, "Julia", "Novak", "Desktop Support Technician", "Y"],
]);

const technicians = toObjects(["tech_id", "emp_id", "team_id", "tech_level", "max_open_tickets", "is_available"], [
  [501, 1011, 1, "Manager", 20, "Y"],
  [502, 1012, 1, "Junior", 10, "Y"],
  [503, 1013, 1, "Intermediate", 15, "Y"],
  [504, 1014, 2, "Senior", 15, "Y"],
  [505, 1015, 2, "Intermediate", 15, "Y"],
  [506, 1016, 3, "Senior", 15, "Y"],
  [507, 1017, 3, "Junior", 10, "Y"],
  [508, 1018, 4, "Intermediate", 15, "Y"],
  [509, 1019, 5, "Senior", 12, "Y"],
  [510, 1020, 2, "Junior", 10, "N"], // Julia Novak, on leave
]);

// ---------- Assets ----------
const assets = toObjects(
  ["asset_id", "asset_type_id", "vendor_id", "asset_tag", "model", "purchase_date", "purchase_cost", "warranty_end_date", "asset_status"],
  [
    [3001, 1, 201, "STR-LT-0001", "Latitude 7450", "2024-03-15", 1849.99, "2027-03-15", "Assigned"],
    [3002, 1, 202, "STR-LT-0002", "ThinkPad T14 Gen 5", "2023-09-01", 1599.00, "2026-09-01", "Assigned"],
    [3003, 1, 204, "STR-LT-0003", "MacBook Air 13 M3", "2024-06-10", 1499.00, "2025-06-10", "Assigned"],
    [3004, 2, 203, "STR-DT-0001", "EliteDesk 800 G9", "2023-01-20", 1199.00, "2026-01-20", "Assigned"],
    [3005, 3, 201, "STR-MN-0001", "P2723QE 27-inch", "2024-03-15", 529.99, "2027-03-15", "Assigned"],
    [3006, 3, 207, "STR-MN-0002", "ViewFinity S8 32-inch", "2023-11-05", 649.00, "2026-11-05", "Assigned"],
    [3007, 4, 203, "STR-PR-0001", "LaserJet Pro 4001dn", "2022-08-12", 459.00, "2025-08-12", "Assigned"],
    [3008, 4, 209, "STR-PR-0002", "HL-L5210DW", "2024-10-01", 389.00, "2026-10-01", "In Repair"],
    [3009, 5, 205, "STR-PH-0001", "IP Phone 8845", "2022-02-14", 499.00, "2025-02-14", "Assigned"],
    [3010, 6, 206, "STR-PE-0001", "MX Keys Keyboard", "2025-01-08", 139.99, "2026-01-08", "In Stock"],
    [3011, 6, 210, "STR-PE-0002", "Evolve2 65 Headset", "2024-02-05", 289.00, "2026-02-05", "Assigned"],
    [3012, 1, 202, "STR-LT-0004", "ThinkPad X1 Carbon Gen 7", "2019-05-20", 2199.00, "2022-05-20", "Retired"],
  ]
);
for (const asset of assets) {
  asset.purchase_date = dateOf(asset.purchase_date);
  asset.warranty_end_date = dateOf(asset.warranty_end_date);
}

// Who held which asset. A blank returned_date means they still have it.
const assetAssignments = toObjects(["asset_id", "emp_id", "assigned_date", "returned_date", "condition_notes"], [
  [3002, 1010, "2023-09-05", "2025-06-30", "New laptop. Returned when employee left"],
  [3012, 1010, "2019-05-27", "2023-09-05", "Replaced by newer model"],
  [3001, 1001, "2024-03-20", null, "New, sealed box"],
  [3002, 1003, "2025-07-07", null, "Re-imaged, small scratch on lid"],
  [3003, 1004, "2024-06-12", null, "New"],
  [3004, 1005, "2023-01-25", null, "New"],
  [3005, 1001, "2024-03-20", null, "New"],
  [3006, 1009, "2023-11-10", null, "New"],
  [3007, 1005, "2022-08-15", null, "Shared printer, Operations floor"],
  [3009, 1007, "2024-02-06", null, "Used, good condition"],
  [3011, 1007, "2024-02-06", null, "New"],
  [3010, 1002, "2025-01-10", "2025-10-15", "Returned, works fine"],
  [3008, 1006, "2024-10-03", null, "Returned for vendor repair"],
]);
for (const row of assetAssignments) {
  row.assigned_date = dateOf(row.assigned_date);
  row.returned_date = row.returned_date ? dateOf(row.returned_date) : null;
}
// The printer in repair was returned 9 days ago (like TRUNC(SYSDATE) - 9 in the script).
assetAssignments[assetAssignments.length - 1].returned_date = new Date(START_TIME - 9 * ONE_DAY);

// ---------- Tickets ----------
// created_hours_ago and closed_hours_ago work like "SYSTIMESTAMP - n hours" in the script.
const tickets = toObjects(
  ["ticket_id", "requester_emp_id", "asset_id", "category_id", "priority_id", "status_id", "title", "description",
    "original_ticket_id", "channel", "created_hours_ago", "closed_hours_ago"],
  [
    [5001, 1001, 3001, 1, 2, 4, "Laptop will not turn on", "Laptop does not power on even when plugged in. The charging light flashes orange.", null, "Portal", 600, 576],
    [5002, 1003, 3002, 2, 3, 4, "Excel crashes with large files", "Excel closes without warning when opening the monthly sales report (40 MB).", null, "Email", 560, 520],
    [5003, 1007, 3009, 3, 2, 4, "Desk phone has no dial tone", "Desk phone shows \"Registering\" and there is no dial tone.", null, "Walk-in", 520, 500],
    [5004, 1010, null, 4, 2, 4, "Password reset for payroll system", "Locked out of the payroll system after the password expired. Payroll runs today.", null, "Phone", 480, 470],
    [5005, 1005, 3007, 1, 3, 4, "Printer jams on every job", "The Operations printer jams on almost every print job.", null, "Portal", 450, 420],
    [5006, 1009, 3006, 1, 4, 4, "Monitor flickers", "Monitor flickers every few minutes and sometimes goes black.", null, "Portal", 400, 300],
    [5007, 1004, 3003, 2, 3, 3, "Cannot install design software", "The installer asks for an admin password when installing the design app.", null, "Portal", 300, null],
    [5008, 1006, 3008, 1, 2, 3, "Printer shows error 50.4", "The Legal printer shows error 50.4 and will not print contracts.", null, "Phone", 260, null],
    [5009, 1001, 3005, 1, 3, 4, "Second monitor not detected", "Laptop does not detect the second monitor after docking.", null, "Portal", 200, 180],
    [5010, 1008, null, 5, 4, 4, "Shared mailbox missing", "The Procurement shared mailbox no longer shows in Outlook.", null, "Email", 150, 140],
    [5011, 1001, 3001, 1, 1, 2, "Laptop battery swelling again", "The new battery is swelling and the laptop case is lifting. Same laptop as ticket 5001.", 5001, "Phone", 2, null],
    [5012, 1003, null, 3, 2, 2, "VPN drops every few minutes", "VPN disconnects every 5 to 10 minutes when working from home.", null, "Portal", 7, null],
    [5013, 1007, 3011, 1, 3, 1, "Headset microphone not working", "Customers cannot hear me on calls. The headset microphone seems dead.", null, "Portal", 30, null],
    [5014, 1009, null, 4, 5, 1, "Access to research shared drive", "Please give me read and write access to the Research shared drive for the new project.", null, "Portal", 10, null],
    [5015, 1004, null, 2, 4, 5, "Request new font licence", "Need a licence for a new font family for the brand refresh.", null, "Email", 100, 98],
  ]
);
for (const ticket of tickets) {
  ticket.created_at = hoursAgo(ticket.created_hours_ago);
  ticket.closed_at = ticket.closed_hours_ago === null ? null : hoursAgo(ticket.closed_hours_ago);
  // Business rule 4: the fix is due "resolution hours" after the ticket was raised.
  ticket.due_at = new Date(ticket.created_at.getTime() + findPriority(ticket.priority_id).resolution_hours * ONE_HOUR);
}

// Which technician worked each ticket. A blank unassigned_at means they are the current technician.
const ticketAssignments = toObjects(["ticket_id", "tech_id", "assigned_hours_ago", "unassigned_hours_ago", "assignment_note"], [
  [5001, 504, 599, null, "Hardware fault, sent to Desktop Support"],
  [5002, 502, 559, 556, "First line check"],
  [5002, 503, 556, null, "Needs Office repair, escalated"],
  [5003, 506, 519, null, "Phone line problem"],
  [5004, 508, 479.8, null, "Urgent: payroll runs today"],
  [5005, 505, 449, null, "Printer hardware"],
  [5006, 510, 399, null, "Monitor check"],
  [5007, 503, 299, null, "Software install"],
  [5008, 504, 259, null, "Printer error, may need vendor"],
  [5009, 505, 199, null, "Docking problem"],
  [5010, 502, 149, null, "Mailbox permissions"],
  [5011, 504, 1.9, null, "Same technician as original ticket 5001"],
  [5012, 507, 6.9, 6, "First network check"],
  [5012, 506, 6, null, "Needs senior network skills"],
  [5013, 502, 29, null, "Headset check"],
]);
for (const row of ticketAssignments) {
  row.assigned_at = hoursAgo(row.assigned_hours_ago);
  row.unassigned_at = row.unassigned_hours_ago === null ? null : hoursAgo(row.unassigned_hours_ago);
}

// Status changes, priority changes and notes.
const ticketUpdates = toObjects(["ticket_id", "tech_id", "update_type", "old_value", "new_value", "update_text", "hours_ago"], [
  [5001, 504, "Status", "Open", "In Progress", "Started work on the laptop.", 598],
  [5001, 504, "Note", null, null, "Battery is swollen. Replaced it with a new battery.", 596],
  [5001, 504, "Status", "In Progress", "Resolved", "Laptop powers on with the new battery.", 595],
  [5001, 501, "Status", "Resolved", "Closed", "User confirmed the fix.", 576],
  [5002, 501, "Priority", "Low", "Medium", "User cannot finish month-end reports.", 558],
  [5002, 503, "Note", null, null, "Office build is two years old. Plan to update.", 550],
  [5006, 510, "Note", null, null, "Waiting for a replacement display cable.", 380],
  [5008, 504, "Note", null, null, "Opened repair case with Brother. Loan printer given.", 250],
  [5011, 501, "Priority", "High", "Critical", "A swollen battery is a safety risk.", 1.95],
  [5011, 504, "Status", "Open", "In Progress", "Laptop powered off and collected from the user.", 1.5],
  [5012, 507, "Status", "Open", "In Progress", "Checking VPN logs.", 6.5],
  [5012, 501, "Note", null, null, "Reassigned to Nadia Hussain (senior network).", 6],
  [5013, 502, "Note", null, null, "Asked the user to try another USB port.", 20],
  [5015, 501, "Status", "Open", "Cancelled", "User no longer needs the licence.", 98],
  [5010, 502, "Status", "In Progress", "Resolved", "Mailbox permission added again.", 144],
]);
ticketUpdates.forEach((row, index) => {
  row.update_id = index + 1;
  row.created_at = hoursAgo(row.hours_ago);
});

// How each fixed ticket was solved.
const resolutions = toObjects(["ticket_id", "tech_id", "resolution_code", "root_cause", "resolution_notes", "hours_ago"], [
  [5001, 504, "Replaced", "Swollen battery", "Replaced the laptop battery under warranty.", 595],
  [5002, 503, "Fixed", "Outdated Office build", "Updated Office to the latest build and repaired the install.", 530],
  [5003, 506, "Fixed", "Faulty network cable", "Replaced the patch cable between the phone and wall port.", 514],
  [5004, 508, "Fixed", "Password expired", "Reset the password and turned on self-service reset.", 479],
  [5005, 505, "Fixed", "Worn pickup roller", "Replaced the pickup roller and cleaned the paper path.", 430],
  [5006, 510, "Replaced", "Faulty display cable", "Replaced the DisplayPort cable.", 320],
  [5007, 503, "Workaround", "Missing admin rights", "Installed the app through the company software portal.", 290],
  [5008, 504, "Workaround", "Fuser unit failure", "Sent the printer to the vendor for repair. Gave a loan printer.", 248],
  [5009, 505, "Fixed", "Faulty display cable", "Replaced the USB-C display cable on the dock.", 197],
  [5010, 502, "Fixed", "Mailbox permission not applied", "Added the user back to the shared mailbox group.", 144],
]);
for (const row of resolutions) {
  row.resolved_at = hoursAgo(row.hours_ago);
}

// Next numbers, like our sequences.
let nextTicketId = 5016;
let nextUpdateId = 16;

// ---------- Use the copy of the Oracle data, if there is one ----------
// src/snapshot.json is made by "npm run snapshot". If it is empty, the rows above are used.
const usingSnapshot = Boolean(snapshot.tables);

if (usingSnapshot) {
  startClockAt(new Date(snapshot.taken_at));
  const t = snapshot.tables;
  replaceRows(departments, t.department);
  replaceRows(supportTeams, t.support_team);
  replaceRows(vendors, t.vendor);
  replaceRows(assetTypes, t.asset_type);
  replaceRows(categories, t.category);
  replaceRows(priorities, t.priority);
  replaceRows(statuses, t.ticket_status.map((row) => ({ ...row, step: row.sort_order }))); // Oracle calls "step" sort_order
  replaceRows(employees, t.employee);
  replaceRows(technicians, t.technician);
  replaceRows(assets, t.asset);
  replaceRows(assetAssignments, t.asset_assignment);
  replaceRows(tickets, t.ticket);
  replaceRows(ticketAssignments, t.ticket_assignment);
  replaceRows(ticketUpdates, t.ticket_update);
  replaceRows(resolutions, t.resolution);
  // New numbers start after the biggest number in the copy.
  nextTicketId = Math.max(...tickets.map((row) => row.ticket_id)) + 1;
  nextUpdateId = Math.max(...ticketUpdates.map((row) => row.update_id)) + 1;
}

// Empties a table and fills it with the copied rows.
// Text dates (fields ending in _at or _date) become real dates.
function replaceRows(table, copiedRows) {
  table.length = 0;
  for (const row of copiedRows) {
    const clean = {};
    for (const key of Object.keys(row)) {
      const value = row[key];
      const isDate = key.endsWith("_at") || key.endsWith("_date");
      clean[key] = isDate && value ? new Date(value) : value;
    }
    table.push(clean);
  }
}

// Shown in the badge at the top of the app.
export function sampleDataSource() {
  if (usingSnapshot) return { fromOracle: true, takenAt: new Date(snapshot.taken_at), user: snapshot.database_user };
  return { fromOracle: false };
}

// ---------- Find helpers ----------
// Each one finds a row by its id, like "SELECT ... WHERE id = :id".
function findEmployee(empId) { return employees.find((e) => e.emp_id === empId); }
function findTechnician(techId) { return technicians.find((t) => t.tech_id === techId); }
function findTicket(ticketId) { return tickets.find((t) => t.ticket_id === ticketId); }
function findAsset(assetId) { return assets.find((a) => a.asset_id === assetId); }
function findPriority(priorityId) { return priorities.find((p) => p.priority_id === priorityId); }
function findCategory(categoryId) { return categories.find((c) => c.category_id === categoryId); }
function findStatus(statusId) { return statuses.find((s) => s.status_id === statusId); }
function findAssetType(typeId) { return assetTypes.find((t) => t.asset_type_id === typeId); }
function findResolution(ticketId) { return resolutions.find((r) => r.ticket_id === ticketId); }
function departmentName(deptId) { return departments.find((d) => d.dept_id === deptId).dept_name; }
function teamName(teamId) { return supportTeams.find((t) => t.team_id === teamId).team_name; }
function vendorName(vendorId) { return vendors.find((v) => v.vendor_id === vendorId).vendor_name; }

// "First Last" for an employee, or null if there is no such employee.
function fullName(empId) {
  const person = findEmployee(empId);
  if (!person) return null;
  return person.first_name + " " + person.last_name;
}

// The technician working on a ticket right now (the row with no unassigned_at).
function currentAssignment(ticketId) {
  return ticketAssignments.find((a) => a.ticket_id === ticketId && !a.unassigned_at);
}

// The person holding an asset right now (the row with no returned_date).
function currentHolder(assetId) {
  return assetAssignments.find((a) => a.asset_id === assetId && !a.returned_date);
}

// Same as our Oracle error: "ORA-20002: Ticket 5016: status cannot skip..."
function oracleError(code, message) {
  return new Error("ORA-" + code + ": " + message);
}

// ---------- Same logic as fn_sla_status ----------
// Met / Breached = fixed before / after the due time. N/A = closed without a fix.
// Overdue = past the due time. At Risk = less than 25% of the allowed hours left. Otherwise On Track.
function slaStatus(ticket) {
  const resolution = findResolution(ticket.ticket_id);
  if (resolution) {
    return resolution.resolved_at <= ticket.due_at ? "Met" : "Breached";
  }
  if (findStatus(ticket.status_id).is_closed_state === "Y") {
    return "N/A";
  }
  const hoursLeft = (ticket.due_at.getTime() - now()) / ONE_HOUR;
  if (hoursLeft < 0) {
    return "Overdue";
  }
  if (hoursLeft < findPriority(ticket.priority_id).resolution_hours * 0.25) {
    return "At Risk";
  }
  return "On Track";
}

// How many ticket records a technician has: assignments, updates and fixes.
// Same as the private function tech_history in pkg_staff (script 07).
function techHistory(techId) {
  return ticketAssignments.filter((a) => a.tech_id === techId).length
    + ticketUpdates.filter((u) => u.tech_id === techId).length
    + resolutions.filter((r) => r.tech_id === techId).length;
}

// The checks that pkg_asset_admin.add_asset and update_asset share (script 09: R27 and R28).
// Returns the cleaned-up fields to save. assetId is null for a new device.
function checkDevice(assetId, device) {
  const tag = String(device.asset_tag || "").trim().toUpperCase();
  const serial = String(device.serial_no || "").trim();
  if (!tag || !serial) throw oracleError(20411, "Asset tag and serial number are required.");
  if (assets.some((a) => a.asset_id !== assetId && String(a.asset_tag).toUpperCase() === tag)) {
    throw oracleError(20412, "Asset tag " + tag + " is already used by another device.");
  }
  if (assets.some((a) => a.asset_id !== assetId && String(a.serial_no || "").toUpperCase() === serial.toUpperCase())) {
    throw oracleError(20412, "Serial number " + serial + " is already used by another device.");
  }
  const type = assetTypes.find((t) => t.type_name === device.type_name);
  const vendor = vendors.find((v) => v.vendor_name === device.vendor_name);
  if (!type || !vendor) throw oracleError(20413, 'Device type "' + device.type_name + '" or vendor "' + device.vendor_name + '" not found.');
  const cost = device.purchase_cost === "" || device.purchase_cost == null ? null : Number(device.purchase_cost);
  if (cost !== null && cost < 0) throw oracleError(20414, "Purchase cost cannot be negative.");
  const bought = device.purchase_date ? dateOf(device.purchase_date) : null;
  const warranty = device.warranty_end_date ? dateOf(device.warranty_end_date) : null;
  if (bought && warranty && warranty < bought) throw oracleError(20414, "Warranty cannot end before the purchase date.");
  return {
    asset_type_id: type.asset_type_id, vendor_id: vendor.vendor_id, asset_tag: tag, serial_no: serial,
    model: device.model || null, purchase_date: bought, purchase_cost: cost, warranty_end_date: warranty,
  };
}

// ---------- Same logic as fn_tech_open_tickets ----------
// How many Open or In Progress tickets a technician has right now.
function openTicketCount(techId) {
  let count = 0;
  for (const assignment of ticketAssignments) {
    if (assignment.tech_id !== techId || assignment.unassigned_at) continue;
    const status = findStatus(findTicket(assignment.ticket_id).status_id).status_name;
    if (status === "Open" || status === "In Progress") count = count + 1;
  }
  return count;
}

// Adds one row to TICKET_UPDATE (the ticket's history).
function addUpdate(ticketId, techId, updateType, oldValue, newValue, text) {
  ticketUpdates.push({
    update_id: nextUpdateId,
    ticket_id: ticketId,
    tech_id: techId,
    update_type: updateType,
    old_value: oldValue,
    new_value: newValue,
    update_text: text,
    created_at: nowDate(),
  });
  nextUpdateId = nextUpdateId + 1;
}

// The "database" the screens use in sample mode. api.js calls these when Oracle is not there.
export const sampleDatabase = {
  // ---------- Views (same columns as Oracle) ----------

  // Same as vw_ticket_details, plus a few columns from TICKET and RESOLUTION.
  ticketDetails() {
    const rows = tickets.map((ticket) => {
      const assignment = currentAssignment(ticket.ticket_id);
      const technician = assignment ? findTechnician(assignment.tech_id) : null;
      const resolution = findResolution(ticket.ticket_id);
      const asset = ticket.asset_id ? findAsset(ticket.asset_id) : null;
      const requester = findEmployee(ticket.requester_emp_id);

      return {
        ticket_id: ticket.ticket_id,
        title: ticket.title,
        description: ticket.description,
        channel: ticket.channel,
        category_name: findCategory(ticket.category_id).category_name,
        priority_name: findPriority(ticket.priority_id).priority_name,
        status_name: findStatus(ticket.status_id).status_name,
        requester: fullName(ticket.requester_emp_id),
        requester_emp_id: ticket.requester_emp_id,
        dept_name: departmentName(requester.dept_id),
        asset_id: ticket.asset_id,
        asset_tag: asset ? asset.asset_tag : null,
        asset_type: asset ? findAssetType(asset.asset_type_id).type_name : null,
        tech_id: technician ? technician.tech_id : null,
        technician: technician ? fullName(technician.emp_id) : null,
        original_ticket_id: ticket.original_ticket_id,
        created_at: ticket.created_at,
        due_at: ticket.due_at,
        closed_at: ticket.closed_at,
        resolved_at: resolution ? resolution.resolved_at : null,
        resolution_code: resolution ? resolution.resolution_code : null,
        root_cause: resolution ? resolution.root_cause : null,
        resolution_notes: resolution ? resolution.resolution_notes : null,
        sla_status: slaStatus(ticket),
      };
    });
    rows.sort((a, b) => b.ticket_id - a.ticket_id); // newest first
    return rows;
  },

  // Rows from TICKET_UPDATE for one ticket, oldest first.
  ticketUpdates(ticketId) {
    const rows = ticketUpdates.filter((u) => u.ticket_id === ticketId);
    rows.sort((a, b) => a.created_at - b.created_at);
    return rows.map((u) => {
      const technician = u.tech_id ? findTechnician(u.tech_id) : null;
      return { ...u, author: technician ? fullName(technician.emp_id) : null };
    });
  },

  // Same as vw_technician_workload.
  technicianWorkload() {
    return technicians.map((tech) => {
      const open = openTicketCount(tech.tech_id);
      return {
        tech_id: tech.tech_id,
        technician: fullName(tech.emp_id),
        team_name: teamName(tech.team_id),
        tech_level: tech.tech_level,
        is_available: tech.is_available,
        max_open_tickets: tech.max_open_tickets,
        open_tickets: open,
        resolved_tickets: resolutions.filter((r) => r.tech_id === tech.tech_id).length,
        load_pct: Math.round((open / tech.max_open_tickets) * 100),
      };
    });
  },

  // Same as vw_sla_compliance.
  slaCompliance() {
    return priorities.map((priority) => {
      const fixed = tickets.filter((t) => t.priority_id === priority.priority_id && findResolution(t.ticket_id));
      let met = 0;
      let totalHours = 0;
      for (const ticket of fixed) {
        const resolution = findResolution(ticket.ticket_id);
        if (resolution.resolved_at <= ticket.due_at) met = met + 1;
        totalHours = totalHours + (resolution.resolved_at - ticket.created_at) / ONE_HOUR;
      }
      const hasFixes = fixed.length > 0;
      return {
        priority_name: priority.priority_name,
        target_hours: priority.resolution_hours,
        resolved_tickets: fixed.length,
        met_sla: met,
        sla_met_pct: hasFixes ? Math.round((1000 * met) / fixed.length) / 10 : null,
        avg_hours_to_resolve: hasFixes ? Math.round((totalHours / fixed.length) * 10) / 10 : null,
      };
    });
  },

  // Same as vw_recurring_issues: root causes seen more than once.
  recurringIssues() {
    const groups = {};
    for (const resolution of resolutions) {
      if (!resolution.root_cause) continue;
      const category = findCategory(findTicket(resolution.ticket_id).category_id).category_name;
      const key = category + " | " + resolution.root_cause;
      if (!groups[key]) {
        groups[key] = { category_name: category, root_cause: resolution.root_cause, times_seen: 0, last_seen: null };
      }
      groups[key].times_seen = groups[key].times_seen + 1;
      if (!groups[key].last_seen || resolution.resolved_at > groups[key].last_seen) {
        groups[key].last_seen = resolution.resolved_at;
      }
    }
    return Object.values(groups).filter((group) => group.times_seen > 1);
  },

  // Every asset with its type, vendor, current holder and warranty days left.
  assets() {
    const today = new Date(nowDate().toDateString());
    return assets.map((asset) => {
      const holder = currentHolder(asset.asset_id);
      const type = findAssetType(asset.asset_type_id);
      return {
        asset_id: asset.asset_id,
        asset_tag: asset.asset_tag,
        serial_no: asset.serial_no || "",
        model: asset.model,
        type_name: type.type_name,
        vendor_name: vendorName(asset.vendor_id),
        purchase_date: asset.purchase_date,
        purchase_cost: asset.purchase_cost,
        warranty_end_date: asset.warranty_end_date,
        asset_status: asset.asset_status,
        expected_life_months: type.expected_life_months,
        holder_emp_id: holder ? holder.emp_id : null,
        holder: holder ? fullName(holder.emp_id) : null,
        warranty_days_left: asset.warranty_end_date ? Math.round((asset.warranty_end_date - today) / ONE_DAY) : null, // pkg_asset.warranty_days_left
        ticket_count: tickets.filter((t) => t.asset_id === asset.asset_id).length,
      };
    });
  },

  // Same as vw_asset_history for one asset tag, oldest first.
  assetHistory(assetTag) {
    const asset = assets.find((a) => a.asset_tag === assetTag);
    const rows = assetAssignments.filter((row) => row.asset_id === asset.asset_id);
    rows.sort((a, b) => a.assigned_date - b.assigned_date);
    return rows.map((row) => ({
      asset_tag: assetTag,
      holder: fullName(row.emp_id),
      assigned_date: row.assigned_date,
      returned_date: row.returned_date,
      condition_notes: row.condition_notes,
    }));
  },

  // Lists used by the drop-downs.
  lookups() {
    return {
      categories: categories.map((c) => c.category_name),
      priorities: priorities.map((p) => ({ priority_name: p.priority_name, resolution_hours: p.resolution_hours })),
      employees: employees.map((e) => ({
        emp_id: e.emp_id,
        name: e.first_name + " " + e.last_name,
        first_name: e.first_name,
        last_name: e.last_name,
        email: e.email || (e.first_name + "." + e.last_name).toLowerCase() + "@starscorp.ca",
        dept_name: departmentName(e.dept_id),
        job_title: e.job_title,
        is_active: e.is_active,
      })),
      technicians: technicians.map((t) => ({
        tech_id: t.tech_id,
        emp_id: t.emp_id,
        name: fullName(t.emp_id),
        team_name: teamName(t.team_id),
        tech_level: t.tech_level,
        is_available: t.is_available,
      })),
      departments: departments.map((d) => d.dept_name).sort(),
      teams: supportTeams.map((t) => t.team_name),
      assetTypes: assetTypes.map((t) => t.type_name).sort(),
      vendors: vendors.map((v) => v.vendor_name).sort(),
    };
  },

  // pkg_staff.add_person (script 07): same rules as the package
  // Errors: ORA-20401 (name missing), 20402 (bad role), 02290 (CK_EMP_EMAIL: bad email),
  //         20403 (email used), 20404 (department or team not found), 20405 (support staff not in IT).
  addPerson(person) {
    const email = String(person.email || "").trim().toLowerCase();
    const first = String(person.first_name || "").trim();
    const last = String(person.last_name || "").trim();
    if (!first || !last) throw oracleError(20401, "First name and last name are required.");
    if (!["Employee", "Technician", "Manager"].includes(person.role)) throw oracleError(20402, "Role must be Employee, Technician or Manager.");
    if (!/.+@.+\..+/.test(email)) throw oracleError(2290, "check constraint (CK_EMP_EMAIL) violated");
    if (employees.some((e) => String(e.email || "").toLowerCase() === email)) throw oracleError(20403, "Email " + email + " is already used by another employee.");
    const dept = departments.find((d) => d.dept_name === person.dept_name);
    if (!dept) throw oracleError(20404, 'Department "' + person.dept_name + '" not found.');
    if (person.role !== "Employee" && person.dept_name !== "Information Technology") {
      throw oracleError(20405, "Technicians and managers must be in Information Technology, not " + person.dept_name + ".");
    }
    let team = null;
    if (person.role !== "Employee") {
      team = supportTeams.find((t) => t.team_name === person.team_name);
      if (!team) throw oracleError(20404, 'Support team "' + person.team_name + '" not found.');
    }
    const empId = Math.max(...employees.map((e) => e.emp_id)) + 1;
    employees.push({ emp_id: empId, dept_id: dept.dept_id, first_name: first, last_name: last, email: email,
      job_title: person.job_title || null, is_active: "Y" });
    if (team) {
      // Ticket limit by level: Manager 20, Junior 10, everyone else 15.
      const level = person.role === "Manager" ? "Manager" : person.tech_level || "Junior";
      technicians.push({ tech_id: Math.max(...technicians.map((t) => t.tech_id)) + 1, emp_id: empId, team_id: team.team_id,
        tech_level: level, max_open_tickets: level === "Manager" ? 20 : level === "Junior" ? 10 : 15, is_available: "Y" });
    }
    return empId;
  },

  // pkg_staff.set_active (script 07)
  // Errors: ORA-20404 (employee not found), 20406 (technician still has active tickets).
  // (Oracle also gives ORA-20402 if active is not Y or N. The app only ever sends Y or N.)
  setActive(empId, active) {
    const person = findEmployee(empId);
    if (!person) throw oracleError(20404, "Employee " + empId + " not found.");
    const tech = technicians.find((t) => t.emp_id === empId);
    if (active === "N" && tech) {
      // Same as the package: any ticket not in a closed state (is_closed_state = 'N'), so Resolved counts too.
      const busy = ticketAssignments.filter((a) => a.tech_id === tech.tech_id && !a.unassigned_at &&
        findStatus(findTicket(a.ticket_id).status_id).is_closed_state === "N").length;
      if (busy > 0) throw oracleError(20406, "Employee " + empId + " is the technician on " + busy + " active ticket(s). Reassign them first.");
    }
    if (tech) tech.is_available = active;
    person.is_active = active;
  },

  // pkg_staff.update_person (script 07)
  // Errors: ORA-20401..20405 (same as add_person), 20407 (technician with history back to Employee),
  //         20409 (inactive person cannot get a support role).
  updatePerson(empId, person) {
    const existing = findEmployee(empId);
    if (!existing) throw oracleError(20404, "Employee " + empId + " not found.");
    const email = String(person.email || "").trim().toLowerCase();
    const first = String(person.first_name || "").trim();
    const last = String(person.last_name || "").trim();
    if (!first || !last) throw oracleError(20401, "First name and last name are required.");
    if (!["Employee", "Technician", "Manager"].includes(person.role)) throw oracleError(20402, "Role must be Employee, Technician or Manager.");
    if (employees.some((e) => e.emp_id !== empId && String(e.email || "").toLowerCase() === email)) {
      throw oracleError(20403, "Email " + email + " is already used by another employee.");
    }
    const dept = departments.find((d) => d.dept_name === person.dept_name);
    if (!dept) throw oracleError(20404, 'Department "' + person.dept_name + '" not found.');
    const isSupport = person.role !== "Employee";
    if (isSupport && person.dept_name !== "Information Technology") {
      throw oracleError(20405, "Technicians and managers must be in Information Technology, not " + person.dept_name + ".");
    }
    if (isSupport && existing.is_active === "N") {
      throw oracleError(20409, "Employee " + empId + " is inactive. Make them active before giving them a support role.");
    }
    const tech = technicians.find((t) => t.emp_id === empId);
    let team = null;
    if (isSupport) {
      team = supportTeams.find((t) => t.team_name === person.team_name);
      if (!team) throw oracleError(20404, 'Support team "' + person.team_name + '" not found.');
    }
    if (!isSupport && tech && techHistory(tech.tech_id) > 0) {
      throw oracleError(20407, "Employee " + empId + " has ticket history as a technician, so the role cannot go back to Employee. Make them inactive instead.");
    }

    // All checks passed: save, like the UPDATE statements in the package.
    Object.assign(existing, { first_name: first, last_name: last, email: email, dept_id: dept.dept_id, job_title: person.job_title || null });
    if (!isSupport && tech) {
      technicians.splice(technicians.indexOf(tech), 1);
    } else if (isSupport) {
      const level = person.role === "Manager" ? "Manager" : person.tech_level || "Junior";
      if (tech) {
        tech.team_id = team.team_id;
        tech.tech_level = level;
      } else {
        technicians.push({ tech_id: Math.max(...technicians.map((t) => t.tech_id)) + 1, emp_id: empId, team_id: team.team_id,
          tech_level: level, max_open_tickets: level === "Manager" ? 20 : level === "Junior" ? 10 : 15, is_available: "Y" });
      }
    }
  },

  // pkg_staff.delete_person (script 07)
  // Errors: ORA-20404 (not found), 20408 (the person has history: make them inactive instead).
  deletePerson(empId) {
    const person = findEmployee(empId);
    if (!person) throw oracleError(20404, "Employee " + empId + " not found.");
    const raised = tickets.filter((t) => t.requester_emp_id === empId).length;
    const loans = assetAssignments.filter((a) => a.emp_id === empId).length;
    const tech = technicians.find((t) => t.emp_id === empId);
    const work = tech ? techHistory(tech.tech_id) : 0;
    if (raised + loans + work > 0) {
      throw oracleError(20408, "Employee " + empId + " has history (" + raised + " ticket(s) raised, " + loans +
        " device loan(s), " + work + " technician record(s)). Make them inactive instead.");
    }
    if (tech) technicians.splice(technicians.indexOf(tech), 1);
    employees.splice(employees.indexOf(person), 1);
  },

  // pkg_asset_admin.add_asset (script 09). New devices start "In Stock".
  // Errors: ORA-20411 (tag or serial missing), 20412 (tag or serial already used),
  //         20413 (type or vendor not found), 20414 (bad cost or dates).
  addAsset(device) {
    const checked = checkDevice(null, device);
    const assetId = Math.max(...assets.map((a) => a.asset_id)) + 1;
    assets.push({ asset_id: assetId, ...checked, asset_status: "In Stock" });
    return assetId;
  },

  // pkg_asset_admin.update_asset (script 09)
  // Errors: same as addAsset, plus 20415 (not found) and 20416 ("Assigned" only comes from handing out).
  updateAsset(assetId, device) {
    const asset = findAsset(assetId);
    if (!asset) throw oracleError(20415, "Asset " + assetId + " not found.");
    const checked = checkDevice(assetId, device);
    if (device.asset_status === "Assigned" && asset.asset_status !== "Assigned") {
      throw oracleError(20416, "To assign asset " + assetId + ", hand it out to an employee instead.");
    }
    if (asset.asset_status === "Assigned" && device.asset_status !== "Assigned") {
      throw oracleError(20416, "Asset " + assetId + " is assigned. Return it to stock before changing its status.");
    }
    Object.assign(asset, checked, { asset_status: device.asset_status });
  },

  // pkg_asset_admin.delete_asset (script 09)
  // Errors: ORA-20415 (not found), 20417 (the device has history: set it to Retired instead).
  deleteAsset(assetId) {
    const asset = findAsset(assetId);
    if (!asset) throw oracleError(20415, "Asset " + assetId + " not found.");
    const loans = assetAssignments.filter((a) => a.asset_id === assetId).length;
    const linked = tickets.filter((t) => t.asset_id === assetId).length;
    if (loans + linked > 0) {
      throw oracleError(20417, "Asset " + assetId + " has history (" + loans + " loan(s), " + linked + " ticket(s)). Set its status to Retired instead.");
    }
    assets.splice(assets.indexOf(asset), 1);
  },

  // ---------- Changes (same rules as our triggers and packages) ----------

  // pkg_ticket.create_ticket + trigger trg_ticket_bi
  // Errors: ORA-20101 (not an active employee), 20102 (category or priority not found),
  //         20004 (retired asset, from trg_ticket_bi).
  createTicket(newTicket) {
    const person = findEmployee(newTicket.emp_id);
    if (!person || person.is_active !== "Y") {
      throw oracleError(20101, "Employee " + newTicket.emp_id + " is not an active employee.");
    }

    const category = categories.find((c) => c.category_name.toUpperCase() === String(newTicket.category).toUpperCase());
    const priority = priorities.find((p) => p.priority_name.toUpperCase() === String(newTicket.priority).toUpperCase());
    if (!category || !priority) {
      throw oracleError(20102, 'Category "' + newTicket.category + '" or priority "' + newTicket.priority + '" not found.');
    }

    // Business rule 20: a retired asset cannot be linked to a new ticket.
    if (newTicket.asset_id) {
      const asset = findAsset(newTicket.asset_id);
      if (asset && asset.asset_status === "Retired") {
        throw oracleError(20004, "Asset " + newTicket.asset_id + " is retired and cannot be linked to a new ticket.");
      }
    }

    // The trigger always starts a ticket as Open and works out the due time.
    const createdAt = nowDate();
    const ticket = {
      ticket_id: nextTicketId,
      requester_emp_id: newTicket.emp_id,
      asset_id: newTicket.asset_id || null,
      category_id: category.category_id,
      priority_id: priority.priority_id,
      status_id: 1,
      title: newTicket.title,
      description: newTicket.description,
      original_ticket_id: null,
      channel: newTicket.channel || "Portal",
      created_at: createdAt,
      closed_at: null,
      due_at: new Date(createdAt.getTime() + priority.resolution_hours * ONE_HOUR),
    };
    tickets.push(ticket);
    nextTicketId = nextTicketId + 1;
    return ticket.ticket_id;
  },

  // sp_assign_ticket
  // Errors: ORA-20010 (ticket or technician not found), 20011 (ticket closed),
  //         20012 (technician not available), 20013 (technician at their ticket limit).
  assignTicket(ticketId, techId, note) {
    const ticket = findTicket(ticketId);
    const tech = findTechnician(techId);
    if (!ticket || !tech) {
      throw oracleError(20010, "Ticket " + ticketId + " or technician " + techId + " not found.");
    }
    if (findStatus(ticket.status_id).is_closed_state === "Y") {
      throw oracleError(20011, "Ticket " + ticketId + " is already closed.");
    }
    if (tech.is_available !== "Y") {
      throw oracleError(20012, "Technician " + techId + " is not available for new tickets.");
    }
    const open = openTicketCount(techId);
    if (open >= tech.max_open_tickets) {
      throw oracleError(20013, "Technician " + techId + " already has " + open + " open tickets (limit " + tech.max_open_tickets + ").");
    }

    // Business rule 3: one current technician. End the old assignment, then add the new one.
    const current = currentAssignment(ticketId);
    if (current) current.unassigned_at = nowDate();
    ticketAssignments.push({ ticket_id: ticketId, tech_id: techId, assigned_at: nowDate(), unassigned_at: null, assignment_note: note || null });
  },

  // sp_change_status + trigger trg_ticket_bu
  // Errors: ORA-20020 (ticket or status not found, from sp_change_status), and from trg_ticket_bu:
  //         20001 (cannot cancel now), 20002 (skipped or went back a step), 20003 (no fix recorded).
  changeStatus(ticketId, newStatusName, techId, note) {
    const ticket = findTicket(ticketId);
    const newStatus = statuses.find((s) => s.status_name === newStatusName);
    if (!ticket || !newStatus) {
      throw oracleError(20020, "Ticket " + ticketId + ' or status "' + newStatusName + '" not found.');
    }
    const oldStatus = findStatus(ticket.status_id);

    // Business rule 8: one step at a time. Cancelling is only allowed before the fix.
    if (newStatus.status_name === "Cancelled") {
      if (oldStatus.status_name !== "Open" && oldStatus.status_name !== "In Progress") {
        throw oracleError(20001, "Only Open or In Progress tickets can be cancelled.");
      }
    } else if (newStatus.step !== oldStatus.step + 1) {
      throw oracleError(20002, "Ticket " + ticketId + ": status cannot skip or go back a step. Open -> In Progress -> Resolved -> Closed.");
    }

    // Business rule 9: Resolved and Closed need a recorded fix.
    const needsFix = newStatus.status_name === "Resolved" || newStatus.status_name === "Closed";
    if (needsFix && !findResolution(ticketId)) {
      throw oracleError(20003, "Ticket " + ticketId + " has no resolution. Record the fix before resolving or closing.");
    }

    ticket.status_id = newStatus.status_id;
    if (newStatus.is_closed_state === "Y") ticket.closed_at = nowDate();
    addUpdate(ticketId, techId, "Status", oldStatus.status_name, newStatus.status_name, note || null);
  },

  // pkg_ticket.change_priority (the trigger also moves the due time)
  // Errors: ORA-20103 (ticket, technician or priority not found).
  changePriority(ticketId, priorityName, techId, reason) {
    const ticket = findTicket(ticketId);
    const newPriority = priorities.find((p) => p.priority_name === priorityName);
    if (!ticket || !newPriority || !findTechnician(techId)) {
      throw oracleError(20103, "Ticket, technician or priority not found. Only technicians can change priority.");
    }
    const oldName = findPriority(ticket.priority_id).priority_name;
    ticket.priority_id = newPriority.priority_id;
    ticket.due_at = new Date(ticket.created_at.getTime() + newPriority.resolution_hours * ONE_HOUR);
    addUpdate(ticketId, techId, "Priority", oldName, newPriority.priority_name, reason || null);
  },

  // pkg_ticket.resolve_ticket
  // Errors: ORA-20104 (ticket not found), 20105 (not In Progress), 20106 (already has a fix).
  // Then it moves the ticket to Resolved, so the changeStatus rules apply too.
  resolveTicket(ticketId, techId, code, rootCause, notes) {
    const ticket = findTicket(ticketId);
    if (!ticket) {
      throw oracleError(20104, "Ticket " + ticketId + " not found.");
    }
    const status = findStatus(ticket.status_id).status_name;
    if (status !== "In Progress") {
      throw oracleError(20105, "Ticket " + ticketId + " must be In Progress to be resolved. It is " + status + ".");
    }
    if (findResolution(ticketId)) {
      throw oracleError(20106, "Ticket " + ticketId + " already has a resolution.");
    }
    resolutions.push({ ticket_id: ticketId, tech_id: techId, resolution_code: code, root_cause: rootCause, resolution_notes: notes, resolved_at: nowDate() });
    this.changeStatus(ticketId, "Resolved", techId, "Resolved: " + (notes || ""));
  },

  // pkg_ticket.close_ticket
  // No errors of its own: the changeStatus rules (ORA-20002, 20003) do the checking.
  closeTicket(ticketId, techId) {
    this.changeStatus(ticketId, "Closed", techId, "Closed after the user confirmed the fix.");
  },

  // pkg_ticket.reopen_ticket: makes a new ticket linked to the old one (business rule 13).
  // Errors: ORA-20107 (ticket not found), 20108 (only Resolved or Closed tickets can be reopened).
  reopenTicket(ticketId, reason) {
    const oldTicket = findTicket(ticketId);
    if (!oldTicket) {
      throw oracleError(20107, "Ticket " + ticketId + " not found.");
    }
    const status = findStatus(oldTicket.status_id).status_name;
    if (status !== "Resolved" && status !== "Closed") {
      throw oracleError(20108, "Only Resolved or Closed tickets can be reopened. Ticket " + ticketId + " is " + status + ".");
    }

    const newTicketId = this.createTicket({
      emp_id: oldTicket.requester_emp_id,
      category: findCategory(oldTicket.category_id).category_name,
      priority: findPriority(oldTicket.priority_id).priority_name,
      title: ("Reopened: " + oldTicket.title).slice(0, 150),
      description: reason,
      channel: oldTicket.channel,
      asset_id: oldTicket.asset_id,
    });
    findTicket(newTicketId).original_ticket_id = ticketId;

    // Give it to the same technician if we can.
    const oldAssignment = currentAssignment(ticketId);
    if (oldAssignment) {
      try {
        this.assignTicket(newTicketId, oldAssignment.tech_id, "Reopened. Same technician as ticket " + ticketId);
      } catch (error) {
        // That technician is not available. Leave the new ticket unassigned.
      }
    }
    return newTicketId;
  },

  // pkg_asset.assign_asset + trigger trg_asset_assignment_biu
  // Errors: ORA-20201 (employee not found), 20202 (employee inactive), and from the trigger:
  //         20009 (asset not found), 20005 (retired), 20006 (in repair), 20007 (already assigned).
  assignAsset(assetId, employeeId, notes) {
    const person = findEmployee(employeeId);
    const asset = findAsset(assetId);
    if (!person) throw oracleError(20201, "Employee " + employeeId + " not found.");
    if (person.is_active !== "Y") throw oracleError(20202, "Employee " + employeeId + " is inactive and cannot receive assets.");
    if (!asset) throw oracleError(20009, "Asset " + assetId + " not found.");
    if (asset.asset_status === "Retired") throw oracleError(20005, "Asset " + assetId + " is retired and cannot be assigned.");
    if (asset.asset_status === "In Repair") throw oracleError(20006, "Asset " + assetId + " is in repair.");
    if (asset.asset_status === "Assigned") throw oracleError(20007, "Asset " + assetId + " is already assigned. Return it first.");

    assetAssignments.push({ asset_id: assetId, emp_id: employeeId, assigned_date: nowDate(), returned_date: null, condition_notes: notes || null });
    asset.asset_status = "Assigned"; // the trigger does this in Oracle
  },

  // pkg_asset.return_asset
  // Errors: ORA-20204 (asset is not assigned to anyone).
  returnAsset(assetId, notes) {
    const holder = currentHolder(assetId);
    if (!holder) {
      throw oracleError(20204, "Asset " + assetId + " is not assigned to anyone.");
    }
    holder.returned_date = nowDate();
    if (notes) holder.condition_notes = notes;
    findAsset(assetId).asset_status = "In Stock"; // the trigger does this in Oracle
  },

  // ---------- Backups (script 10: pkg_backup) ----------
  // In the copy there is no Data Pump, so a "backup" is a pretend file whose size is the size of the data.
  // The rules (R31 to R35) are the same as in Oracle.

  // The history, the schedule, and when the pretend scheduler job runs next.
  backups() {
    const history = backupLog.slice().reverse().map(({ savedTables, ...row }) => ({
      ...row,
      requested_by_name: technicianName(row.requested_by) || "Scheduler",
      seconds_taken: row.finished_at ? Math.round((row.finished_at - row.started_at) / 1000) : null,
    }));
    const job = backupSettings.frequency === "Off" ? null : { state: "SCHEDULED", next_run_at: nextBackupRun() };
    return { history, settings: { ...backupSettings }, job };
  },

  // pkg_backup.run_backup: takes about 3 seconds here.
  // Errors: ORA-20501 (a backup is already running).
  async runBackup(techId) {
    const row = startBackup("Manual", techId);
    await new Promise((resolve) => setTimeout(resolve, 3000));
    finishBackup(row);
    return row.backup_id;
  },

  // pkg_backup.set_schedule
  // Errors: ORA-20502 (keep 1 to 30), ORA-20503 (bad schedule).
  saveBackupSchedule(settings) {
    const keep = Number(settings.keep_count);
    const hour = Number(settings.run_hour);
    const day = settings.frequency === "Weekly" ? String(settings.run_day || "").toUpperCase() : null;
    if (!(keep >= 1 && keep <= 30)) throw oracleError(20502, "Keep between 1 and 30 backups.");
    if (!["Off", "Daily", "Weekly"].includes(settings.frequency) || !(hour >= 0 && hour <= 23)) {
      throw oracleError(20503, "A schedule is Off, Daily or Weekly, at an hour from 0 to 23.");
    }
    if (settings.frequency === "Weekly" && !WEEK_DAYS.includes(day)) {
      throw oracleError(20503, "A weekly backup needs a day, for example SUN.");
    }
    Object.assign(backupSettings, { frequency: settings.frequency, run_day: day, run_hour: hour, keep_count: keep,
      time_zone: settings.time_zone || "UTC" });
    removeOldBackups();
  },

  // pkg_backup.restore_backup: puts every table back as it was in that backup. Takes about 3 seconds here.
  // Errors: ORA-20506 (not a Done backup), ORA-20501 (something is already running).
  async restoreBackup(backupId, techId) {
    const source = backupLog.find((row) => row.backup_id === backupId);
    if (!source) throw oracleError(20506, "Backup " + backupId + " not found.");
    if (source.backup_type === "Restore") throw oracleError(20506, "Row " + backupId + " is a restore, not a backup. Choose a backup to restore.");
    if (source.status !== "Done") {
      throw oracleError(20506, "Backup " + backupId + " cannot be restored: its status is " + source.status + ". Only a Done backup still has its file.");
    }
    const row = startBackup("Restore", techId);
    row.restored_from = backupId;
    row.file_name = source.file_name;
    row.row_summary = "Before: " + countSummary();
    await new Promise((resolve) => setTimeout(resolve, 3000));
    for (const [name, table] of Object.entries(backupTables())) {
      table.splice(0, table.length, ...structuredClone(source.savedTables[name]));
    }
    row.finished_at = nowDate();
    row.status = "Done";
    row.message = "Restored backup #" + backupId + ". After: " + countSummary();
    return row.backup_id;
  },

  // pkg_backup.run_job_now: the "scheduler" starts a backup in the background.
  // Errors: ORA-20504 (no schedule yet).
  runBackupJob() {
    if (backupSettings.frequency === "Off") {
      throw oracleError(20504, "There is no schedule yet. Choose Daily or Weekly and save it first.");
    }
    const row = startBackup("Scheduled", null);
    setTimeout(() => finishBackup(row), 4000);
  },
};

// ---------- Backup helpers for the copy ----------
const WEEK_DAYS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
const backupSettings = { frequency: "Off", run_day: null, run_hour: 2, time_zone: "UTC", keep_count: 7 };
const backupLog = [];

// The technician's full name, for "who asked for this backup".
function technicianName(techId) {
  const tech = technicians.find((t) => t.tech_id === techId);
  const person = tech && findEmployee(tech.emp_id);
  return person ? person.first_name + " " + person.last_name : null;
}

// Every table a backup holds (the copy's version of the STARS schema).
function backupTables() {
  return { departments, supportTeams, vendors, assetTypes, categories, priorities, statuses, employees,
    technicians, assets, assetAssignments, tickets, ticketAssignments, ticketUpdates, resolutions };
}

// Example: "21 employees, 11 technicians, 12 assets, 18 tickets, 11 resolutions"
function countSummary() {
  return employees.length + " employees, " + technicians.length + " technicians, " + assets.length +
    " assets, " + tickets.length + " tickets, " + resolutions.length + " resolutions";
}

// R31 / R37 and the "Running" row, like the first half of pkg_backup.run_backup.
function startBackup(type, techId) {
  if (backupLog.some((row) => row.status === "Running")) {
    throw oracleError(20501, "A backup or restore is already running. Wait for it to finish, then try again.");
  }
  const id = backupLog.length + 1;
  const stamp = nowDate().toISOString().slice(0, 19).replace(/[-:]/g, "").replace("T", "_");
  const row = {
    backup_id: id, backup_type: type, requested_by: techId, started_at: nowDate(), finished_at: null,
    status: "Running", file_name: "stars_" + stamp + "_" + id + ".dmp", file_bytes: null,
    row_summary: countSummary(), message: null, restored_from: null,
  };
  backupLog.push(row);
  return row;
}

// The second half: mark it Done, then apply R34.
function finishBackup(row) {
  row.savedTables = structuredClone(backupTables()); // the pretend .dmp file
  row.file_bytes = JSON.stringify(row.savedTables).length * 3; // roughly what a Data Pump file of this data weighs
  row.finished_at = nowDate();
  row.status = "Done";
  row.message = "Data Pump export completed (pretend, in the copy)";
  removeOldBackups();
}

// R34: only the newest keep_count backups keep their file.
function removeOldBackups() {
  const done = backupLog.filter((row) => row.status === "Done" && row.backup_type !== "Restore").reverse();
  done.slice(backupSettings.keep_count).forEach((row) => {
    row.status = "Removed";
    row.savedTables = null; // the file is deleted
    row.message = "File deleted: the keep count is " + backupSettings.keep_count;
  });
}

// The next time the schedule will run, in this browser's time.
function nextBackupRun() {
  const next = new Date(nowDate());
  next.setMinutes(0, 0, 0);
  next.setHours(backupSettings.run_hour);
  while (next <= nowDate() ||
    (backupSettings.frequency === "Weekly" && WEEK_DAYS[next.getDay()] !== backupSettings.run_day)) {
    next.setDate(next.getDate() + 1);
  }
  return next;
}
