// Screens for the manager: Dashboard and All tickets.
// The manager also uses the Assets screen from TechnicianPages.jsx.
import React, { useState } from "react";
import { Card, StatTile, BarChart, DonutChart, Avatar, SlaBadge } from "../components/Shared.jsx";
import TicketTable from "../components/TicketTable.jsx";
import { ONE_HOUR, isActive, countBy, describeDueTime, formatDate } from "../helpers.js";
import { nowDate } from "../clock.js";

// ---------- Dashboard ----------
// The manager's overview: number tiles, charts and lists. Each card's grey tag names the database object behind it.
export function Dashboard({ data, onOpenTicket }) {
  const tickets = data.tickets;
  const activeTickets = tickets.filter((ticket) => isActive(ticket));
  const lateTickets = activeTickets.filter((ticket) => ticket.sla_status === "Overdue" || ticket.sla_status === "At Risk");
  const reopenedTickets = tickets.filter((ticket) => ticket.original_ticket_id);

  // SLA: how many fixed tickets were fixed before their deadline.
  const fixedTickets = tickets.filter((ticket) => ticket.resolved_at);
  const metSla = fixedTickets.filter((ticket) => ticket.sla_status === "Met");
  let slaPercent = 0;
  if (fixedTickets.length > 0) {
    slaPercent = Math.round((metSla.length / fixedTickets.length) * 100);
  }

  // Time to fix, in hours: the average and the middle value.
  const fixHours = fixedTickets.map((ticket) => (ticket.resolved_at - ticket.created_at) / ONE_HOUR);
  fixHours.sort((a, b) => a - b);
  const averageHours = average(fixHours);
  const middleHours = middleValue(fixHours);

  // How many tickets are in each status, for the ring chart: [label, count, colour].
  function countStatus(statusName) {
    return tickets.filter((ticket) => ticket.status_name === statusName).length;
  }
  const statusParts = [
    ["Closed", countStatus("Closed"), "var(--teal)"],
    ["Resolved, waiting for user", countStatus("Resolved"), "var(--teal-soft)"],
    ["Active", activeTickets.length, "var(--orange)"],
    ["Cancelled", countStatus("Cancelled"), "#C3C8CF"],
  ];

  let reopenedNote = "none";
  if (reopenedTickets.length > 0) {
    reopenedNote = reopenedTickets.map((ticket) => ticket.original_ticket_id + " came back as " + ticket.ticket_id).join(", ");
  }

  return (
    <div className="stack">
      <div className="stats">
        <StatTile label="Tickets raised" value={tickets.length} note="all time" />
        <StatTile label="Active now" value={activeTickets.length} note={lateTickets.length + " overdue or at risk"} colour="warn" />
        <StatTile label="Fixes that met the SLA" value={slaPercent + "%"} note={metSla.length + " of " + fixedTickets.length} colour="good" />
        <StatTile label="Average time to fix" value={averageHours.toFixed(1) + " h"} note={"middle value: " + middleHours.toFixed(1) + " h"} />
        <StatTile label="Reopened tickets" value={reopenedTickets.length} note={reopenedNote} />
      </div>

      <div className="grid wide-and-narrow">
        <Card title="Fix time against the SLA target" subtitle="Bar = average hours to fix. Line = target." dataTag="vw_sla_compliance" showDataTag>
          <SlaChart rows={data.sla} />
        </Card>
        <Card title="Where tickets are now" dataTag="vw_ticket_details" showDataTag>
          <DonutChart total={tickets.length} parts={statusParts} />
        </Card>
      </div>

      <div className="three-cards">
        <Card title="Tickets by category" subtitle="Hardware is almost half of all work." dataTag="Query Q04" showDataTag>
          <BarChart rows={countBy(tickets, "category_name")} />
        </Card>
        <Card title="Device types that fail most" subtitle="Tickets linked to a device." dataTag="Query Q12" showDataTag>
          <BarChart rows={countBy(tickets, "asset_type")} />
        </Card>
        <Card title="Tickets by department" dataTag="Query Q16 (ROLLUP)" showDataTag>
          <BarChart rows={countBy(tickets, "dept_name")} />
        </Card>
      </div>

      <div className="grid half-and-half">
        <Card title="Technician workload" subtitle="Open tickets against each person's limit." dataTag="vw_technician_workload" showDataTag>
          <WorkloadTable rows={data.workload} />
        </Card>
        <div className="stack">
          <Card title="Needs attention now" subtitle="Active tickets that are overdue or close to their deadline." dataTag="fn_sla_status, pkg_report.overdue_tickets" showDataTag>
            <LateTicketList tickets={lateTickets} onOpenTicket={onOpenTicket} />
          </Card>
          <Card title="Problems that keep coming back" dataTag="vw_recurring_issues" showDataTag>
            <ProblemList data={data} reopenedTickets={reopenedTickets} />
          </Card>
        </div>
      </div>
    </div>
  );
}

// Average fix time per priority, with a black line at the target.
function SlaChart({ rows }) {
  const prioritiesWithFixes = rows.filter((row) => row.resolved_tickets > 0);
  return (
    <div className="sla-rows">
      {prioritiesWithFixes.map((row) => {
        const scale = Math.max(row.target_hours, row.avg_hours_to_resolve) * 1.15;
        const barWidth = (row.avg_hours_to_resolve / scale) * 100 + "%";
        const targetPosition = (row.target_hours / scale) * 100 + "%";
        const isOverTarget = row.avg_hours_to_resolve > row.target_hours;
        return (
          <div className="sla-row" key={row.priority_name}>
            <div className="row between">
              <span><b>{row.priority_name}</b> <span className="muted">{row.met_sla} of {row.resolved_tickets} met</span></span>
              <span className="muted small">{row.avg_hours_to_resolve} of {row.target_hours} h</span>
            </div>
            <div className="sla-track">
              <span className={isOverTarget ? "sla-fill over" : "sla-fill"} style={{ width: barWidth }} />
              <span className="sla-target" style={{ left: targetPosition }} />
            </div>
          </div>
        );
      })}
    </div>
  );
}

// Each technician's open tickets against their limit (from vw_technician_workload).
function WorkloadTable({ rows }) {
  // Busiest technicians first. If two are equally busy, the one with more fixes comes first.
  const sorted = [...rows].sort((a, b) => b.load_pct - a.load_pct || b.resolved_tickets - a.resolved_tickets);
  return (
    <div className="table-wrap">
      <table className="table plain">
        <thead><tr><th>Technician</th><th>Open</th><th>Fixed</th></tr></thead>
        <tbody>
          {sorted.map((row) => (
            <tr key={row.tech_id} className="not-clickable">
              <td>
                <div className="person">
                  <Avatar name={row.technician} size={30} />
                  <div><b>{row.technician}</b><div className="muted small">{row.team_name}</div></div>
                </div>
              </td>
              <td>
                {row.is_available !== "Y" && <span className="pill status-Cancelled">On leave</span>}
                {row.is_available === "Y" && (
                  <div className="load">
                    <span className="bar-track">
                      <span className={row.load_pct >= 80 ? "bar-fill hot" : "bar-fill"} style={{ width: Math.max(row.load_pct, 3) + "%" }} />
                    </span>
                    <span className="small">{row.open_tickets} of {row.max_open_tickets}</span>
                  </div>
                )}
              </td>
              <td>{row.resolved_tickets}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

// Active tickets that are Overdue or At Risk. Click one to open it.
function LateTicketList({ tickets, onOpenTicket }) {
  if (tickets.length === 0) return <p className="muted">Nothing is late.</p>;
  return (
    <ul className="list clickable">
      {tickets.map((ticket) => (
        <li key={ticket.ticket_id} tabIndex="0" onClick={() => onOpenTicket(ticket)} onKeyDown={(event) => { if (event.key === "Enter") onOpenTicket(ticket); }}>
          <b>{ticket.ticket_id} {ticket.title}</b>
          <span className="row gap6">
            <SlaBadge sla={ticket.sla_status} />
            <span className="muted small">{describeDueTime(ticket)} · {ticket.technician || "not assigned"}</span>
          </span>
        </li>
      ))}
    </ul>
  );
}

// Repeat problems, reopened tickets and devices past their expected life.
function ProblemList({ data, reopenedTickets }) {
  const devicesPastLife = data.assets.filter((asset) => {
    if (asset.asset_status === "Retired") return false;
    const endOfLife = new Date(asset.purchase_date);
    endOfLife.setMonth(endOfLife.getMonth() + asset.expected_life_months);
    return endOfLife < nowDate();
  });

  return (
    <ul className="insights">
      {data.recurring.map((problem) => (
        <li key={problem.root_cause} className="hot">
          <b>{problem.root_cause}, {problem.times_seen} tickets</b>
          <span>{problem.category_name}. Last seen {formatDate(problem.last_seen)}. Worth fixing at the source.</span>
        </li>
      ))}
      {reopenedTickets.map((ticket) => (
        <li key={ticket.ticket_id}>
          <b>Ticket {ticket.original_ticket_id} came back as {ticket.ticket_id}</b>
          <span>{ticket.title}{ticket.asset_tag && " on " + ticket.asset_tag}.</span>
        </li>
      ))}
      {devicesPastLife.map((asset) => (
        <li key={asset.asset_id}>
          <b>{asset.asset_tag} is past its expected life</b>
          <span>{asset.model}. Plan a replacement.</span>
        </li>
      ))}
    </ul>
  );
}

// The average of a list of numbers (0 for an empty list).
function average(numbers) {
  if (numbers.length === 0) return 0;
  let total = 0;
  for (const n of numbers) total = total + n;
  return total / numbers.length;
}

// The middle value of a sorted list (the median).
function middleValue(sortedNumbers) {
  const count = sortedNumbers.length;
  if (count === 0) return 0;
  const middle = Math.floor(count / 2);
  if (count % 2 === 1) return sortedNumbers[middle];
  return (sortedNumbers[middle - 1] + sortedNumbers[middle]) / 2;
}

// ---------- All tickets ----------
// The filter buttons. Each one is a test: keep the ticket if it returns true.
const FILTERS = {
  "Active": (ticket) => isActive(ticket),
  "Late": (ticket) => ["Overdue", "At Risk", "Breached"].includes(ticket.sla_status),
  "Not assigned": (ticket) => !ticket.tech_id && isActive(ticket),
  "All": () => true,
};

// Every ticket (from vw_ticket_details), with filter buttons and a search box.
export function AllTickets({ data, onOpenTicket }) {
  const [filter, setFilter] = useState("Active");
  const [search, setSearch] = useState("");

  const visibleTickets = data.tickets.filter((ticket) => {
    if (!FILTERS[filter](ticket)) return false;
    if (!search) return true;
    const text = (ticket.ticket_id + " " + ticket.title + " " + ticket.requester + " " + (ticket.technician || "")).toLowerCase();
    return text.includes(search.toLowerCase());
  });

  const controls = (
    <>
      <div className="segmented">
        {Object.keys(FILTERS).map((name) => (
          <button key={name} className={filter === name ? "selected" : ""} aria-pressed={filter === name} onClick={() => setFilter(name)}>
            {name}
          </button>
        ))}
      </div>
      <input className="search" value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search" aria-label="Search tickets" />
    </>
  );

  return (
    <Card title="All tickets" subtitle={visibleTickets.length + " shown"} dataTag="vw_ticket_details" showDataTag headerRight={controls}>
      <TicketTable tickets={visibleTickets} onOpenTicket={onOpenTicket} emptyText="No tickets match." />
    </Card>
  );
}
