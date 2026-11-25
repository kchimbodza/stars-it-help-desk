// Screens for an employee: Raise a ticket, My tickets, My devices.
import React, { useState } from "react";
import { api } from "../api.js";
import { Card } from "../components/Shared.jsx";
import TicketTable from "../components/TicketTable.jsx";
import { formatHours, formatDate, isActive } from "../helpers.js";

// ---------- Raise a ticket ----------
// Form to raise a new ticket (calls pkg_ticket.create_ticket).
export function RaiseTicket({ data, employeeId, runAction }) {
  const [category, setCategory] = useState("Hardware");
  const [priority, setPriority] = useState("Medium");
  const [title, setTitle] = useState("");
  const [description, setDescription] = useState("");
  const [deviceId, setDeviceId] = useState("");

  // Only show this employee's own devices. Retired devices are hidden (business rule 20).
  const myDevices = data.assets.filter(
    (asset) => asset.holder_emp_id === employeeId && asset.asset_status !== "Retired"
  );

  // Used to say "we aim to fix it within ..." after the ticket is saved.
  const chosenPriority = data.lookups.priorities.find((p) => p.priority_name === priority);

  function submitTicket(event) {
    event.preventDefault();
    const newTicket = {
      emp_id: employeeId,
      category: category,
      priority: priority,
      title: title,
      description: description,
      asset_id: deviceId ? Number(deviceId) : null,
      channel: "Portal",
    };
    runAction(
      () => api.createTicket(newTicket),
      (newTicketId) => "Ticket " + newTicketId + " raised. We aim to fix it within " + formatHours(chosenPriority.resolution_hours) + ".",
      () => { setTitle(""); setDescription(""); }
    );
  }

  return (
    <div className="grid main-and-side">
      <Card title="What's wrong?" subtitle="Tell us in your own words. We'll route it to the right team.">
        <form className="form" onSubmit={submitTicket}>
          <fieldset>
            <legend>Type of problem</legend>
            <div className="chips">
              {data.lookups.categories.map((name) => (
                <button
                  type="button"
                  key={name}
                  className={category === name ? "chip selected" : "chip"}
                  aria-pressed={category === name}
                  onClick={() => setCategory(name)}
                >
                  {name}
                </button>
              ))}
            </div>
          </fieldset>

          <label>
            Short title
            <input required maxLength="150" value={title} onChange={(event) => setTitle(event.target.value)} placeholder="For example: Printer jams on every job" />
          </label>

          <label>
            What happened?
            <textarea required rows="4" value={description} onChange={(event) => setDescription(event.target.value)} placeholder="When did it start? What have you tried?" />
          </label>

          <label>
            Which device?
            <select value={deviceId} onChange={(event) => setDeviceId(event.target.value)}>
              <option value="">No device (access, email or software)</option>
              {myDevices.map((device) => (
                <option key={device.asset_id} value={device.asset_id}>{device.model} ({device.asset_tag})</option>
              ))}
            </select>
          </label>

          <fieldset>
            <legend>How urgent is it?</legend>
            <div className="urgency">
              {data.lookups.priorities.map((p) => (
                <label key={p.priority_name} className={priority === p.priority_name ? "urgency-option selected" : "urgency-option"}>
                  <input type="radio" name="priority" value={p.priority_name} checked={priority === p.priority_name} onChange={(event) => setPriority(event.target.value)} />
                  <b>{p.priority_name}</b>
                  <span>fix within {formatHours(p.resolution_hours)}</span>
                </label>
              ))}
            </div>
          </fieldset>

          <button className="button dark big">Raise ticket</button>
        </form>
      </Card>

      <div className="stack">
        <Card title="What happens next">
          <ol className="steps">
            <li>Your ticket goes to the right team.</li>
            <li>A technician picks it up and starts work.</li>
            <li>You get a note when it's fixed.</li>
          </ol>
        </Card>
        <Card title="Your devices">
          {myDevices.length === 0 && <p className="muted">No devices on your name.</p>}
          <ul className="list">
            {myDevices.map((device) => (
              <li key={device.asset_id}>
                <b>{device.model}</b>
                <span className="muted small">{device.asset_tag} · {describeWarranty(device)}</span>
              </li>
            ))}
          </ul>
        </Card>
      </div>
    </div>
  );
}

// ---------- My tickets ----------
// The tickets this employee raised, split into open and finished (from vw_ticket_details).
export function MyTickets({ data, employeeId, onOpenTicket }) {
  const myTickets = data.tickets.filter((ticket) => ticket.requester_emp_id === employeeId);
  const openTickets = myTickets.filter((ticket) => isActive(ticket));
  const finishedTickets = myTickets.filter((ticket) => !isActive(ticket));

  return (
    <div className="stack">
      <Card title="Open tickets" subtitle={openTickets.length > 0 ? "We're working on these." : ""}>
        <TicketTable tickets={openTickets} onOpenTicket={onOpenTicket} showRaisedBy={false} emptyText="Nothing open. Raise a ticket if something isn't working." />
      </Card>
      <Card title="Finished tickets">
        <TicketTable tickets={finishedTickets} onOpenTicket={onOpenTicket} showRaisedBy={false} emptyText="No finished tickets yet." />
      </Card>
    </div>
  );
}

// ---------- My devices ----------
// One card per device this employee holds now (from ASSET and ASSET_ASSIGNMENT).
export function MyDevices({ data, employeeId }) {
  const myDevices = data.assets.filter((asset) => asset.holder_emp_id === employeeId);

  if (myDevices.length === 0) {
    return <Card title="Your devices"><p className="empty">No devices are on your name.</p></Card>;
  }

  return (
    <div className="three-cards">
      {myDevices.map((device) => (
        <Card key={device.asset_id} title={device.model} subtitle={device.type_name + " · " + device.asset_tag}>
          <dl className="facts">
            <div><dt>Warranty</dt><dd>{describeWarranty(device)}</dd></div>
            <div><dt>Tickets</dt><dd>{device.ticket_count}</dd></div>
            <div><dt>Bought</dt><dd>{formatDate(device.purchase_date)}</dd></div>
          </dl>
        </Card>
      ))}
    </div>
  );
}

// Example: "warranty 120 days left" or "out of warranty" (uses pkg_asset.warranty_days_left).
function describeWarranty(device) {
  if (device.warranty_days_left >= 0) {
    return "warranty " + device.warranty_days_left + " days left";
  }
  return "out of warranty";
}
