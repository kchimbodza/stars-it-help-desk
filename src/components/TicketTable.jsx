// A table of tickets. Click a row to open the ticket.
import React from "react";
import { StatusBadge, SlaBadge, PriorityText } from "./Shared.jsx";
import { describeDueTime } from "../helpers.js";

// Shows a list of ticket rows (from vw_ticket_details). The show... options hide columns a screen does not need.
export default function TicketTable({ tickets, onOpenTicket, showRaisedBy = true, showTechnician = true, emptyText }) {
  if (tickets.length === 0) {
    return <p className="empty">{emptyText}</p>;
  }

  return (
    <div className="table-wrap">
      <table className="table">
        <thead>
          <tr>
            <th>Ticket</th>
            <th>Problem</th>
            {showRaisedBy && <th>Raised by</th>}
            <th>Priority</th>
            <th>Status</th>
            {showTechnician && <th>Technician</th>}
            <th>Fix due</th>
          </tr>
        </thead>
        <tbody>
          {tickets.map((ticket) => (
            <tr
              key={ticket.ticket_id}
              tabIndex="0"
              onClick={() => onOpenTicket(ticket)}
              onKeyDown={(event) => { if (event.key === "Enter") onOpenTicket(ticket); }}
            >
              <td className="number">{ticket.ticket_id}</td>
              <td>
                <b>{ticket.title}</b>
                <div className="muted small">
                  {ticket.category_name}
                  {ticket.asset_tag && " · " + ticket.asset_tag}
                </div>
              </td>
              {showRaisedBy && <td>{ticket.requester}</td>}
              <td><PriorityText priority={ticket.priority_name} /></td>
              <td><StatusBadge status={ticket.status_name} /></td>
              {showTechnician && (
                <td>{ticket.technician || <span className="muted">Not assigned</span>}</td>
              )}
              <td>
                <SlaBadge sla={ticket.sla_status} />
                <div className="muted small">{describeDueTime(ticket)}</div>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
