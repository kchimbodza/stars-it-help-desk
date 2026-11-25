// Screens for a technician: My queue and Assets.
import React, { useEffect, useState } from "react";
import { api } from "../api.js";
import { Card, StatTile } from "../components/Shared.jsx";
import TicketTable from "../components/TicketTable.jsx";
import { formatDate, isActive, cssName } from "../helpers.js";

// ---------- My queue ----------
// The technician's own tickets and the unassigned ones (vw_ticket_details, vw_technician_workload).
export function MyQueue({ data, technicianId, onOpenTicket }) {
  const [tab, setTab] = useState("mine"); // "mine" or "unassigned"

  // Tickets on my name that are not finished yet.
  const myTickets = data.tickets.filter(
    (ticket) => ticket.tech_id === technicianId && ticket.status_name !== "Closed" && ticket.status_name !== "Cancelled"
  );
  // Active tickets that nobody has picked up yet.
  const unassigned = data.tickets.filter((ticket) => !ticket.tech_id && isActive(ticket));
  const needAttention = myTickets.filter((ticket) => ticket.sla_status === "Overdue" || ticket.sla_status === "At Risk");
  const myWorkload = data.workload.find((row) => row.tech_id === technicianId) || {};

  const showingMine = tab === "mine";
  const ticketsToShow = showingMine ? myTickets : unassigned;

  const tabs = (
    <div className="segmented" role="tablist">
      <button role="tab" aria-selected={showingMine} className={showingMine ? "selected" : ""} onClick={() => setTab("mine")}>
        Mine ({myTickets.length})
      </button>
      <button role="tab" aria-selected={!showingMine} className={!showingMine ? "selected" : ""} onClick={() => setTab("unassigned")}>
        Unassigned ({unassigned.length})
      </button>
    </div>
  );

  return (
    <div className="stack">
      <div className="stats">
        <StatTile label="My open tickets" value={myWorkload.open_tickets || 0} note={"limit " + myWorkload.max_open_tickets} />
        <StatTile label="Need attention" value={needAttention.length} note="overdue or at risk" colour={needAttention.length > 0 ? "warn" : ""} />
        <StatTile label="Waiting in the queue" value={unassigned.length} note="not assigned yet" />
        <StatTile label="Fixed by me" value={myWorkload.resolved_tickets || 0} note="all time" />
      </div>
      <Card title={showingMine ? "My tickets" : "Waiting for a technician"} headerRight={tabs}>
        <TicketTable
          tickets={ticketsToShow}
          onOpenTicket={onOpenTicket}
          showTechnician={false}
          emptyText={showingMine ? "Your queue is clear." : "Nothing waiting. Every ticket has a technician."}
        />
      </Card>
    </div>
  );
}

// ---------- Assets (also used by the manager) ----------
// The list of all devices, with a search box. Click a row to see its details on the right.
export function Assets({ data, role, runAction }) {
  const [selectedId, setSelectedId] = useState(null);
  const [search, setSearch] = useState("");
  const [formMode, setFormMode] = useState(null); // null = show details, "add" = new device, "edit" = change the picked device
  const isManager = role === "Manager";

  function pickDevice(assetId) {
    setSelectedId(assetId);
    setFormMode(null);
  }

  const selected = data.assets.find((asset) => asset.asset_id === selectedId);

  // Simple search across tag, model, holder and type.
  const visibleAssets = data.assets.filter((asset) => {
    if (!search) return true;
    const text = [asset.asset_tag, asset.serial_no, asset.model, asset.holder, asset.type_name, asset.vendor_name, asset.asset_status]
      .join(" ").toLowerCase();
    return text.includes(search.toLowerCase());
  });

  const workingDevices = data.assets.filter((asset) => asset.asset_status !== "Retired");
  const outOfWarranty = workingDevices.filter((asset) => asset.warranty_days_left !== null && asset.warranty_days_left < 0);

  // The search box, and for the manager an "Add device" button.
  const searchBox = (
    <div className="row gap8 wrap">
      <input className="search" value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search devices" aria-label="Search devices" />
      {isManager && <button className="button slim" onClick={() => { setSelectedId(null); setFormMode("add"); }}>+ Add device</button>}
    </div>
  );

  return (
    <div className="grid main-and-side">
      <Card
        title="Devices"
        subtitle={outOfWarranty.length + " of " + workingDevices.length + " working devices are out of warranty."}
        dataTag="asset, pkg_asset.warranty_days_left"
        showDataTag={isManager}
        headerRight={searchBox}
      >
        <div className="table-wrap">
          <table className="table">
            <thead>
              <tr><th>Tag</th><th>Model</th><th>Status</th><th>Held by</th><th>Warranty</th><th>Tickets</th></tr>
            </thead>
            <tbody>
              {visibleAssets.map((asset) => (
                <tr
                  key={asset.asset_id}
                  className={selectedId === asset.asset_id ? "selected" : ""}
                  tabIndex="0"
                  onClick={() => pickDevice(asset.asset_id)}
                  onKeyDown={(event) => { if (event.key === "Enter") pickDevice(asset.asset_id); }}
                >
                  <td className="number">{asset.asset_tag}</td>
                  <td>
                    <b>{asset.model}</b>
                    <div className="muted small">{asset.type_name} · {asset.vendor_name}</div>
                  </td>
                  <td><span className={"pill asset-" + cssName(asset.asset_status)}>{asset.asset_status}</span></td>
                  <td>{asset.holder || <span className="muted">Nobody</span>}</td>
                  <td className={asset.warranty_days_left < 0 ? "warn" : ""}>
                    {warrantyText(asset)}
                  </td>
                  <td>{asset.ticket_count}</td>
                </tr>
              ))}
              {visibleAssets.length === 0 && (
                <tr className="not-clickable"><td colSpan="6" className="muted">No device matches "{search}".</td></tr>
              )}
            </tbody>
          </table>
        </div>
      </Card>

      <div className="stack">
        {formMode === "add" && (
          <DeviceForm key="new" data={data} runAction={runAction}
            onDone={(newId) => { setFormMode(null); if (newId) setSelectedId(newId); }} />
        )}
        {formMode === "edit" && selected && (
          <DeviceForm key={selected.asset_id} device={selected} data={data} runAction={runAction}
            onDone={() => setFormMode(null)} onDeleted={() => { setFormMode(null); setSelectedId(null); }} />
        )}
        {!formMode && selected && (
          <AssetDetails asset={selected} data={data} isManager={isManager} runAction={runAction} onEdit={() => setFormMode("edit")} />
        )}
        {!formMode && !selected && (
          <Card title="Pick a device">
            <p className="muted">Choose a device to see who had it, and to hand it out or take it back.</p>
          </Card>
        )}
      </div>
    </div>
  );
}

// Details of one device: who had it, and buttons to hand it out or return it.
// History = vw_asset_history. Hand out = pkg_asset.assign_asset. Return = pkg_asset.return_asset.
function AssetDetails({ asset, data, isManager, runAction, onEdit }) {
  const [history, setHistory] = useState([]);
  const [employeeId, setEmployeeId] = useState("");

  // Load the history again when another device is picked, or after a change reloads the data.
  useEffect(() => {
    api.assetHistory(asset.asset_tag)
      .then((rows) => setHistory(rows))
      .catch(() => setHistory([]));
  }, [asset.asset_id, data]);

  function returnToStock() {
    runAction(() => api.returnAsset(asset.asset_id, "Returned in the app"), () => asset.asset_tag + " is back in stock.");
  }
  function handOut() {
    runAction(() => api.assignAsset(asset.asset_id, Number(employeeId), "Handed out in the app"), () => asset.asset_tag + " handed out.");
  }

  let warranty = "Not recorded";
  if (asset.warranty_days_left !== null && asset.warranty_days_left !== undefined) {
    warranty = asset.warranty_days_left >= 0 ? asset.warranty_days_left + " days left" : "Ended " + formatDate(asset.warranty_end_date);
  }

  return (
    <Card title={asset.model || asset.asset_tag} subtitle={asset.asset_tag + " · " + asset.type_name} dataTag="vw_asset_history, pkg_asset" showDataTag={isManager}
      headerRight={isManager && <button className="button slim" onClick={onEdit}>Edit or delete</button>}>
      <dl className="facts">
        <div><dt>Status</dt><dd>{asset.asset_status}</dd></div>
        <div><dt>Held by</dt><dd>{asset.holder || "Nobody"}</dd></div>
        <div><dt>Bought</dt><dd>{asset.purchase_date ? formatDate(asset.purchase_date) : "Not recorded"}{asset.purchase_cost !== null && asset.purchase_cost !== undefined ? " · $" + Number(asset.purchase_cost).toFixed(2) : ""}</dd></div>
        <div><dt>Serial number</dt><dd>{asset.serial_no || "Not recorded"}</dd></div>
        <div><dt>Vendor</dt><dd>{asset.vendor_name}</dd></div>
        <div><dt>Warranty</dt><dd>{warranty}</dd></div>
      </dl>

      {asset.holder && <button className="button" onClick={returnToStock}>Return to stock</button>}

      {!asset.holder && (
        <div className="row gap8 wrap">
          <select value={employeeId} onChange={(event) => setEmployeeId(event.target.value)} aria-label="Employee">
            <option value="">Give to an employee</option>
            {data.lookups.employees.map((person) => (
              <option key={person.emp_id} value={person.emp_id}>
                {person.name} · {person.dept_name}{person.is_active === "Y" ? "" : " (inactive)"}
              </option>
            ))}
          </select>
          <button className="button dark" disabled={!employeeId} onClick={handOut}>Hand out</button>
        </div>
      )}

      <h3 className="history-heading">Who had it</h3>
      <ol className="timeline">
        {history.map((row, index) => (
          <li key={index}>
            <b>{row.holder}</b>
            <span className="muted"> · {formatDate(row.assigned_date)} to {row.returned_date ? formatDate(row.returned_date) : "now"}</span>
            {row.condition_notes && <p>{row.condition_notes}</p>}
          </li>
        ))}
      </ol>
    </Card>
  );
}

// Warranty in the device table: "120 days", "Ended", or "-" when no end date was recorded.
function warrantyText(asset) {
  if (asset.warranty_days_left === null || asset.warranty_days_left === undefined) return "-";
  return asset.warranty_days_left < 0 ? "Ended" : asset.warranty_days_left + " days";
}

// A date as "YYYY-MM-DD" for a date box (local time, so the day does not shift).
function toDateBox(date) {
  if (!date) return "";
  const d = new Date(date);
  return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
}

const DEVICE_STATUSES = ["In Stock", "Assigned", "In Repair", "Retired"];

// The manager's form for one device. Used for both jobs:
//   device = undefined -> "Add a device"   (pkg_asset_admin.add_asset, script 09)
//   device = a row     -> "Edit a device"  (pkg_asset_admin.update_asset and delete_asset)
function DeviceForm({ device, data, runAction, onDone, onDeleted }) {
  const { assetTypes, vendors } = data.lookups;
  const isNew = !device;
  const [typeName, setTypeName] = useState(device ? device.type_name : assetTypes[0] || "");
  const [vendorName, setVendorName] = useState(device ? device.vendor_name : vendors[0] || "");
  const [tag, setTag] = useState(device ? device.asset_tag : "");
  const [serial, setSerial] = useState(device ? device.serial_no || "" : "");
  const [model, setModel] = useState(device ? device.model || "" : "");
  const [bought, setBought] = useState(device ? toDateBox(device.purchase_date) : "");
  const [cost, setCost] = useState(device && device.purchase_cost !== null ? String(device.purchase_cost) : "");
  const [warrantyEnd, setWarrantyEnd] = useState(device ? toDateBox(device.warranty_end_date) : "");
  const [status, setStatus] = useState(device ? device.asset_status : "In Stock");
  const [confirmDelete, setConfirmDelete] = useState(false);

  // Ask "are you sure?" only for a few seconds, then reset the Delete button.
  useEffect(() => {
    if (!confirmDelete) return;
    const timer = setTimeout(() => setConfirmDelete(false), 4000);
    return () => clearTimeout(timer);
  }, [confirmDelete]);

  function formValues() {
    return {
      type_name: typeName, vendor_name: vendorName, asset_tag: tag, serial_no: serial, model: model,
      purchase_date: bought, purchase_cost: cost, warranty_end_date: warrantyEnd, asset_status: status,
    };
  }

  function submit(event) {
    event.preventDefault();
    if (isNew) {
      let newId = null;
      runAction(
        async () => { newId = await api.addAsset(formValues()); return newId; },
        (assetId) => tag.toUpperCase() + " added to stock (#" + assetId + ").",
        () => onDone(newId)
      );
    } else {
      runAction(() => api.updateAsset(device.asset_id, formValues()), () => tag.toUpperCase() + " saved.", () => onDone());
    }
  }

  function deleteDevice() {
    if (!confirmDelete) { setConfirmDelete(true); return; } // first click asks, second click deletes
    runAction(() => api.deleteAsset(device.asset_id), () => device.asset_tag + " deleted.", onDeleted);
  }

  return (
    <Card
      title={isNew ? "Add a device" : "Edit " + device.asset_tag}
      subtitle={isNew ? "New devices start In Stock. Oracle checks every rule." : "To hand it out or take it back, use the device details."}
      dataTag={isNew ? "pkg_asset_admin.add_asset" : "pkg_asset_admin.update_asset"}
      showDataTag
      headerRight={<button className="button slim" onClick={() => onDone()}>Cancel</button>}
    >
      <form className="form" onSubmit={submit}>
        <div className="two-columns">
          <label>
            Type
            <select value={typeName} onChange={(event) => setTypeName(event.target.value)}>
              {assetTypes.map((name) => <option key={name}>{name}</option>)}
            </select>
          </label>
          <label>
            Vendor
            <select value={vendorName} onChange={(event) => setVendorName(event.target.value)}>
              {vendors.map((name) => <option key={name}>{name}</option>)}
            </select>
          </label>
        </div>
        <div className="two-columns">
          <label>Asset tag<input required maxLength="20" value={tag} placeholder="STR-LT-0005" onChange={(event) => setTag(event.target.value)} /></label>
          <label>Serial number<input required maxLength="50" value={serial} onChange={(event) => setSerial(event.target.value)} /></label>
        </div>
        <label>Model<input maxLength="80" value={model} placeholder="For example: Latitude 7450" onChange={(event) => setModel(event.target.value)} /></label>
        <div className="two-columns">
          <label>Bought on<input type="date" value={bought} onChange={(event) => setBought(event.target.value)} /></label>
          <label>Cost ($)<input type="number" min="0" step="0.01" value={cost} onChange={(event) => setCost(event.target.value)} /></label>
        </div>
        <div className="two-columns">
          <label>Warranty ends<input type="date" value={warrantyEnd} onChange={(event) => setWarrantyEnd(event.target.value)} /></label>
          {!isNew && (
            <label>
              Status
              <select value={status} onChange={(event) => setStatus(event.target.value)}>
                {DEVICE_STATUSES.map((name) => <option key={name}>{name}</option>)}
              </select>
            </label>
          )}
        </div>

        <div className="row gap8 wrap">
          <button className="button dark big">{isNew ? "Add device" : "Save changes"}</button>
          {!isNew && (
            <button type="button" className={"button big danger" + (confirmDelete ? " confirm" : "")} onClick={deleteDevice}>
              {confirmDelete ? "Click again to delete" : "Delete"}
            </button>
          )}
        </div>
        {!isNew && (
          <p className="small muted">Devices with loans or tickets cannot be deleted. Set the status to Retired instead (rule R24).</p>
        )}
      </form>
    </Card>
  );
}
