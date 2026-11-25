// The panel that slides in from the right when you open a ticket.
// Everyone sees the ticket details and history.
// The buttons underneath change with the role:
//   Employee   -> reopen a fixed ticket
//   Technician -> take it, start work, record the fix, close it, change status
//   Manager    -> assign a technician
//   Technician and Manager -> change priority
import React, { useEffect, useState } from "react";
import { api } from "../api.js";
import { StatusBadge, SlaBadge, PriorityText, DataTag } from "./Shared.jsx";
import { formatDateTime, describeDueTime } from "../helpers.js";

const MANAGER_TECH_ID = 501; // fallback only: the signed-in manager's own tech_id is used first

// The side panel for one ticket. It shows the details, then the action boxes the role is allowed to use.
export default function TicketPanel({ ticket, role, technicianId, data, runAction, onClose }) {
  // Close the panel when the user presses Escape.
  useEffect(() => {
    function closeOnEscape(event) {
      if (event.key === "Escape") onClose();
    }
    window.addEventListener("keydown", closeOnEscape);
    return () => window.removeEventListener("keydown", closeOnEscape);
  }, []);

  // A ticket that is Closed or Cancelled cannot be worked on any more.
  const isFinished = ticket.status_name === "Closed" || ticket.status_name === "Cancelled";
  const canBeReopened = ticket.status_name === "Resolved" || ticket.status_name === "Closed";
  const isTechnician = role === "Technician";
  const isManager = role === "Manager";
  const isEmployee = role === "Employee";

  return (
    <div className="panel-background" onClick={onClose}>
      <aside
        className="drawer"
        role="dialog"
        aria-label={"Ticket " + ticket.ticket_id}
        onClick={(event) => event.stopPropagation()}
      >
        <TicketHeader ticket={ticket} onClose={onClose} />
        <TicketFacts ticket={ticket} />

        {isTechnician && !isFinished && (
          <TechnicianActions ticket={ticket} technicianId={technicianId} runAction={runAction} />
        )}

        {(isTechnician || isManager) && !isFinished && (
          <ChangePriority
            ticket={ticket}
            technicianId={technicianId || MANAGER_TECH_ID}
            priorities={data.lookups.priorities}
            runAction={runAction}
          />
        )}

        {isManager && !isFinished && (
          <AssignTechnician ticket={ticket} data={data} runAction={runAction} />
        )}

        {isEmployee && canBeReopened && (
          <ReopenTicket ticket={ticket} runAction={runAction} />
        )}

        <TicketHistory ticket={ticket} />
        <DataTag visible={isManager}>vw_ticket_details, ticket_update</DataTag>
      </aside>
    </div>
  );
}

// Top of the panel: ticket number, title, status, priority and SLA, and the close button.
function TicketHeader({ ticket, onClose }) {
  return (
    <div className="drawer-header">
      <div>
        <p className="muted">
          Ticket {ticket.ticket_id}
          {ticket.original_ticket_id && " · reopened from " + ticket.original_ticket_id}
        </p>
        <h2>{ticket.title}</h2>
        <div className="row gap6">
          <StatusBadge status={ticket.status_name} />
          <PriorityText priority={ticket.priority_name} />
          <SlaBadge sla={ticket.sla_status} />
        </div>
      </div>
      <button className="close-button" onClick={onClose} aria-label="Close panel">×</button>
    </div>
  );
}

// The description, the key facts, and the fix (if one was recorded in RESOLUTION).
function TicketFacts({ ticket }) {
  return (
    <>
      <p className="description">{ticket.description}</p>
      <dl className="facts">
        <div><dt>Raised by</dt><dd>{ticket.requester} <span className="muted">({ticket.dept_name})</span></dd></div>
        <div><dt>Technician</dt><dd>{ticket.technician || <span className="muted">Not assigned</span>}</dd></div>
        <div><dt>Category</dt><dd>{ticket.category_name}</dd></div>
        <div><dt>Device</dt><dd>{ticket.asset_tag || <span className="muted">None</span>}</dd></div>
        <div><dt>Raised</dt><dd>{formatDateTime(ticket.created_at)} via {ticket.channel}</dd></div>
        <div><dt>Fix due</dt><dd>{formatDateTime(ticket.due_at)} <span className="muted">{describeDueTime(ticket)}</span></dd></div>
      </dl>
      {ticket.resolution_notes && (
        <div className="fix-box">
          <b>Fix: {ticket.resolution_code}</b>
          {ticket.root_cause && <span> · cause: {ticket.root_cause}</span>}
          <p>{ticket.resolution_notes}</p>
        </div>
      )}
    </>
  );
}

// ---------- Technician ----------
// The technician's buttons. Which ones show depends on the status and on whether the ticket is theirs.
// Take = sp_assign_ticket, Start work = sp_change_status, Close = pkg_ticket.close_ticket.
function TechnicianActions({ ticket, technicianId, runAction }) {
  const isMine = ticket.tech_id === technicianId;
  const id = ticket.ticket_id;

  function takeTicket() {
    runAction(() => api.assignTicket(id, technicianId, "Taken from the queue"), () => "Ticket " + id + " is now yours.");
  }
  function startWork() {
    runAction(() => api.changeStatus(id, "In Progress", technicianId, "Started work."), () => "Work started on " + id + ".");
  }
  function closeTicket() {
    runAction(() => api.closeTicket(id, technicianId), () => "Ticket " + id + " closed.");
  }

  return (
    <div className="actions">
      {!isMine && <button className="button dark" onClick={takeTicket}>Take this ticket</button>}
      {isMine && ticket.status_name === "Open" && <button className="button dark" onClick={startWork}>Start work</button>}
      {isMine && ticket.status_name === "Resolved" && <button className="button dark" onClick={closeTicket}>Close ticket</button>}
      {isMine && ticket.status_name === "In Progress" && (
        <RecordFix ticket={ticket} technicianId={technicianId} runAction={runAction} />
      )}
      <MoveStatus ticket={ticket} technicianId={technicianId} runAction={runAction} />
    </div>
  );
}

// Form to record how the ticket was fixed (calls pkg_ticket.resolve_ticket).
function RecordFix({ ticket, technicianId, runAction }) {
  const [whatWasDone, setWhatWasDone] = useState("Fixed");
  const [rootCause, setRootCause] = useState("");
  const [notes, setNotes] = useState("");

  function saveFix(event) {
    event.preventDefault();
    const fix = { tech_id: technicianId, code: whatWasDone, root_cause: rootCause, notes: notes };
    runAction(
      () => api.resolveTicket(ticket.ticket_id, fix),
      () => "Fix recorded. Ticket " + ticket.ticket_id + " is resolved."
    );
  }

  return (
    <form className="box" onSubmit={saveFix}>
      <h3>Record the fix</h3>
      <div className="two-columns">
        <label>
          What was done
          <select value={whatWasDone} onChange={(event) => setWhatWasDone(event.target.value)}>
            <option>Fixed</option>
            <option>Replaced</option>
            <option>Workaround</option>
            <option>User Training</option>
            <option>No Fault Found</option>
          </select>
        </label>
        <label>
          Root cause
          <input value={rootCause} onChange={(event) => setRootCause(event.target.value)} placeholder="For example: Faulty display cable" />
        </label>
      </div>
      <label>
        Notes for the user
        <textarea rows="2" required value={notes} onChange={(event) => setNotes(event.target.value)} />
      </label>
      <button className="button dark">Mark resolved</button>
    </form>
  );
}

// Lets the technician try any status (calls sp_change_status).
// The database decides if the step is allowed: trigger trg_ticket_bu gives ORA-20001, 20002 or 20003 if not.
function MoveStatus({ ticket, technicianId, runAction }) {
  const [newStatus, setNewStatus] = useState("In Progress");

  function changeStatus() {
    runAction(
      () => api.changeStatus(ticket.ticket_id, newStatus, technicianId, "Status changed in the app."),
      () => "Ticket " + ticket.ticket_id + " moved to " + newStatus + "."
    );
  }

  return (
    <div className="box">
      <h3>Move status</h3>
      <p className="muted small">The database only allows one step at a time: Open, In Progress, Resolved, Closed.</p>
      <div className="row gap8">
        <select value={newStatus} onChange={(event) => setNewStatus(event.target.value)} aria-label="New status">
          <option>Open</option>
          <option>In Progress</option>
          <option>Resolved</option>
          <option>Closed</option>
          <option>Cancelled</option>
        </select>
        <button className="button" onClick={changeStatus}>Change status</button>
      </div>
    </div>
  );
}

// ---------- Technician and Manager ----------
// Pick a new priority and a reason (calls pkg_ticket.change_priority).
function ChangePriority({ ticket, technicianId, priorities, runAction }) {
  const [priority, setPriority] = useState(ticket.priority_name);
  const [reason, setReason] = useState("");

  function savePriority() {
    runAction(
      () => api.changePriority(ticket.ticket_id, priority, technicianId, reason || "Priority changed in the app."),
      () => "Priority is now " + priority + "."
    );
  }

  return (
    <div className="box">
      <h3>Change priority</h3>
      <p className="muted small">A new priority moves the fix-due time.</p>
      <div className="row gap8 wrap">
        <select value={priority} onChange={(event) => setPriority(event.target.value)} aria-label="Priority">
          {priorities.map((p) => <option key={p.priority_name}>{p.priority_name}</option>)}
        </select>
        <input value={reason} onChange={(event) => setReason(event.target.value)} placeholder="Reason" aria-label="Reason" />
        <button className="button" onClick={savePriority}>Save</button>
      </div>
    </div>
  );
}

// ---------- Manager ----------
// Pick a technician and assign the ticket (calls sp_assign_ticket).
// The list shows how busy each one is, from vw_technician_workload.
function AssignTechnician({ ticket, data, runAction }) {
  const [chosenTechId, setChosenTechId] = useState("");

  // How many open tickets each technician has right now.
  function openTicketsFor(techId) {
    const row = data.workload.find((w) => w.tech_id === techId);
    return row ? row.open_tickets : 0;
  }

  function assign() {
    runAction(
      () => api.assignTicket(ticket.ticket_id, Number(chosenTechId), "Assigned by the manager"),
      () => "Ticket " + ticket.ticket_id + " assigned."
    );
  }

  return (
    <div className="box">
      <h3>Assign to a technician</h3>
      <div className="row gap8 wrap">
        <select value={chosenTechId} onChange={(event) => setChosenTechId(event.target.value)} aria-label="Technician">
          <option value="">Choose a technician</option>
          {data.lookups.technicians.map((tech) => {
            let extra = " · on leave";
            if (tech.is_available === "Y") {
              extra = " · " + openTicketsFor(tech.tech_id) + " open";
            }
            return (
              <option key={tech.tech_id} value={tech.tech_id}>
                {tech.name} · {tech.team_name}{extra}
              </option>
            );
          })}
        </select>
        <button className="button dark" disabled={!chosenTechId} onClick={assign}>Assign</button>
      </div>
    </div>
  );
}

// ---------- Employee ----------
// "Still not working?" form (calls pkg_ticket.reopen_ticket, which makes a new linked ticket).
function ReopenTicket({ ticket, runAction }) {
  const [whatHappened, setWhatHappened] = useState("");

  function reopen(event) {
    event.preventDefault();
    runAction(
      () => api.reopenTicket(ticket.ticket_id, whatHappened),
      (newTicketId) => "Reopened as ticket " + newTicketId + ". The same technician will look at it."
    );
  }

  return (
    <form className="box" onSubmit={reopen}>
      <h3>Still not working?</h3>
      <label>
        Tell us what happened
        <textarea rows="2" required value={whatHappened} onChange={(event) => setWhatHappened(event.target.value)} />
      </label>
      <button className="button dark">Reopen ticket</button>
    </form>
  );
}

// ---------- Everyone ----------
// The list of status changes and notes, oldest first (from TICKET_UPDATE).
function TicketHistory({ ticket }) {
  const [history, setHistory] = useState([]);

  useEffect(() => {
    api.updates(ticket.ticket_id)
      .then((rows) => setHistory(rows))
      .catch(() => setHistory([]));
  }, [ticket]);

  // Example: "Status: Open → In Progress"
  function describeUpdate(update) {
    if (update.update_type === "Note") return "Note";
    return update.update_type + ": " + update.old_value + " → " + update.new_value;
  }

  return (
    <>
      <h3 className="history-heading">History</h3>
      <ol className="timeline">
        <li>
          <b>Raised</b> by {ticket.requester}
          <span className="muted"> · {formatDateTime(ticket.created_at)}</span>
        </li>
        {history.map((update) => (
          <li key={update.update_id}>
            <b>{describeUpdate(update)}</b>
            {update.update_text && <p>{update.update_text}</p>}
            <span className="muted">
              {update.author && update.author + " · "}
              {formatDateTime(update.created_at)}
            </span>
          </li>
        ))}
      </ol>
    </>
  );
}
