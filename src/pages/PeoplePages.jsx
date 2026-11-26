// Screen for the manager: People.
// Search, add, edit, switch on or off, and delete people.
// Uses pkg_staff from script 07, so every rule is checked in Oracle.
import React, { useEffect, useState } from "react";
import { api } from "../api.js";
import { Card, Avatar } from "../components/Shared.jsx";

const ROLES = ["Employee", "Technician", "Manager"];
const LEVELS = ["Junior", "Intermediate", "Senior"];
const IT = "Information Technology"; // technicians and managers must be in this department

// Works out the role of each person, the same way the login page does.
function roleOf(person, technicians) {
  const tech = technicians.find((t) => t.emp_id === person.emp_id);
  if (!tech) return { role: "Employee", tech: null };
  return { role: tech.tech_level === "Manager" ? "Manager" : "Technician", tech: tech };
}

// The People screen: the list on the left, and the add or edit form on the right.
export function People({ data, runAction, myEmpId }) {
  const { employees, technicians } = data.lookups;
  const [filter, setFilter] = useState("All");
  const [search, setSearch] = useState("");
  const [editingId, setEditingId] = useState(null); // null = the form adds a new person

  // Each row = the employee's details plus their role (and technician row, if any).
  const rows = employees.map((person) => ({ ...person, ...roleOf(person, technicians) }));
  const count = (role) => rows.filter((row) => row.role === role).length;

  // Keep the rows that match the role filter and the search words. Newest person first.
  const words = search.trim().toLowerCase();
  const shown = rows
    .filter((row) => filter === "All" || row.role === filter)
    .filter((row) => {
      if (!words) return true;
      const text = [row.name, row.email, row.dept_name, row.job_title, row.tech ? row.tech.team_name : "", row.role, "#" + row.emp_id];
      return text.join(" ").toLowerCase().includes(words);
    })
    .sort((a, b) => b.emp_id - a.emp_id);

  const editing = rows.find((row) => row.emp_id === editingId) || null;

  const tools = (
    <div className="row gap8 wrap">
      <input className="search" value={search} onChange={(event) => setSearch(event.target.value)}
        placeholder="Search people" aria-label="Search people" />
      <div className="segmented small-segmented" role="group" aria-label="Show">
        {["All", ...ROLES].map((name) => (
          <button key={name} className={filter === name ? "selected" : ""} aria-pressed={filter === name} onClick={() => setFilter(name)}>
            {name} {name === "All" ? rows.length : count(name)}
          </button>
        ))}
      </div>
    </div>
  );

  return (
    <div className="grid main-and-side">
      <Card title="Everyone" subtitle="Click a person to edit them. Inactive people cannot sign in." dataTag="EMPLOYEE, TECHNICIAN" showDataTag
        headerRight={tools}>
        <div className="table-wrap">
          <table className="table">
            <thead>
              <tr><th>Person</th><th>Role</th><th>Department or team</th><th>Status</th></tr>
            </thead>
            <tbody>
              {shown.map((person) => (
                <tr key={person.emp_id} tabIndex="0" className={editingId === person.emp_id ? "selected" : ""}
                  onClick={() => setEditingId(person.emp_id)}
                  onKeyDown={(event) => { if (event.key === "Enter") setEditingId(person.emp_id); }}>
                  <td>
                    <div className="row gap8">
                      <Avatar name={person.name} size={30} />
                      <div><b>{person.name}</b><div className="small muted">{person.email} · #{person.emp_id}</div></div>
                    </div>
                  </td>
                  <td>{person.role}{person.role === "Technician" && <div className="small muted">{person.tech.tech_level}</div>}</td>
                  <td>{person.tech ? person.tech.team_name : person.dept_name}<div className="small muted">{person.job_title}</div></td>
                  <td><span className={"pill " + (person.is_active === "Y" ? "status-Resolved" : "status-Cancelled")}>{person.is_active === "Y" ? "Active" : "Inactive"}</span></td>
                </tr>
              ))}
              {shown.length === 0 && (
                <tr className="not-clickable"><td colSpan="4" className="muted">Nobody matches "{search}".</td></tr>
              )}
            </tbody>
          </table>
        </div>
      </Card>

      <PersonForm
        key={editingId || "new"}
        data={data}
        person={editing}
        isMe={editing && editing.emp_id === myEmpId}
        runAction={runAction}
        onDone={() => setEditingId(null)}
      />
    </div>
  );
}

// One form for both jobs:
//   person = null  -> "Add a person"   (pkg_staff.add_person)
//   person = a row -> "Edit a person"  (pkg_staff.update_person, set_active, delete_person)
function PersonForm({ data, person, isMe, runAction, onDone }) {
  const { departments, teams } = data.lookups;
  const isNew = !person;

  // Start with the person's current values, or empty boxes for a new person.
  const [firstName, setFirstName] = useState(person ? person.first_name || person.name.split(" ")[0] : "");
  const [lastName, setLastName] = useState(person ? person.last_name || person.name.split(" ").slice(1).join(" ") : "");
  const [email, setEmail] = useState(person ? person.email : "");
  const [emailTouched, setEmailTouched] = useState(!isNew); // when editing, never replace the saved email
  const [role, setRole] = useState(person ? person.role : "Employee");
  const [department, setDepartment] = useState(person ? person.dept_name : departments[0] || "");
  const [jobTitle, setJobTitle] = useState(person ? person.job_title || "" : "");
  const [team, setTeam] = useState(person && person.tech ? person.tech.team_name : teams[0] || "");
  const [level, setLevel] = useState(person && person.tech && person.role === "Technician" ? person.tech.tech_level : "Junior");
  const [confirmDelete, setConfirmDelete] = useState(false);

  // Ask "are you sure?" only for a few seconds, then reset the Delete button.
  useEffect(() => {
    if (!confirmDelete) return;
    const timer = setTimeout(() => setConfirmDelete(false), 4000);
    return () => clearTimeout(timer);
  }, [confirmDelete]);

  // Suggest first.last@starscorp.ca until the user types their own email.
  const suggestedEmail = firstName && lastName
    ? (firstName.trim() + "." + lastName.trim()).toLowerCase().replace(/\s+/g, "") + "@starscorp.ca" : "";
  const emailValue = emailTouched ? email : suggestedEmail;
  const isSupport = role !== "Employee";

  function chooseRole(newRole) {
    setRole(newRole);
    if (newRole !== "Employee") setDepartment(IT); // rule R22 in pkg_staff
  }

  // The values the package needs, the same for add and edit.
  function formValues() {
    return {
      first_name: firstName, last_name: lastName, email: emailValue, role: role,
      dept_name: isSupport ? IT : department, job_title: jobTitle,
      team_name: isSupport ? team : null, tech_level: role === "Technician" ? level : null,
    };
  }

  function submit(event) {
    event.preventDefault();
    const name = firstName + " " + lastName;
    if (isNew) {
      runAction(
        () => api.addPerson(formValues()),
        (empId) => name + " added as " + role + " (#" + empId + "). They can sign in with " + emailValue + ".",
        () => { setFirstName(""); setLastName(""); setEmail(""); setEmailTouched(false); setJobTitle(""); }
      );
    } else {
      runAction(() => api.updatePerson(person.emp_id, formValues()), () => name + " saved.");
    }
  }

  function toggleActive() {
    const newValue = person.is_active === "Y" ? "N" : "Y";
    runAction(
      () => api.setActive(person.emp_id, newValue),
      () => person.name + (newValue === "Y" ? " can sign in again." : " is now inactive and cannot sign in.")
    );
  }

  function deletePerson() {
    if (!confirmDelete) { setConfirmDelete(true); return; } // first click asks, second click deletes
    runAction(() => api.deletePerson(person.emp_id), () => person.name + " deleted.", onDone);
  }

  return (
    <Card
      title={isNew ? "Add a person" : "Edit " + person.name}
      subtitle={isNew ? "Saved in one step. Oracle checks every rule." : "#" + person.emp_id + " · " + (person.is_active === "Y" ? "Active" : "Inactive")}
      dataTag={isNew ? "pkg_staff.add_person" : "pkg_staff.update_person"}
      showDataTag
      headerRight={!isNew && <button className="button slim" onClick={onDone}>+ New person</button>}
    >
      <form className="form" onSubmit={submit}>
        <fieldset>
          <legend>Role</legend>
          <div className="chips">
            {ROLES.map((name) => (
              <button type="button" key={name} className={role === name ? "chip selected" : "chip"} aria-pressed={role === name} onClick={() => chooseRole(name)}>
                {name}
              </button>
            ))}
          </div>
        </fieldset>

        <div className="two-columns">
          <label>First name<input required maxLength="50" value={firstName} onChange={(event) => setFirstName(event.target.value)} /></label>
          <label>Last name<input required maxLength="50" value={lastName} onChange={(event) => setLastName(event.target.value)} /></label>
        </div>

        <label>
          Work email
          <input type="email" required maxLength="100" value={emailValue} placeholder="first.last@starscorp.ca"
            onChange={(event) => { setEmail(event.target.value); setEmailTouched(true); }} />
        </label>

        <label>
          Department
          <select value={isSupport ? IT : department} disabled={isSupport} onChange={(event) => setDepartment(event.target.value)}>
            {departments.map((name) => <option key={name} value={name}>{name}</option>)}
          </select>
          {isSupport && <span className="small muted">Technicians and managers work in IT (rule R22).</span>}
        </label>

        <label>
          Job title
          <input maxLength="80" value={jobTitle} placeholder={isSupport ? "For example: IT Support Technician" : "For example: Financial Analyst"}
            onChange={(event) => setJobTitle(event.target.value)} />
        </label>

        {isSupport && (
          <div className="two-columns">
            <label>
              Support team
              <select value={team} onChange={(event) => setTeam(event.target.value)}>
                {teams.map((name) => <option key={name} value={name}>{name}</option>)}
              </select>
            </label>
            {role === "Technician" && (
              <label>
                Level
                <select value={level} onChange={(event) => setLevel(event.target.value)}>
                  {LEVELS.map((name) => <option key={name} value={name}>{name}</option>)}
                </select>
              </label>
            )}
          </div>
        )}

        <div className="row gap8 wrap">
          <button className="button dark big">{isNew ? "Add person" : "Save changes"}</button>
          {!isNew && !isMe && (
            <>
              <button type="button" className="button big" onClick={toggleActive}>
                {person.is_active === "Y" ? "Make inactive" : "Make active"}
              </button>
              <button type="button" className={"button big danger" + (confirmDelete ? " confirm" : "")} onClick={deletePerson}>
                {confirmDelete ? "Click again to delete" : "Delete"}
              </button>
            </>
          )}
        </div>
        {!isNew && isMe && <p className="small muted">This is you. You cannot switch off or delete your own account.</p>}
        {!isNew && !isMe && (
          <p className="small muted">People with history (tickets, devices or technician work) cannot be deleted. Make them inactive instead (rule R26).</p>
        )}
      </form>
    </Card>
  );
}
