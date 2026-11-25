// Small building blocks used on every screen.
import React, { useEffect } from "react";
import { getInitials, cssName } from "../helpers.js";

// The grey "Data:" tag that names the database object behind a panel.
// Only the manager sees it.
export function DataTag({ visible, children }) {
  if (!visible) return null;
  return (
    <span className="tag" title="Database object behind this panel">
      <DatabaseIcon />
      {children}
    </span>
  );
}

// A tiny database drawing used inside the data tag.
function DatabaseIcon() {
  return (
    <svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" aria-hidden="true">
      <ellipse cx="12" cy="5" rx="8" ry="3" />
      <path d="M4 5v6c0 1.7 3.6 3 8 3s8-1.3 8-3V5M4 11v6c0 1.7 3.6 3 8 3s8-1.3 8-3v-6" />
    </svg>
  );
}

// Coloured label for a ticket status, for example "In Progress".
export function StatusBadge({ status }) {
  return <span className={"pill status-" + cssName(status)}>{status}</span>;
}

// Coloured label for the SLA result, for example "Overdue".
export function SlaBadge({ sla }) {
  if (!sla) return null;
  return <span className={"sla sla-" + cssName(sla)}>{sla}</span>;
}

// Priority in coloured text, for example "Critical".
export function PriorityText({ priority }) {
  return <span className={"priority priority-" + priority}>{priority}</span>;
}

// Round badge with a person's initials.
export function Avatar({ name, size = 34 }) {
  const style = { width: size, height: size, fontSize: size * 0.36 };
  return (
    <span className="avatar" style={style} aria-hidden="true">
      {getInitials(name)}
    </span>
  );
}

// A white rounded panel with a title, an optional subtitle and an optional data tag.
export function Card({ title, subtitle, dataTag, showDataTag, headerRight, children }) {
  return (
    <section className="card">
      {title && (
        <header className="card-header">
          <div>
            <h2>{title}</h2>
            {subtitle && <p className="subtitle">{subtitle}</p>}
          </div>
          <div className="card-header-right">
            {headerRight}
            <DataTag visible={showDataTag}>{dataTag}</DataTag>
          </div>
        </header>
      )}
      {children}
    </section>
  );
}

// A small number tile, for example "Tickets raised: 15".
export function StatTile({ label, value, note, colour }) {
  return (
    <div className="stat">
      <span>{label}</span>
      <b className={colour || ""}>{value}</b>
      <small>{note}</small>
    </div>
  );
}

// Simple horizontal bar chart. rows = [["Hardware", 7], ["Software", 3], ...]
// The first (biggest) bar is orange, the rest are teal.
export function BarChart({ rows }) {
  let biggest = 1;
  for (const row of rows) {
    if (row[1] > biggest) biggest = row[1];
  }

  return (
    <div className="bars">
      {rows.map((row, index) => {
        const label = row[0];
        const value = row[1];
        const width = (value / biggest) * 100 + "%";
        const barClass = index === 0 ? "bar-fill hot" : "bar-fill";
        return (
          <div className="bar-row" key={label}>
            <span className="bar-label">{label}</span>
            <span className="bar-track">
              <span className={barClass} style={{ width: width }} />
            </span>
            <span className="bar-value">{value}</span>
          </div>
        );
      })}
    </div>
  );
}

// Ring chart. parts = [["Closed", 8, "colour"], ...]
export function DonutChart({ parts, total }) {
  const radius = 46;
  const circumference = 2 * Math.PI * radius;
  let startPoint = 0;

  const rings = [];
  for (const part of parts) {
    const label = part[0];
    const value = part[1];
    const colour = part[2];
    if (value === 0) continue;

    // Each part is drawn as a piece of the ring: its length matches its share of the total.
    const length = (value / total) * circumference;
    rings.push(
      <circle
        key={label}
        cx="60" cy="60" r={radius}
        fill="none" stroke={colour} strokeWidth="18"
        strokeDasharray={length + " " + (circumference - length)}
        strokeDashoffset={-startPoint}
        transform="rotate(-90 60 60)"
      />
    );
    startPoint = startPoint + length;
  }

  const description = parts.map((part) => part[0] + " " + part[1]).join(", ");

  return (
    <div className="donut-wrap">
      <svg viewBox="0 0 120 120" className="donut" role="img" aria-label={description}>
        <circle cx="60" cy="60" r={radius} fill="none" stroke="var(--line)" strokeWidth="18" />
        {rings}
        <text x="60" y="58" textAnchor="middle" className="donut-number">{total}</text>
        <text x="60" y="76" textAnchor="middle" className="donut-label">tickets</text>
      </svg>
      <ul className="legend">
        {parts.map((part) => (
          <li key={part[0]}>
            <span className="dot" style={{ background: part[2] }} />
            {part[0]}
            <b>{part[1]}</b>
          </li>
        ))}
      </ul>
    </div>
  );
}

// The message box at the bottom of the screen.
// Green border = it worked. Red border = a business rule blocked it.
export function MessageBox({ message, onClose }) {
  // Hide the message by itself after a few seconds.
  useEffect(() => {
    if (!message) return;
    const seconds = message.isError ? 9 : 4.5;
    const timer = setTimeout(onClose, seconds * 1000);
    return () => clearTimeout(timer);
  }, [message]);

  if (!message) return null;

  const boxClass = message.isError ? "toast error" : "toast";
  const heading = message.isError ? "Blocked by a business rule" : "Done";

  return (
    <div className={boxClass} role={message.isError ? "alert" : "status"}>
      <div>
        <b>{heading}</b>
        <p>{message.text}</p>
      </div>
      <button className="close-button" onClick={onClose} aria-label="Dismiss">×</button>
    </div>
  );
}
