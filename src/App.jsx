// The main app: the login page, the left menu, the top bar, and which screen to show.
import React, { useEffect, useState } from "react";
import { api, checkForLiveDatabase, isLive, sampleDataSource } from "./api.js";
import { formatDateTime } from "./helpers.js";
import { Avatar, MessageBox } from "./components/Shared.jsx";
import TicketPanel from "./components/TicketPanel.jsx";
import { RaiseTicket, MyTickets, MyDevices } from "./pages/EmployeePages.jsx";
import { MyQueue, Assets } from "./pages/TechnicianPages.jsx";
import { Dashboard, AllTickets } from "./pages/ManagerPages.jsx";
import { People } from "./pages/PeoplePages.jsx";
import { Backups } from "./pages/BackupPages.jsx";

// Each role only gets the screens it needs.
const SCREENS_FOR_ROLE = {
  Employee: ["Raise a ticket", "My tickets", "My devices"],
  Technician: ["My queue", "Assets"],
  Manager: ["Dashboard", "Tickets", "Assets", "People", "Backups"],
};

// The big heading and the line under it, for each screen.
const SCREEN_HEADINGS = {
  "Raise a ticket": ["Something not working?", "Raise a ticket and we'll get it fixed."],
  "My tickets": ["Your tickets", "Everything you've asked us to fix."],
  "My devices": ["Your devices", "The equipment on your name."],
  "My queue": ["Your queue", "Tickets assigned to you, and work waiting for a technician."],
  "Assets": ["Devices", "Every device the company owns, who has it, and its warranty."],
  "Dashboard": ["Help desk performance", ""],
  "Tickets": ["Tickets", "Every ticket, with its technician and SLA status."],
  "People": ["People", "Add staff and give them a role. Uses pkg_staff from script 07."],
  "Backups": ["Backups", "Back up the STARS data now or on a schedule. Uses Oracle Data Pump and the scheduler (script 10)."],
};

// Our database has no password column, and we do not change the schema for the demo.
// So every account uses this one demo password. Who you are and your role come from Oracle.
const DEMO_PASSWORD = "stars2026";

// The quick buttons on the login page: one account for each role.
// Only Kudzayi's own account is shown. The other two are sample people from script 03.
// Other team members sign in by typing their own email.
// The role shown on each button comes from Oracle, not from this list.
const QUICK_ACCOUNTS = [
  "kudzayi.chimbodza@starscorp.ca", // Manager
  "chloe.martin@starscorp.ca",      // Technician (sample data)
  "aisha.khan@starscorp.ca",        // Employee (sample data)
];

// The browser remembers who signed in under this name, until the tab is closed.
const SESSION_KEY = "stars-signed-in";

// Works out who someone is from the EMPLOYEE and TECHNICIAN tables.
// Manager = technician with level "Manager". Technician = any other technician. Employee = everyone else.
function findAccount(data, email) {
  const typed = String(email || "").trim().toLowerCase();
  const employee = data.lookups.employees.find((e) => String(e.email || "").toLowerCase() === typed);
  if (!employee) return { error: "No employee has that email address." };
  if (employee.is_active !== "Y") return { error: employee.name + " is no longer active, so they cannot sign in." };

  const technician = data.lookups.technicians.find((t) => t.emp_id === employee.emp_id);
  let role = "Employee";
  if (technician) role = technician.tech_level === "Manager" ? "Manager" : "Technician";
  return {
    account: {
      email: employee.email,
      emp_id: employee.emp_id,
      tech_id: technician ? technician.tech_id : null,
      name: employee.name,
      role: role,
      // The small text under the name: department for an employee, job title for a manager, team for a technician.
      detail: role === "Employee" ? employee.dept_name : role === "Manager" ? employee.job_title : technician.team_name,
    },
  };
}

// Reads the email saved at sign in (or null). Some browsers block storage, so we use try/catch.
function readSavedEmail() {
  try { return sessionStorage.getItem(SESSION_KEY); } catch (e) { return null; }
}
// Saves the email at sign in. Passing null forgets it (sign out).
function saveEmail(email) {
  try {
    if (email) sessionStorage.setItem(SESSION_KEY, email);
    else sessionStorage.removeItem(SESSION_KEY);
  } catch (e) { /* storage blocked: you just sign in again next time */ }
}

// The whole app. It loads the data, keeps track of who signed in, and shows their screens.
export default function App() {
  const [data, setData] = useState(null);                 // everything loaded from the database
  const [databaseInfo, setDatabaseInfo] = useState(null);  // who we are connected as (live mode only)
  const [account, setAccount] = useState(null);            // the person who signed in
  const [screen, setScreen] = useState(null);             // the screen picked in the menu
  const [openTicket, setOpenTicket] = useState(null);      // the ticket shown in the side panel
  const [message, setMessage] = useState(null);            // the message box at the bottom

  // When the app starts: check for the live database, then load the data.
  useEffect(() => {
    async function start() {
      const info = await checkForLiveDatabase();
      setDatabaseInfo(info);
      const freshData = await reloadData();
      // Stay signed in after a page refresh.
      const saved = readSavedEmail();
      if (saved) {
        const found = findAccount(freshData, saved);
        if (found.account) signIn(found.account);
      }
    }
    start();
  }, []);

  // Loads everything again (from Oracle or from the sample data) after a change.
  async function reloadData() {
    const freshData = await api.loadAll();
    setData(freshData);
    return freshData;
  }

  // Remember the person and open the first screen for their role.
  function signIn(newAccount) {
    saveEmail(newAccount.email);
    setAccount(newAccount);
    setScreen(SCREENS_FOR_ROLE[newAccount.role][0]);
    setOpenTicket(null);
    setMessage(null);
  }

  // Forget the person and go back to the login page.
  function signOut() {
    saveEmail(null);
    setAccount(null);
    setOpenTicket(null);
    setMessage(null);
  }

  // Runs a change (for example "assign this ticket").
  // If a business rule blocks it, we show the database's own error message.
  //   doAction       - the change to make (a call to api.something)
  //   getSuccessText - makes the "Done" message from the result
  //   afterSuccess   - optional extra step, for example clearing a form
  async function runAction(doAction, getSuccessText, afterSuccess) {
    try {
      const result = await doAction();
      const freshData = await reloadData();
      setMessage({ isError: false, text: getSuccessText(result) });
      if (afterSuccess) afterSuccess();

      // Refresh the open ticket so the panel shows the new status.
      if (openTicket) {
        const updated = freshData.tickets.find((ticket) => ticket.ticket_id === openTicket.ticket_id);
        setOpenTicket(updated || null);
      }
    } catch (error) {
      setMessage({ isError: true, text: error.message });
    }
  }

  if (!data) {
    return <div className="loading">Loading STARS…</div>;
  }

  if (!account) {
    return <LoginPage data={data} databaseInfo={databaseInfo} onSignIn={signIn} />;
  }

  const role = account.role;
  const employeeId = account.emp_id;
  const technicianId = account.tech_id;
  const heading = SCREEN_HEADINGS[screen];
  const subHeading = screen === "Dashboard" ? "For " + account.name + ", " + account.detail : heading[1];

  return (
    <div className="frame">
      <div className="shell">
        <header className="top-bar">
          <Logo />
          <nav className="nav" aria-label="Main">
            {SCREENS_FOR_ROLE[role].map((name) => (
              <button
                key={name}
                className={screen === name ? "selected" : ""}
                aria-current={screen === name ? "page" : undefined}
                onClick={() => setScreen(name)}
              >
                {name}
              </button>
            ))}
          </nav>
          <DataSourceBadge databaseInfo={databaseInfo} />
          <div className="me">
            <div className="me-text"><b>{account.name}</b><span>{role} · {account.detail}</span></div>
            <Avatar name={account.name} />
          </div>
        </header>

        <div className="body-with-rail">
          <SideMenu screens={SCREENS_FOR_ROLE[role]} screen={screen} onChoose={setScreen} onSignOut={signOut} />

          <main className="main">
            <div className="page-heading">
              <h1>{heading[0]}</h1>
              <p className="muted">{subHeading}</p>
            </div>

            {screen === "Raise a ticket" && <RaiseTicket data={data} employeeId={employeeId} runAction={runAction} />}
            {screen === "My tickets" && <MyTickets data={data} employeeId={employeeId} onOpenTicket={setOpenTicket} />}
            {screen === "My devices" && <MyDevices data={data} employeeId={employeeId} />}
            {screen === "My queue" && <MyQueue data={data} technicianId={technicianId} onOpenTicket={setOpenTicket} />}
            {screen === "Assets" && <Assets data={data} role={role} runAction={runAction} />}
            {screen === "Dashboard" && <Dashboard data={data} onOpenTicket={setOpenTicket} />}
            {screen === "Tickets" && <AllTickets data={data} onOpenTicket={setOpenTicket} />}
            {screen === "People" && <People data={data} runAction={runAction} myEmpId={employeeId} />}
            {screen === "Backups" && <Backups runAction={runAction} technicianId={technicianId} />}
          </main>
        </div>
      </div>

      {openTicket && (
        <TicketPanel
          ticket={openTicket}
          role={role}
          technicianId={technicianId}
          data={data}
          runAction={runAction}
          onClose={() => setOpenTicket(null)}
        />
      )}

      <MessageBox message={message} onClose={() => setMessage(null)} />
    </div>
  );
}

// ---------- Login page ----------
// The sign in form. It checks the email against the EMPLOYEE table and the demo password.
function LoginPage({ data, databaseInfo, onSignIn }) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  function submit(event) {
    event.preventDefault();
    const found = findAccount(data, email);
    if (found.error) { setError(found.error); return; }
    if (password !== DEMO_PASSWORD) { setError("That password is not right. Use the demo password shown below."); return; }
    onSignIn(found.account);
  }

  function fillQuickAccount(quickEmail) {
    setEmail(quickEmail);
    setPassword(DEMO_PASSWORD);
    setError("");
  }

  return (
    <div className="login-page">
      <div className="login-card">
        <div className="login-top">
          <Logo />
          <DataSourceBadge databaseInfo={databaseInfo} />
        </div>
        <h1>Sign in</h1>
        <p className="muted">Service Ticket and Asset Resolution System. Use your work email.</p>

        <form onSubmit={submit} className="login-form" noValidate>
          <label>
            <span>Work email</span>
            <input type="email" autoComplete="username" value={email} placeholder="name@starscorp.ca"
              onChange={(event) => { setEmail(event.target.value); setError(""); }} />
          </label>
          <label>
            <span>Password</span>
            <input type="password" autoComplete="current-password" value={password}
              onChange={(event) => { setPassword(event.target.value); setError(""); }} />
          </label>
          {error && <p className="login-error" role="alert">{error}</p>}
          <button type="submit" className="login-submit">Sign in</button>
        </form>

        <div className="login-quick">
          <p className="small muted">Quick sign in, one for each role. Click one, then press Sign in.</p>
          <div className="login-roles">
            {QUICK_ACCOUNTS.map((quickEmail) => {
              const found = findAccount(data, quickEmail).account;
              if (!found) return null; // not in this copy of the data yet
              return (
                <button key={quickEmail} type="button" className={"role-card" + (email === quickEmail ? " selected" : "")}
                  onClick={() => fillQuickAccount(quickEmail)}>
                  <Avatar name={found.name} size={36} />
                  <span><b>{found.name}</b><small>{found.role}</small></span>
                </button>
              );
            })}
          </div>
          <p className="small muted">
            Any active person in the EMPLOYEE table can sign in. Demo password for every account: <code>{DEMO_PASSWORD}</code>.
            The role comes from the database: the TECHNICIAN with level Manager, other technicians, or an employee.
          </p>
        </div>
      </div>
    </div>
  );
}

// ---------- Left menu ----------
// Small drawings (SVG shapes) for each menu button.
const TICKETS_ICON = <><circle cx="6" cy="6" r="2.2" /><circle cx="6" cy="18" r="2.2" /><circle cx="18" cy="12" r="2.2" /><path d="M8 7.2 15.8 11M8 16.8 15.8 13" /></>;
const DEVICE_ICON = <><rect x="7" y="3.5" width="10" height="17" rx="2" /><path d="M11 17.5h2" /></>;
const SCREEN_ICONS = {
  "Dashboard": <><rect x="4" y="4" width="6.5" height="6.5" rx="1.5" /><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.5" /><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.5" /><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.5" /></>,
  "Tickets": TICKETS_ICON,
  "My queue": TICKETS_ICON,
  "My tickets": TICKETS_ICON,
  "Raise a ticket": <path d="M12 5v14M5 12h14" />,
  "Assets": DEVICE_ICON,
  "My devices": DEVICE_ICON,
  "People": <><circle cx="9" cy="8" r="3.2" /><path d="M3.5 19c.6-3 2.8-4.8 5.5-4.8s4.9 1.8 5.5 4.8" /><circle cx="17" cy="9" r="2.5" /><path d="M16.5 14.3c2.2.1 3.7 1.6 4.1 4.2" /></>,
  // A database drum with a circular arrow: "backup"
  "Backups": <><ellipse cx="11" cy="5.5" rx="6.5" ry="2.5" /><path d="M4.5 5.5v9c0 1.4 2.9 2.5 6.5 2.5M17.5 5.5v4M4.5 10c0 1.4 2.9 2.5 6.5 2.5" /><path d="M20.5 15.5a3.8 3.8 0 1 1-1.1-2.7M20.5 11.5v2.3h-2.3" /></>,
};

// The thin menu on the left: one icon button per screen, and Sign out at the bottom.
function SideMenu({ screens, screen, onChoose, onSignOut }) {
  return (
    <nav className="rail" aria-label="Side menu">
      {screens.map((name) => (
        <button key={name} className={"rail-button" + (screen === name ? " selected" : "")}
          aria-current={screen === name ? "page" : undefined} aria-label={name} onClick={() => onChoose(name)}>
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            {SCREEN_ICONS[name]}
          </svg>
          <span className="rail-tip">{name}</span>
        </button>
      ))}
      <button className="rail-button rail-signout" aria-label="Sign out" onClick={onSignOut}>
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          <path d="M14 4h4a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-4M10 16l-4-4 4-4M6 12h10" />
        </svg>
        <span className="rail-tip">Sign out</span>
      </button>
    </nav>
  );
}

// ---------- Small parts ----------
// Shows where the data comes from: live Oracle, a copy of Oracle, or the built-in sample.
function DataSourceBadge({ databaseInfo }) {
  let badgeText = "Sample data";
  let badgeHelp = "Built-in copy of our sample data. The same rules as the database.";
  const source = sampleDataSource();
  if (source.fromOracle) {
    badgeText = "Copy of Oracle data, " + formatDateTime(source.takenAt);
    badgeHelp = "Exact copy of our Oracle tables, taken at this time. The same rules as the database.";
  }
  if (isLive() && databaseInfo) {
    badgeText = "Live: Oracle (" + databaseInfo.user + ")";
    badgeHelp = "Every screen reads from Oracle";
  }
  return (
    <span className={isLive() ? "mode live" : "mode"} title={badgeHelp}>
      <span className="mode-dot" />
      {badgeText}
    </span>
  );
}

// The "stars desk" logo in the top bar and on the login page.
function Logo() {
  return (
    <div className="logo">
      <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" aria-hidden="true">
        <circle cx="6" cy="18" r="2.4" />
        <circle cx="18" cy="6" r="2.4" />
        <path d="M7.8 16.2 16.2 7.8" />
      </svg>
      <b>stars</b>
      <span>desk</span>
    </div>
  );
}
