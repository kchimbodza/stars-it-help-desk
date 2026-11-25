// Copies the data from your Oracle database into src/snapshot.json.
// The online app then shows exactly the same data as your database.
//
// Run:  npm run snapshot      (uses the same .env file as the app)
// Then: send src/snapshot.json to be published, or run "npm run build" yourself.

require("dotenv").config();
const fs = require("fs");
const path = require("path");
const oracledb = require("oracledb");

oracledb.outFormat = oracledb.OUT_FORMAT_OBJECT;

// The tables the app needs (AUDIT_LOG is not shown in the app).
const TABLES = [
  "department", "support_team", "vendor", "asset_type", "category", "priority", "ticket_status",
  "employee", "technician", "asset", "asset_assignment",
  "ticket", "ticket_assignment", "ticket_update", "resolution",
];

// Reads every table in TABLES and writes them all to src/snapshot.json.
async function exportSnapshot() {
  const connection = await oracledb.getConnection({
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    connectString: process.env.DB_CONNECT,
  });

  try {
    const snapshot = { taken_at: null, database_user: process.env.DB_USER, tables: {} };

    // The database time when the copy was taken. The online app uses it as "now",
    // so the SLA results match what Oracle showed at that moment.
    const timeResult = await connection.execute("SELECT SYSTIMESTAMP AS now FROM dual");
    snapshot.taken_at = timeResult.rows[0].NOW;

    for (const table of TABLES) {
      // "ORDER BY 1" means: sort by the first column (the id).
      const result = await connection.execute("SELECT * FROM " + table + " ORDER BY 1");
      // Make the column names lower case, like the rest of the app.
      snapshot.tables[table] = result.rows.map((row) => {
        const clean = {};
        for (const column of Object.keys(row)) {
          clean[column.toLowerCase()] = row[column];
        }
        return clean;
      });
      console.log(table + ": " + result.rows.length + " rows");
    }

    const file = path.join(__dirname, "..", "src", "snapshot.json");
    fs.writeFileSync(file, JSON.stringify(snapshot, null, 1)); // 1 = indent by one space, so the file is easy to read
    console.log("Saved " + file);
  } finally {
    await connection.close();
  }
}

// Run it. If anything fails, show the first line of the error and stop.
exportSnapshot().catch((error) => {
  console.error("Could not export: " + String(error.message).split("\n")[0]);
  console.error("Check DB_USER, DB_PASSWORD and DB_CONNECT in the .env file.");
  process.exit(1);
});
